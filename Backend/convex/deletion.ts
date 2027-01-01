// Delete Account (V2-FR-05, V2-FR-06, section 9.8), done on the server and safe to repeat.
//
// The app calls `deleteAccount`. The server then removes, in steps, everything section 8 holds that names the
// person: every picture they took in any event (its marker first, then its media), their Guest Names, the guest
// identities claimed into the Account and their tokens, their push tokens, their subscription link and their Roll
// ledger, keeping only purchase records and rows for accounting with the Account taken off them, and the subscription's
// record that its subscriber Rolls were given, without the Account. Events they host carry on
// without a Host (V2-FR-06). Last, the Account itself goes, and the server deletes the Clerk user through Clerk's
// Backend API, so deletion never depends on the app finishing. Clerk's `user.deleted` webhook (http.ts) runs the
// same removal for a user deleted anywhere else. Every step checks the current state first, so repeating any of it,
// or running it twice at once, ends in the same state.
import { v } from "convex/values";
import { internal } from "./_generated/api";
import type { Doc, Id } from "./_generated/dataModel";
import { action, internalMutation, internalQuery, type MutationCtx } from "./_generated/server";
import { refuse } from "./lib/errors";

// The most rows a removal's step reads of one kind of record at a time.
export const BATCH = 64;

// How much of any limit Convex sets on one mutation a removal's step may use before it leaves the rest to the next
// step. A person's pictures have no upper bound, and one picture can take five of a mutation's 4,096 reads, so the
// step counts what it has used rather than its rows. The rest is room for what a step does between two counts, up to
// `BATCH` rows of one kind.
const STEP_SHARE = 1 / 8;

async function stepIsFull(ctx: MutationCtx): Promise<boolean> {
  const metrics = await ctx.meta.getTransactionMetrics();
  return Object.values(metrics).some(({ used, remaining }) => used > (used + remaining) * STEP_SHARE);
}

export type RemovedBy = NonNullable<Doc<"pictures">["removedBy"]>;

// Removes a picture's media and keeps its number: the row keeps its event, shooter, exposure number and capture time,
// so the album shows a numbered gap in its place and a late or repeated upload of the same exposure is refused
// (section 9.8). The marker is written before the media's deletion is queued.
export async function removePicture(ctx: MutationCtx, picture: Doc<"pictures">, now: number, removedBy: RemovedBy) {
  if (picture.state === "removed") return;
  const keys = [picture.storageKey, picture.viewStorageKey].filter((key): key is string => key !== undefined);
  await ctx.db.patch(picture._id, {
    state: "removed",
    removedAt: now,
    removedBy,
    everStored: picture.state === "stored" || picture.everStored === true,
    contentType: undefined,
    size: undefined,
    sha256: undefined,
    crc32: undefined,
    storageKey: undefined,
    viewSize: undefined,
    viewSha256: undefined,
    viewStorageKey: undefined,
    storedAt: undefined,
  });
  for (const key of keys) await queueStorageDeletion(ctx, key, now);
}

export async function queueStorageDeletion(ctx: MutationCtx, storageKey: string, now: number) {
  const queued = await ctx.db
    .query("storageDeletions")
    .withIndex("by_storage_key", (q) => q.eq("storageKey", storageKey))
    .unique();
  if (queued !== null) return;
  // The first key a mutation queues starts a drain, which takes its other keys too. Only keys queued at this very
  // time are looked for, which are this mutation's own: a drain at work moves the earlier rows, so a mutation that read
  // those would conflict with it, and Convex gives up after a few conflicts in a row.
  const waiting = await ctx.db
    .query("storageDeletions")
    .withIndex("by_next_attempt", (q) => q.eq("nextAttemptAt", now))
    .first();
  await ctx.db.insert("storageDeletions", { storageKey, queuedAt: now, attempts: 0, nextAttemptAt: now });
  if (waiting === null) await ctx.scheduler.runAfter(0, internal.storageQueue.drain, {});
}

// Removes a shooter's pictures and their name, keeping the membership row with no person on it as the marker that
// their exposures are gone. Returns false when the step is full and some of them are left.
export async function removeShooter(ctx: MutationCtx, membership: Doc<"memberships">, now: number): Promise<boolean> {
  const pictures = await ctx.db
    .query("pictures")
    .withIndex("by_shooter_and_exposure", (q) => q.eq("membershipId", membership._id))
    .filter((q) => q.neq(q.field("state"), "removed"))
    .take(BATCH);
  for (const picture of pictures) {
    if (await stepIsFull(ctx)) return false;
    await removePicture(ctx, picture, now, "deletion");
  }
  if (pictures.length === BATCH || (await stepIsFull(ctx))) return false;
  await ctx.db.patch(membership._id, {
    status: "deleted",
    guestName: "",
    accountId: undefined,
    guestIdentityId: undefined,
  });
  return true;
}

// One step of an Account's removal. Returns `done` once nothing that names the person is left.
export const deleteAccountBatch = internalMutation({
  args: { clerkUserId: v.string() },
  handler: async (ctx, { clerkUserId }): Promise<{ done: boolean }> => {
    const now = Date.now();
    // The sign-in goes too, even for a person signed in with no Account yet (V2-FR-05).
    const pendingClerkDeletion = await ctx.db
      .query("clerkDeletions")
      .withIndex("by_clerk_user", (q) => q.eq("clerkUserId", clerkUserId))
      .unique();
    if (pendingClerkDeletion === null) {
      await ctx.db.insert("clerkDeletions", { clerkUserId, requestedAt: now, attempts: 0 });
    }
    const account = await ctx.db
      .query("accounts")
      .withIndex("by_clerk_user", (q) => q.eq("clerkUserId", clerkUserId))
      .unique();
    if (account === null) return { done: true };
    if (account.deletionRequestedAt === undefined) {
      // From here on the Account can do nothing but finish its deletion (requireAccount refuses it).
      await ctx.db.patch(account._id, { deletionRequestedAt: now });
    }

    // The guest identities claimed into the Account act as the Account does (V2-FR-04), so their places go too.
    const claimed = await ctx.db
      .query("guestIdentities")
      .withIndex("by_account", (q) => q.eq("accountId", account._id))
      .take(BATCH);
    const owners: Array<{ accountId: Id<"accounts"> } | { guestIdentityId: Id<"guestIdentities"> }> = [
      { accountId: account._id },
      ...claimed.map((identity) => ({ guestIdentityId: identity._id })),
    ];

    // 1. Pictures and names, everywhere, sealed or revealed.
    for (const owner of owners) {
      const memberships =
        "accountId" in owner
          ? await ctx.db
              .query("memberships")
              .withIndex("by_account", (q) => q.eq("accountId", owner.accountId))
              .take(BATCH)
          : await ctx.db
              .query("memberships")
              .withIndex("by_guest_identity", (q) => q.eq("guestIdentityId", owner.guestIdentityId))
              .take(BATCH);
      for (const membership of memberships) {
        if (!(await removeShooter(ctx, membership, now))) return { done: false };
      }
      if (memberships.length === BATCH) return { done: false };
    }

    // 2. Events they host run on to their reveal with no Host (V2-FR-06).
    const hosted = await ctx.db
      .query("events")
      .withIndex("by_host", (q) => q.eq("hostAccountId", account._id))
      .take(BATCH);
    for (const event of hosted) await ctx.db.patch(event._id, { hostAccountId: undefined, hostLeftAt: now });
    if (hosted.length === BATCH) return { done: false };

    // 3. Push tokens, of the Account and of its claimed identities.
    for (const owner of owners) {
      if (await stepIsFull(ctx)) return { done: false };
      const tokens =
        "accountId" in owner
          ? await ctx.db
              .query("pushTokens")
              .withIndex("by_account", (q) => q.eq("accountId", owner.accountId))
              .take(BATCH)
          : await ctx.db
              .query("pushTokens")
              .withIndex("by_guest_identity", (q) => q.eq("guestIdentityId", owner.guestIdentityId))
              .take(BATCH);
      for (const token of tokens) {
        // An installation's row can also carry the phone's own guest identity, which was never claimed into this
        // Account; that part stays.
        const unclaimedGuest = token.guestIdentityId !== undefined && !claimed.some((identity) => identity._id === token.guestIdentityId);
        if ("accountId" in owner && unclaimedGuest) await ctx.db.patch(token._id, { accountId: undefined });
        else await ctx.db.delete(token._id);
      }
      if (tokens.length === BATCH) return { done: false };
    }

    // 4. The claimed guest identities and their tokens.
    for (const identity of claimed) {
      if (await stepIsFull(ctx)) return { done: false };
      const sessions = await ctx.db
        .query("guestSessions")
        .withIndex("by_guest_identity", (q) => q.eq("guestIdentityId", identity._id))
        .take(BATCH);
      for (const session of sessions) await ctx.db.delete(session._id);
      if (sessions.length === BATCH) return { done: false };
      await ctx.db.delete(identity._id);
    }
    if (claimed.length === BATCH) return { done: false };

    // 5. The subscription link to the Account. The row stays without it, as the record that this subscription's
    // subscriber Rolls were given, so they never come again to another Account (V2-FR-62, V2-FR-63).
    const links = await ctx.db
      .query("subscriptionLinks")
      .withIndex("by_account", (q) => q.eq("accountId", account._id))
      .take(BATCH);
    for (const link of links) await ctx.db.patch(link._id, { accountId: undefined, accountDeletedAt: now });
    if (links.length === BATCH) return { done: false };

    // 6. The Account's Roll purchases stay for accounting and refunds, without the Account or its purchase token.
    const purchases = await ctx.db
      .query("purchases")
      .withIndex("by_account", (q) => q.eq("accountId", account._id))
      .take(BATCH);
    for (const purchase of purchases) await ctx.db.patch(purchase._id, { accountId: undefined, appAccountToken: undefined });
    if (purchases.length === BATCH) return { done: false };
    if (account.appAccountToken !== undefined) {
      // A purchase seen before it was credited still carries the token; it no longer names anyone.
      const unassigned = await ctx.db
        .query("purchases")
        .withIndex("by_app_account_token", (q) => q.eq("appAccountToken", account.appAccountToken))
        .take(BATCH);
      for (const purchase of unassigned) await ctx.db.patch(purchase._id, { appAccountToken: undefined });
      if (unassigned.length === BATCH) return { done: false };
    }

    // 7. The Roll ledger: Apple's purchase, refund and reversal rows stay for accounting with no Account on them;
    // every other row goes, and so do the Rolls in the balance.
    const ledger = await ctx.db
      .query("rollLedger")
      .withIndex("by_account", (q) => q.eq("accountId", account._id))
      .take(BATCH);
    for (const row of ledger) {
      if (row.appleTransactionId !== undefined) await ctx.db.patch(row._id, { accountId: undefined });
      else await ctx.db.delete(row._id);
    }
    if (ledger.length === BATCH) return { done: false };

    // 8. The Account.
    await ctx.db.delete(account._id);
    return { done: true };
  },
});

// Removes an Account to its end, one step at a time, each scheduling the next. Convex runs a scheduled mutation until
// it succeeds, where an action that calls mutations ends at the first one refused, as when the deployment writes more
// a second than it may, and leaves the person half removed.
export const removeAccount = internalMutation({
  args: { clerkUserId: v.string() },
  handler: async (ctx, { clerkUserId }): Promise<{ done: boolean }> => {
    const { done } = await ctx.runMutation(internal.deletion.deleteAccountBatch, { clerkUserId });
    if (!done) await ctx.scheduler.runAfter(0, internal.deletion.removeAccount, { clerkUserId });
    // `deleteAccount` asks Clerk itself; this is for when it no longer waits.
    else await ctx.scheduler.runAfter(60_000, internal.clerk.deleteUser, { clerkUserId });
    return { done };
  },
});

export const isRemoved = internalQuery({
  args: { clerkUserId: v.string() },
  handler: async (ctx, { clerkUserId }): Promise<boolean> => {
    const account = await ctx.db
      .query("accounts")
      .withIndex("by_clerk_user", (q) => q.eq("clerkUserId", clerkUserId))
      .unique();
    return account === null;
  },
});

// Delete Account, for the signed-in person, blocked or not. Returns once the server holds nothing that names them and
// Clerk has deleted the user. When Clerk cannot be reached it throws after the server's own removal; the server keeps
// retrying Clerk's deletion, and the app may simply ask again. A blocked person's Clerk user stays until the block is
// lifted, since signing in again would make a new one the block does not name.
export const deleteAccount = action({
  args: {},
  handler: async (ctx): Promise<{ deleted: true }> => {
    const identity = await ctx.auth.getUserIdentity();
    if (identity === null) refuse("unauthenticated");
    const clerkUserId = identity.subject;
    let { done } = await ctx.runMutation(internal.deletion.removeAccount, { clerkUserId });
    while (!done) {
      await new Promise((resolve) => setTimeout(resolve, 500));
      done = await ctx.runQuery(internal.deletion.isRemoved, { clerkUserId });
    }
    const clerk = await ctx.runAction(internal.clerk.deleteUser, { clerkUserId });
    if (!clerk.deleted && !clerk.keptForBlock) throw new Error("Clerk could not delete the user yet; the server will keep trying");
    return { deleted: true };
  },
});

// Clerk deleted the user (its `user.deleted` webhook): remove what the server holds, and stop asking Clerk. Each step
// schedules the next, as in `removeAccount`, so Clerk has its answer after the first.
export const userDeletedAtClerk = internalMutation({
  args: { clerkUserId: v.string() },
  handler: async (ctx, { clerkUserId }) => {
    const { done } = await ctx.runMutation(internal.deletion.deleteAccountBatch, { clerkUserId });
    if (done) await ctx.runMutation(internal.clerk.forgetDeletion, { clerkUserId });
    else await ctx.scheduler.runAfter(0, internal.deletion.userDeletedAtClerk, { clerkUserId });
  },
});
