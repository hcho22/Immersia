// The guest identity's two lasting changes (v2 PRD V2-FR-04, V2-FR-57): claiming it into an Account, so its places and
// pictures follow the person to any iPhone they sign in on, and deleting it, which removes all its pictures from every
// event it joined, as Delete Account does for an Account.
import { v } from "convex/values";
import { internal } from "./_generated/api";
import { internalMutation, mutation } from "./_generated/server";
import { endSessionsIn } from "./guests";
import { BATCH, removeShooter } from "./deletion";
import { blockOnGuest, guestCredentials, identityForCredentials, requireAccount } from "./lib/callers";
import { refuse } from "./lib/errors";

// Claim Guest Identity (V2-FR-04): the signed-in person takes over the phone's guest identity. Each place it holds moves
// to the Account, with its Roll, remaining exposures, name and pictures, and acts through the Account from then on;
// nothing is uploaded again. Where the Account already holds a place in the same event, both places stay as they were,
// each with its own Roll and pictures, and that one keeps answering to the phone's secret. Claiming never moves a place
// to another event or merges two. Repeating it changes nothing further; an identity claimed into another Account is
// refused.
export const claim = mutation({
  args: { guest: guestCredentials },
  handler: async (ctx, { guest }) => {
    const account = await requireAccount(ctx);
    const identity = await identityForCredentials(ctx, guest);
    if ((await blockOnGuest(ctx, guest)) !== null) refuse("blocked");
    if (identity === null) refuse("guestTokenRefused");
    if (identity.accountId !== undefined && identity.accountId !== account._id) refuse("identityClaimed");
    const now = Date.now();
    const moved: string[] = [];
    const kept: string[] = [];
    for (const membership of await ctx.db
      .query("memberships")
      .withIndex("by_guest_identity", (q) => q.eq("guestIdentityId", identity._id))
      .collect()) {
      const accountPlace = await ctx.db
        .query("memberships")
        .withIndex("by_event_and_account", (q) => q.eq("eventId", membership.eventId).eq("accountId", account._id))
        .unique();
      if (accountPlace !== null) {
        kept.push(membership.eventId);
        continue;
      }
      await ctx.db.patch(membership._id, { accountId: account._id, guestIdentityId: undefined });
      await endSessionsIn(ctx, identity._id, membership.eventId);
      moved.push(membership.eventId);
    }
    if (identity.accountId === undefined) await ctx.db.patch(identity._id, { accountId: account._id, claimedAt: now });
    return { moved, kept };
  },
});

// Delete Guest Identity (V2-FR-57): a guest who never signed in removes every picture of theirs from every event the
// identity joined, each leaving a numbered gap, and the identity itself, its tokens and its push token. The phone
// deletes what waits on it and the Instant prints it keeps. A claimed identity is deleted with its Account instead.
// What one mutation cannot hold is removed right after the answer. A block on the guest stays (lib/blocks.ts), so the
// answer says whether there is one: the phone then keeps the identity, which would otherwise come back as a new one.
export const deleteGuestIdentity = mutation({
  args: { guest: guestCredentials },
  handler: async (ctx, { guest }) => {
    const identity = await identityForCredentials(ctx, guest);
    const blocked = (await blockOnGuest(ctx, guest)) !== null;
    if (identity === null) return { deleted: true, blocked };
    if (identity.accountId !== undefined) refuse("identityClaimed");
    // No secret matches an empty verifier, so the identity can no longer join, claim or start a session while the rest
    // of it is removed.
    await ctx.db.patch(identity._id, { secretVerifier: "" });
    await ctx.runMutation(internal.identities.removeGuestIdentity, { guestIdentityId: identity._id });
    return { deleted: true, blocked };
  },
});

// One step of a guest identity's removal, which schedules the next one until nothing of the identity is left. Its
// tokens go first, since they work without the secret.
export const removeGuestIdentity = internalMutation({
  args: { guestIdentityId: v.id("guestIdentities") },
  handler: async (ctx, { guestIdentityId }): Promise<void> => {
    if ((await ctx.db.get(guestIdentityId)) === null) return;
    const next = async (): Promise<void> => {
      await ctx.scheduler.runAfter(0, internal.identities.removeGuestIdentity, { guestIdentityId });
    };
    const sessions = await ctx.db
      .query("guestSessions")
      .withIndex("by_guest_identity", (q) => q.eq("guestIdentityId", guestIdentityId))
      .take(BATCH);
    for (const session of sessions) await ctx.db.delete(session._id);
    if (sessions.length === BATCH) return next();
    const memberships = await ctx.db
      .query("memberships")
      .withIndex("by_guest_identity", (q) => q.eq("guestIdentityId", guestIdentityId))
      .take(BATCH);
    const now = Date.now();
    for (const membership of memberships) if (!(await removeShooter(ctx, membership, now))) return next();
    if (memberships.length === BATCH) return next();
    const tokens = await ctx.db
      .query("pushTokens")
      .withIndex("by_guest_identity", (q) => q.eq("guestIdentityId", guestIdentityId))
      .take(BATCH);
    for (const row of tokens) {
      if (row.accountId === undefined) await ctx.db.delete(row._id);
      else await ctx.db.patch(row._id, { guestIdentityId: undefined });
    }
    if (tokens.length === BATCH) return next();
    await ctx.db.delete(guestIdentityId);
  },
});
