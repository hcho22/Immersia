// Who is asking. Every public function resolves its caller here, on the server, whatever the app shows
// (V2-FR-01, V2-FR-80, V2-FR-81).
//
// A signed-in person is a Clerk session that Convex verified against Clerk's issuer (auth.config.ts). A guest with
// no Account is a short-lived guest token for one event, passed as an argument (open check OC-4, section 9.2): the
// token is random, only its hash is stored, and it names one guest identity in one event, so it can act for nobody
// else and stops working the moment its session row is deleted (a removed guest, Delete Guest Identity).
import { v } from "convex/values";
import type { Doc, Id } from "../_generated/dataModel";
import type { QueryCtx } from "../_generated/server";
import { blockOn, personOfIdentity } from "./blocks";
import { constantTimeEqual, sha256Hex } from "./crypto";
import { refuse } from "./errors";
import { isLive, phaseOf } from "./phase";

// A guest identity's id and secret (section 9.2), for the few calls a guest makes before it holds a token: joining,
// learning where it stands in an event, claiming, and deleting the identity.
export const guestCredentials = v.object({ publicId: v.string(), secret: v.string() });
export type GuestCredentials = { publicId: string; secret: string };

const PUBLIC_ID = /^[A-Za-z0-9_-]{22,64}$/;
const SECRET = /^[A-Za-z0-9_-]{43,128}$/;

export function wellFormedCredentials({ publicId, secret }: GuestCredentials): boolean {
  return PUBLIC_ID.test(publicId) && SECRET.test(secret);
}

// The guest identity the credentials prove, or null for a malformed id, an unknown one, or a wrong secret, which are
// all answered the same.
export async function identityForCredentials(
  ctx: QueryCtx,
  credentials: GuestCredentials,
): Promise<Doc<"guestIdentities"> | null> {
  if (!wellFormedCredentials(credentials)) return null;
  const identity = await ctx.db
    .query("guestIdentities")
    .withIndex("by_public_id", (q) => q.eq("publicId", credentials.publicId))
    .unique();
  if (identity === null) return null;
  return constantTimeEqual(identity.secretVerifier, await sha256Hex(credentials.secret)) ? identity : null;
}

// The block on a guest: on the identity they name, or on the Account it was claimed into. The public id alone is enough
// for the first, since Delete Guest Identity removes the identity and its secret and leaves its block.
export async function blockOnGuest(ctx: QueryCtx, credentials: GuestCredentials): Promise<Doc<"blocks"> | null> {
  const block = await blockOn(ctx, { guestPublicId: credentials.publicId });
  if (block !== null) return block;
  const identity = await identityForCredentials(ctx, credentials);
  return identity !== null ? blockOn(ctx, await personOfIdentity(ctx, identity)) : null;
}

export async function signedInIdentity(ctx: QueryCtx) {
  const identity = await ctx.auth.getUserIdentity();
  if (identity === null) refuse("unauthenticated");
  return identity;
}

// The caller's Account, refused when there is no Clerk session, no Account yet, the Account is being deleted, or support
// blocked the person.
export async function requireAccount(ctx: QueryCtx): Promise<Doc<"accounts">> {
  const identity = await signedInIdentity(ctx);
  if ((await blockOn(ctx, { clerkUserId: identity.subject })) !== null) refuse("blocked");
  return ownAccount(ctx);
}

// The caller's Account, blocked or not: only for what a blocked person may still do, which is to leave this iPhone.
export async function ownAccount(ctx: QueryCtx): Promise<Doc<"accounts">> {
  const identity = await signedInIdentity(ctx);
  const account = await ctx.db
    .query("accounts")
    .withIndex("by_token", (q) => q.eq("tokenIdentifier", identity.tokenIdentifier))
    .unique();
  if (account === null) refuse("noAccount");
  if (account.deletionRequestedAt !== undefined) refuse("accountDeleted");
  return account;
}

// The guest identity a token names, refused unless the token is current and was issued for this event.
export async function guestIdentityForToken(
  ctx: QueryCtx,
  eventId: Id<"events">,
  guestToken: string,
): Promise<Id<"guestIdentities">> {
  const tokenHash = await sha256Hex(guestToken);
  const session = await ctx.db
    .query("guestSessions")
    .withIndex("by_token_hash", (q) => q.eq("tokenHash", tokenHash))
    .unique();
  if (session === null || session.eventId !== eventId || session.expiresAt <= Date.now()) {
    refuse("guestTokenRefused");
  }
  return session.guestIdentityId;
}

export type Caller =
  | { kind: "account"; account: Doc<"accounts"> }
  | { kind: "guest"; guestIdentityId: Id<"guestIdentities"> };

// A guest token when one is given, otherwise the signed-in Account.
export async function resolveCaller(
  ctx: QueryCtx,
  eventId: Id<"events">,
  guestToken: string | undefined,
): Promise<Caller> {
  if (guestToken !== undefined) {
    return { kind: "guest", guestIdentityId: await guestIdentityForToken(ctx, eventId, guestToken) };
  }
  return { kind: "account", account: await requireAccount(ctx) };
}

// The caller's place in an event, or null when they hold none.
export async function membershipOf(
  ctx: QueryCtx,
  eventId: Id<"events">,
  caller: Caller,
): Promise<Doc<"memberships"> | null> {
  if (caller.kind === "guest") {
    return ctx.db
      .query("memberships")
      .withIndex("by_event_and_guest_identity", (q) =>
        q.eq("eventId", eventId).eq("guestIdentityId", caller.guestIdentityId),
      )
      .unique();
  }
  return ctx.db
    .query("memberships")
    .withIndex("by_event_and_account", (q) => q.eq("eventId", eventId).eq("accountId", caller.account._id))
    .unique();
}

// An event that still exists: not gone at its 12-month end and not deleted by its Host.
export async function liveEvent(ctx: QueryCtx, eventId: Id<"events">): Promise<Doc<"events">> {
  const event = await ctx.db.get(eventId);
  if (event === null || !isLive(phaseOf(event, Date.now()))) refuse("eventGone");
  return event;
}

// Whether the caller is the event's Host. A deleted Host's event has none (V2-FR-06).
export function isHostOf(event: Doc<"events">, caller: Caller): boolean {
  return caller.kind === "account" && event.hostAccountId !== undefined && event.hostAccountId === caller.account._id;
}

// A member who may still send pictures they took: joined, or left on their own (V2-FR-56: their pictures stay).
// A removed or deleted shooter may not (V2-FR-53, V2-FR-05).
export function maySendPictures(membership: Doc<"memberships"> | null): membership is Doc<"memberships"> {
  return membership !== null && (membership.status === "joined" || membership.status === "left");
}

// A member who may see the album after the reveal: everyone who joined and was not removed, a guest who left
// included (V2-FR-43, V2-FR-56).
export function maySeeAlbum(membership: Doc<"memberships"> | null): membership is Doc<"memberships"> {
  return maySendPictures(membership);
}

// Why a caller without a current place is refused: removed by the Host, or never in the event.
export function refusalForPlace(membership: Doc<"memberships"> | null): "removedFromEvent" | "notAMember" {
  return membership?.status === "removed" ? "removedFromEvent" : "notAMember";
}
