// The support relay (relay/src): a report the server posts reaches the support inbox as an email, and nothing else does
// (V2-FR-54, OQ-12). Each request here is the one the server itself made and signed; only Cloudflare's mail service is a
// stand-in.
import { afterEach, beforeEach, expect, test } from "vitest";
import { api, internal } from "../convex/_generated/api";
import relay, { type Env } from "../relay/src/index";
import { newBackend, newHost } from "./support/convex";
import { joinAsGuest, loadFilm, storePicture } from "./support/events";
import { startSupportRelay } from "./support/webhook-double";

let double: Awaited<ReturnType<typeof startSupportRelay>>;
beforeEach(async () => {
  double = await startSupportRelay();
});
afterEach(async () => {
  await double.close();
});

type Email = { to: string; from: string; subject: string; text: string };

function inbox(refusal?: Error) {
  const emails: Email[] = [];
  const env: Env = {
    EMAIL: {
      send: async (email) => {
        if (refusal !== undefined) throw refusal;
        emails.push(email);
      },
    },
    SUPPORT_REPORT_WEBHOOK_SECRET: double.secret,
    REPORT_FROM: "reports@immersia.test",
    REPORT_TO: "inbox@operator.test",
  };
  return { emails, env };
}

async function postedReport(title?: string) {
  const t = newBackend();
  const { host } = await newHost(t, "user_maya", "Maya");
  const { eventId, joinCode } = await loadFilm(host, { rolls: 2 });
  if (title !== undefined) await t.run((ctx) => ctx.db.patch(eventId, { title }));
  const jo = await joinAsGuest(t, joinCode, "Jo");
  await storePicture(t, eventId, 1, { guestToken: jo.token });
  const pictureId = await t.run(async (ctx) => (await ctx.db.query("pictures").first())!._id);
  await t.mutation(internal.proofs.revealProofEvent, { eventId });
  await t.mutation(api.reports.report, { eventId, guestToken: jo.token, pictureId, reason: "harassment" });
  await t.finishAllScheduledFunctions(() => undefined);
  expect(double.received).toHaveLength(1);
  const [report] = double.received;
  return { pictureId, raw: report!.raw, signature: report!.signature! };
}

const post = (raw: string, signature: string, env: Env) =>
  relay.fetch(new Request("https://reports.immersia.test/", { method: "POST", headers: { "x-immersia-signature": signature }, body: raw }), env);

test("a report is emailed to the support inbox with what support needs to act, never the reporter's name", async () => {
  const { emails, env } = inbox();
  const { pictureId, raw, signature } = await postedReport();
  expect((await post(raw, signature, env)).status).toBe(202);
  expect(emails).toHaveLength(1);
  const [email] = emails;
  expect(email).toMatchObject({ to: "inbox@operator.test", from: "reports@immersia.test", subject: "Picture reported: Harassment (Ana & Leo)" });
  expect(email!.text).toContain(`npx convex run support:removePictureForSupport '{"pictureId":"${pictureId}"}'`);
  expect(email!.text).not.toMatch(/\bJo\b/);
});

test("a report changed on the way, or signed with another secret, is refused and emails nobody", async () => {
  const { emails, env } = inbox();
  const { raw, signature } = await postedReport();
  expect((await post(raw.replace("harassment", "other"), signature, env)).status).toBe(401);
  expect((await post(raw, signature, { ...env, SUPPORT_REPORT_WEBHOOK_SECRET: "another-secret" })).status).toBe(401);
  expect((await post(raw, "", env)).status).toBe(401);
  expect(emails).toEqual([]);
});

test("a report Cloudflare does not take is answered with a failure, so the server sends it again", async () => {
  const { env } = inbox(Object.assign(new Error("Rate limit exceeded"), { code: "E_RATE_LIMIT_EXCEEDED" }));
  const { raw, signature } = await postedReport();
  expect((await post(raw, signature, env)).status).toBe(502);
});

test("a title with line breaks adds no line of its own to the email", async () => {
  const { emails, env } = inbox();
  const { raw, signature } = await postedReport("Ana\r\nBcc: guest@example.com\nReason: none");
  expect((await post(raw, signature, env)).status).toBe(202);
  expect(emails[0]!.subject).toBe("Picture reported: Harassment (Ana Bcc: guest@example.com Reason: none)");
  expect(emails[0]!.text.split("\n").filter((line) => line.startsWith("Reason:"))).toEqual(["Reason: Harassment"]);
});
