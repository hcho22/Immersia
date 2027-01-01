// The review code page (review-codes/src), which lets App Review read the code Clerk emails to a made-up Account
// (guideline 2.1, full access for review). It runs in Cloudflare's own runtime, with its real Durable Objects, and each
// mail is a whole message as Clerk sends one.
import { build } from "esbuild";
import { Miniflare } from "miniflare";
import { afterEach, beforeEach, expect, test } from "vitest";

const SECRET = "6f1d0c5b2a9e47838d5e";
const CLERK = "bounces+54321@clkmail.immersia.test";
let worker: Miniflare;

beforeEach(async () => {
  const bundle = await build({
    entryPoints: ["review-codes/src/index.ts"],
    bundle: true,
    format: "esm",
    write: false,
    external: ["cloudflare:workers"],
  });
  worker = new Miniflare({
    modules: true,
    script: bundle.outputFiles[0]!.text,
    compatibilityDate: "2026-07-01",
    durableObjects: { CODES: { className: "LatestCode", useSQLite: true } },
    bindings: { REVIEW_PAGE_SECRET: SECRET, CODE_SENDER_DOMAIN: "immersia.test" },
    unsafeTriggerHandlers: true,
  });
  await worker.ready;
});
afterEach(async () => {
  await worker.dispose();
});

async function mail(to: string, subject: string, from = CLERK) {
  const address = new URL("http://localhost/cdn-cgi/handler/email");
  address.searchParams.set("from", from);
  address.searchParams.set("to", to);
  address.searchParams.set("format", "json");
  const body = [
    `From: Immersia <notifications@immersia.test>`,
    `To: ${to}`,
    `Subject: ${subject}`,
    `Message-ID: <${crypto.randomUUID()}@clkmail.immersia.test>`,
    "MIME-Version: 1.0",
    "Content-Type: text/plain; charset=utf-8",
    "",
    "Your verification code is in the subject. Do not share it. Reference 998877.",
    "",
  ].join("\r\n");
  const handled = await worker.dispatchFetch(address, { method: "POST", body });
  return (await handled.json()) as { outcome: string; rejectReason?: string };
}

async function page(path: string) {
  const response = await worker.dispatchFetch(`http://localhost${path}`);
  return { status: response.status, text: await response.text() };
}

test("the page shows the newest code its own address received", async () => {
  expect((await page(`/${SECRET}/reviewer`)).text).toContain("No sign-in code yet");
  await mail("reviewer@immersia.test", "111222 is your verification code");
  await mail("Reviewer@immersia.test", "424242 is your verification code");
  await mail("host@immersia.test", "777888 is your verification code");
  const shown = (await page(`/${SECRET}/reviewer`)).text;
  expect(shown).toContain("<strong>424242</strong>");
  expect(shown).not.toMatch(/111222|777888|998877/);
});

test("nobody without the secret address learns anything", async () => {
  await mail("reviewer@immersia.test", "424242 is your verification code");
  for (const path of ["/", "/reviewer", `/${SECRET}`, `/${SECRET.slice(1)}/reviewer`, `/${SECRET}/reviewer/more`]) {
    expect(await page(path), path).toEqual({ status: 404, text: "Not found" });
  }
});

test("mail from elsewhere, and Clerk's mail without a code, is taken without a bounce and never reaches the page", async () => {
  await mail("reviewer@immersia.test", "424242 is your verification code");
  const others = [
    await mail("reviewer@immersia.test", "999999 is your verification code", "someone@notimmersia.test"),
    await mail("reviewer@immersia.test", "New device signed in to your Immersia account"),
    await mail("reviewer@immersia.test", "New device signed in, case 1234567"),
  ];
  for (const taken of others) {
    expect(taken.outcome).toBe("ok");
    expect(taken.rejectReason).toBeUndefined();
  }
  expect((await page(`/${SECRET}/reviewer`)).text).toContain("<strong>424242</strong>");
});
