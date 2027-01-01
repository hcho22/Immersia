// What Immersia's operator uses to answer reports (v2 PRD V2-FR-54, OQ-12): the open reports, with those past the 48
// hours the operator answers within, removing a reported picture from any event, a deleted Host's included (V2-FR-06),
// and closing a report with the picture kept; and blocking a person from every Group Film, with its undo (V2-FR-58).
// These are internal functions: they run only from the Convex dashboard or
// `npx convex run` with the deployment's key, never from the app or a browser.
import { v } from "convex/values";
import type { Doc, Id } from "./_generated/dataModel";
import { internalMutation, internalQuery, type QueryCtx } from "./_generated/server";
import { removePicture } from "./deletion";
import { resolveReportsFor } from "./hosting";
import { type BlockedPerson, blockOn, personOfPlace, placeBlock, readReference, removeBlock } from "./lib/blocks";
import { SUPPORT_RESPONSE_MS } from "./lib/config";

async function hostOf(ctx: QueryCtx, event: Doc<"events">): Promise<BlockedPerson | null> {
  const host = event.hostAccountId !== undefined ? await ctx.db.get(event.hostAccountId) : null;
  return host !== null ? { clerkUserId: host.clerkUserId } : null;
}

async function isBlocked(ctx: QueryCtx, person: BlockedPerson | null): Promise<boolean> {
  return person !== null && (await blockOn(ctx, person)) !== null;
}

// Every report not yet resolved, oldest first, with whether it is past the response time.
export const openReports = internalQuery({
  args: {},
  handler: async (ctx) => {
    const now = Date.now();
    const open = await ctx.db
      .query("reports")
      .withIndex("by_resolution", (q) => q.eq("resolvedAt", undefined))
      .collect();
    const rows = [];
    for (const report of open.sort((a, b) => a.at - b.at)) {
      const event = await ctx.db.get(report.eventId);
      const picture = await ctx.db.get(report.pictureId);
      const shooter = picture !== null ? await ctx.db.get(picture.membershipId) : null;
      rows.push({
        reportId: report._id,
        eventId: report.eventId,
        eventTitle: event?.title ?? "",
        hostLeft: event !== null && event.hostAccountId === undefined,
        pictureId: report.pictureId,
        pictureState: picture?.state ?? "removed",
        shooterName: shooter?.guestName ?? "",
        shooterBlocked: shooter !== null && (await isBlocked(ctx, await personOfPlace(ctx, shooter))),
        hostBlocked: event !== null && (await isBlocked(ctx, await hostOf(ctx, event))),
        reason: report.reason,
        reportedAt: report.at,
        delivered: report.deliveredAt !== undefined,
        overdue: now - report.at > SUPPORT_RESPONSE_MS,
      });
    }
    return rows;
  },
});

// Support removes a picture for everyone, in any event (V2-FR-54), and closes its reports.
export const removePictureForSupport = internalMutation({
  args: { pictureId: v.id("pictures") },
  handler: async (ctx, { pictureId }) => {
    const picture = await ctx.db.get(pictureId);
    if (picture === null) return { removed: false };
    const now = Date.now();
    await removePicture(ctx, picture, now, "support");
    await resolveReportsFor(ctx, pictureId, now, "removed");
    return { removed: true };
  },
});

// Support closes the reports about a picture it keeps.
export const keepPicture = internalMutation({
  args: { pictureId: v.id("pictures") },
  handler: async (ctx, { pictureId }) => {
    await resolveReportsFor(ctx, pictureId, Date.now(), "kept");
    return { resolved: true };
  },
});

type BlockTarget = {
  pictureId?: Id<"pictures">;
  membershipId?: Id<"memberships">;
  hostOfEventId?: Id<"events">;
  clerkUserId?: string;
};

// Who support means: whoever took a picture, holds a place in an event, hosts an event, or has an Account with this
// Clerk user. Null when there is no such picture, place, event or Account, or the person already deleted their Account
// or guest identity, after which the server holds nothing to know them by.
async function personMeant(ctx: QueryCtx, target: BlockTarget): Promise<BlockedPerson | null> {
  if (Object.values(target).filter((value) => value !== undefined).length !== 1) {
    throw new Error("Name one of pictureId, membershipId, hostOfEventId or clerkUserId");
  }
  if (target.clerkUserId !== undefined) {
    const { clerkUserId } = target;
    const account = await ctx.db
      .query("accounts")
      .withIndex("by_clerk_user", (q) => q.eq("clerkUserId", clerkUserId))
      .unique();
    return account !== null ? { clerkUserId } : null;
  }
  if (target.hostOfEventId !== undefined) {
    const event = await ctx.db.get(target.hostOfEventId);
    return event !== null ? hostOf(ctx, event) : null;
  }
  const picture = target.pictureId !== undefined ? await ctx.db.get(target.pictureId) : null;
  const membershipId = target.membershipId ?? picture?.membershipId;
  const place = membershipId !== undefined ? await ctx.db.get(membershipId) : null;
  return place !== null ? personOfPlace(ctx, place) : null;
}

// What support recognizes a blocked person by: the Account's name, or the Guest Names of an identity with no Account.
// Empty once they deleted it.
async function namesOf(ctx: QueryCtx, block: Doc<"blocks">): Promise<string[]> {
  if (block.clerkUserId !== undefined) {
    const account = await ctx.db
      .query("accounts")
      .withIndex("by_clerk_user", (q) => q.eq("clerkUserId", block.clerkUserId!))
      .unique();
    return account !== null ? [account.displayName] : [];
  }
  const identity = await ctx.db
    .query("guestIdentities")
    .withIndex("by_public_id", (q) => q.eq("publicId", block.guestPublicId!))
    .unique();
  if (identity === null) return [];
  const places = await ctx.db
    .query("memberships")
    .withIndex("by_guest_identity", (q) => q.eq("guestIdentityId", identity._id))
    .collect();
  return [...new Set(places.map((place) => place.guestName))];
}

async function shown(ctx: QueryCtx, block: Doc<"blocks">) {
  return {
    reference: block.reference,
    kind: block.clerkUserId !== undefined ? ("account" as const) : ("guest" as const),
    names: await namesOf(ctx, block),
    // Blocked only for using a blocked person's iPhone.
    byPhone: block.byPhone === true,
    blockedAt: block.blockedAt,
  };
}

// Blocks a person from every Group Film (V2-FR-58): they can no longer host, join, take or send pictures, or open an
// album in the app, and a new Account with the same sign-in is refused too. It removes nothing: events they host run on
// for their guests, and their pictures stay until someone removes them. Repeating it returns the same block.
export const block = internalMutation({
  args: {
    pictureId: v.optional(v.id("pictures")),
    membershipId: v.optional(v.id("memberships")),
    hostOfEventId: v.optional(v.id("events")),
    clerkUserId: v.optional(v.string()),
  },
  handler: async (ctx, target) => {
    const person = await personMeant(ctx, target);
    if (person === null) return { blocked: false as const };
    return { blocked: true as const, ...(await shown(ctx, await placeBlock(ctx, person))) };
  },
});

// Lifts a block by its reference, as the person quotes it, for everyone it names: the person, and whoever used their
// iPhone. Everything they had is theirs again at once. The iPhone's mark at Apple goes the next time it opens a Group
// Film (phoneBlocks.ts).
export const unblock = internalMutation({
  args: { reference: v.string() },
  handler: async (ctx, { reference }) => {
    const quoted = readReference(reference);
    const found = await ctx.db
      .query("blocks")
      .withIndex("by_reference", (q) => q.eq("reference", quoted))
      .collect();
    if (found.length === 0) return { unblocked: false };
    for (const row of found) await removeBlock(ctx, row);
    await ctx.db.insert("liftedBlocks", { reference: quoted });
    return { unblocked: true };
  },
});

// Everyone blocked now, the latest first.
export const blocks = internalQuery({
  args: {},
  handler: async (ctx) => {
    const rows = await ctx.db.query("blocks").collect();
    return Promise.all(rows.reverse().map((row) => shown(ctx, row)));
  },
});
