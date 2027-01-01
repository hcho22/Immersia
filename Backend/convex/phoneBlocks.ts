// What a blocked iPhone's mark at Apple means for the person using it (v2 PRD V2-FR-58). A block covers the iPhone its
// person used: that iPhone carries one bit at Apple (lib/deviceCheck.ts), which a new guest identity or a new Account
// does not clear, and whoever asks from it is blocked too. The server learns only whether the iPhone that asks is
// marked. It keeps nothing of an iPhone, so the reference the iPhone holds ties its mark to a block.
import { v } from "convex/values";
import { internalMutation, internalQuery, type QueryCtx } from "./_generated/server";
import { type BlockedPerson, blockOn, personOfIdentity, placeBlock, readReference, removeBlock } from "./lib/blocks";
import { blockOnGuest, guestCredentials, identityForCredentials, wellFormedCredentials, type GuestCredentials } from "./lib/callers";

const asking = { guest: v.optional(guestCredentials), clerkUserId: v.optional(v.string()), reference: v.optional(v.string()) };
type Asking = { guest?: GuestCredentials; clerkUserId?: string };

// Who is asking, with their block. A guest about to join for the first time is not known to the server yet, and is who
// their identity says; one that exists must prove it, so nobody is blocked in another's name.
async function personAsking(ctx: QueryCtx, { guest, clerkUserId }: Asking) {
  if (guest === undefined) {
    const person: BlockedPerson = { clerkUserId: clerkUserId! };
    return { person, block: await blockOn(ctx, person) };
  }
  if (!wellFormedCredentials(guest)) return null;
  const block = await blockOnGuest(ctx, guest);
  const identity = await identityForCredentials(ctx, guest);
  if (identity !== null) return { person: await personOfIdentity(ctx, identity), block };
  const taken = await ctx.db
    .query("guestIdentities")
    .withIndex("by_public_id", (q) => q.eq("publicId", guest.publicId))
    .unique();
  return taken === null ? { person: { guestPublicId: guest.publicId }, block } : null;
}

export const isBlocked = internalQuery({
  args: asking,
  handler: async (ctx, who) => ((await personAsking(ctx, who))?.block ?? null) !== null,
});

// Settles the person and the iPhone they ask from, and says whether the iPhone is to carry the mark from now on.
export const settle = internalMutation({
  args: { ...asking, marked: v.boolean() },
  handler: async (ctx, { marked, reference, ...who }): Promise<{ blocked: boolean; mark: boolean; reference?: string }> => {
    const asked = await personAsking(ctx, who);
    if (asked === null) return { blocked: false, mark: marked };
    const { person, block } = asked;
    if (block !== null && block.byPhone === undefined) return { blocked: true, mark: true, reference: block.reference };
    const held = reference !== undefined ? readReference(reference) : undefined;
    const lifted =
      held !== undefined &&
      (await ctx.db
        .query("liftedBlocks")
        .withIndex("by_reference", (q) => q.eq("reference", held))
        .first()) !== null;
    // Blocked only for a marked iPhone, they are free on one that is not, or no longer.
    if (!marked || lifted) {
      if (block !== null) await removeBlock(ctx, block);
      return { blocked: false, mark: false };
    }
    if (block !== null) return { blocked: true, mark: true, reference: block.reference };
    const standing =
      held !== undefined &&
      (await ctx.db
        .query("blocks")
        .withIndex("by_reference", (q) => q.eq("reference", held))
        .first()) !== null;
    const placed = await placeBlock(ctx, person, { reference: standing ? held : undefined });
    return { blocked: true, mark: true, reference: placed.reference };
  },
});
