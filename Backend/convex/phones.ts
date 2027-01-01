"use node";
// Whether an iPhone is a blocked person's (v2 PRD V2-FR-58). The app asks before it joins a Group Film or makes an
// Account, when it learns that its person is blocked, and when a block it knew of is gone. It sends a one-time token
// from Apple, which this server passes on to DeviceCheck and neither keeps nor logs.
//
// An iPhone that cannot be asked about is let in: no DeviceCheck key on this deployment, Apple not answering, a token
// Apple refuses. An outage at Apple must not stop a party's guests, and every block on a person holds without it.
import { v } from "convex/values";
import { internal } from "./_generated/api";
import { action } from "./_generated/server";
import { guestCredentials } from "./lib/callers";
import { DeviceCheckUnavailable, phoneBits, setPhoneBits, type PhoneBits } from "./lib/deviceCheck";
import { refuse } from "./lib/errors";

// Apple gives no length for its tokens; the ones seen are about 3,000 characters.
const DEVICE_TOKEN = /^[A-Za-z0-9+/]{16,20000}={0,2}$/;

export type PhoneReply = {
  // Whether the person asking is blocked, by support or for the iPhone they use.
  blocked: boolean;
  // Whether this iPhone carries a block's mark now; absent while Apple cannot say.
  marked?: boolean;
  // The block the mark stands for, which the iPhone keeps and sends the next time.
  reference?: string;
};

export const check = action({
  args: {
    token: v.string(),
    environment: v.union(v.literal("development"), v.literal("production")),
    guest: v.optional(guestCredentials),
    reference: v.optional(v.string()),
  },
  handler: async (ctx, { token, environment, guest, reference }): Promise<PhoneReply> => {
    if (!DEVICE_TOKEN.test(token)) refuse("invalid");
    const identity = guest === undefined ? await ctx.auth.getUserIdentity() : null;
    if (guest === undefined && identity === null) refuse("unauthenticated");
    const who = { guest, clerkUserId: identity?.subject, reference };
    const ask = async <T>(question: () => Promise<T>): Promise<T | undefined> => {
      try {
        return await question();
      } catch (error) {
        if (!(error instanceof DeviceCheckUnavailable)) throw error;
        console.warn(error.message);
        return undefined;
      }
    };
    const bits = await ask(() => phoneBits(environment, token));
    if (bits === undefined) return { blocked: await ctx.runQuery(internal.phoneBlocks.isBlocked, who) };
    const settled = await ctx.runMutation(internal.phoneBlocks.settle, { ...who, marked: bits.bit0 });
    let marked = bits.bit0;
    if (settled.mark !== marked) {
      const next: PhoneBits = { bit0: settled.mark, bit1: bits.bit1 };
      if ((await ask(async () => (await setPhoneBits(environment, token, next), true))) === true) marked = settled.mark;
    }
    // A mark Apple did not take off yet keeps its lifted reference, so the iPhone asks again.
    return { blocked: settled.blocked, marked, reference: marked ? (settled.reference ?? reference) : undefined };
  },
});
