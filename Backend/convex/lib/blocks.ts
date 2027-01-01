// Who is blocked from Group Films (V2-FR-58). A block is on a person, not on a place in an event: an Account, by its
// Clerk user, or a guest who never signed in, by their guest identity's public id. It is keyed by those ids rather than
// by the Account's or the identity's row, so it outlives Delete Account and Delete Guest Identity: a blocked person who
// deletes either and returns with the same sign-in or the same guest identity is still blocked.
//
// A block deletes nothing and changes no event, picture or balance, so lifting it gives everything back. It also covers
// the iPhone the person used (phoneBlocks.ts).
import { internal } from "../_generated/api";
import type { Doc } from "../_generated/dataModel";
import type { MutationCtx, QueryCtx } from "../_generated/server";

export type BlockedPerson = { clerkUserId: string } | { guestPublicId: string };

// The number the app shows a blocked person, which they quote to support: eight characters with no 0, O, 1, I or L to
// mistake, written in two halves.
const REFERENCE_LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";

function newReference(): string {
  // 248 is the largest multiple of the 31 letters in a byte; a higher byte would favor the first letters.
  const letters: string[] = [];
  while (letters.length < 8) {
    const byte = crypto.getRandomValues(new Uint8Array(1))[0]!;
    if (byte < 248) letters.push(REFERENCE_LETTERS[byte % REFERENCE_LETTERS.length]!);
  }
  return `${letters.slice(0, 4).join("")}-${letters.slice(4).join("")}`;
}

// A reference as it is kept, from one a person typed in an email: any case, with or without its dash.
export function readReference(typed: string): string {
  const letters = typed.toUpperCase().replace(/[^A-Z0-9]/g, "");
  return `${letters.slice(0, 4)}-${letters.slice(4)}`;
}

export async function blockOn(ctx: QueryCtx, person: BlockedPerson): Promise<Doc<"blocks"> | null> {
  return "clerkUserId" in person
    ? ctx.db
        .query("blocks")
        .withIndex("by_clerk_user", (q) => q.eq("clerkUserId", person.clerkUserId))
        .unique()
    : ctx.db
        .query("blocks")
        .withIndex("by_guest", (q) => q.eq("guestPublicId", person.guestPublicId))
        .unique();
}

// The person a guest identity is: itself, or the Account it was claimed into (V2-FR-04).
export async function personOfIdentity(ctx: QueryCtx, identity: Doc<"guestIdentities">): Promise<BlockedPerson> {
  const account = identity.accountId !== undefined ? await ctx.db.get(identity.accountId) : null;
  return account !== null ? { clerkUserId: account.clerkUserId } : { guestPublicId: identity.publicId };
}

// Who holds a place in an event, or null once its person was deleted.
export async function personOfPlace(ctx: QueryCtx, place: Doc<"memberships">): Promise<BlockedPerson | null> {
  if (place.accountId !== undefined) {
    const account = await ctx.db.get(place.accountId);
    return account !== null ? { clerkUserId: account.clerkUserId } : null;
  }
  const identity = place.guestIdentityId !== undefined ? await ctx.db.get(place.guestIdentityId) : null;
  return identity !== null ? personOfIdentity(ctx, identity) : null;
}

// Blocks a person, or returns the block they already have. A guest's tokens end now; an Account is refused at its next
// request, since every one reads its block (lib/callers.ts). `phone` is for someone blocked only because they used a
// blocked iPhone, with the reference that iPhone holds, if it holds one. Support's own block takes the place of such a
// block, with a reference of its own, so that lifting one leaves the other.
export async function placeBlock(
  ctx: MutationCtx,
  person: BlockedPerson,
  phone?: { reference: string | undefined },
): Promise<Doc<"blocks">> {
  const existing = await blockOn(ctx, person);
  if (existing !== null) {
    if (phone !== undefined || existing.byPhone === undefined) return existing;
    await ctx.db.delete(existing._id);
  }
  const blockId = await ctx.db.insert("blocks", {
    reference: phone?.reference ?? newReference(),
    blockedAt: Date.now(),
    byPhone: phone !== undefined ? true : undefined,
    ...person,
  });
  for (const identity of await identitiesOf(ctx, person)) {
    for (const session of await ctx.db
      .query("guestSessions")
      .withIndex("by_guest_identity", (q) => q.eq("guestIdentityId", identity._id))
      .collect()) {
      await ctx.db.delete(session._id);
    }
  }
  return (await ctx.db.get(blockId))!;
}

// Ends one person's block. When they deleted their Account while blocked, its Clerk user is deleted now.
export async function removeBlock(ctx: MutationCtx, block: Doc<"blocks">): Promise<void> {
  await ctx.db.delete(block._id);
  if (block.clerkUserId !== undefined) {
    await ctx.scheduler.runAfter(0, internal.clerk.deleteUser, { clerkUserId: block.clerkUserId });
  }
}

async function identitiesOf(ctx: QueryCtx, person: BlockedPerson): Promise<Array<Doc<"guestIdentities">>> {
  if ("guestPublicId" in person) {
    return ctx.db
      .query("guestIdentities")
      .withIndex("by_public_id", (q) => q.eq("publicId", person.guestPublicId))
      .collect();
  }
  const account = await ctx.db
    .query("accounts")
    .withIndex("by_clerk_user", (q) => q.eq("clerkUserId", person.clerkUserId))
    .unique();
  if (account === null) return [];
  return ctx.db
    .query("guestIdentities")
    .withIndex("by_account", (q) => q.eq("accountId", account._id))
    .collect();
}
