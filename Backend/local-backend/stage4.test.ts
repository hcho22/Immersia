// Stage 4's server end to end on Convex's own local backend: the functions pushed with Convex's CLI as a real deployment
// is, run in the backend's own runtimes (Apple's signatures are checked in its Node runtime), and called through the
// HTTP API the app uses, including by the app's own Swift client (`Packages/ImmersiaServer`). Apple is the stand-in of
// tests/support/apple-double.ts: a certificate chain made for the run, which the deployment is told to trust, and the
// App Store Server API's answers on 127.0.0.1. Nothing reaches Apple; section B of the manual validation plan is what
// Apple's sandbox shows.
import { execFile } from "node:child_process";
import { randomBytes } from "node:crypto";
import { resolve } from "node:path";
import { promisify } from "node:util";
import { afterAll, beforeAll, describe, expect, inject, test } from "vitest";
import { type AppleDouble, MONTHLY, startAppleDouble } from "../tests/support/apple-double";
import { deployFunctions, httpApi, type LocalBackend, startClerkIssuer, startConvexBackend } from "./support/stack";

// The deployment sells as the TestFlight beta's does (Backend/SETUP.md, step 10; ADR 0039): the four packs, Apple's
// sandbox alone, and no limit or free amount set, so the server's own defaults apply.
const PACK_SIZES = [10, 25, 50, 100] as const;
const pack = (rolls: (typeof PACK_SIZES)[number]) => `app.immersiacamera.FilmJournal.rolls.${rolls}`;

let backend: LocalBackend;
let clerk: Awaited<ReturnType<typeof startClerkIssuer>>;
let apple: AppleDouble;
let api: ReturnType<typeof httpApi>;

beforeAll(async () => {
  const storage = inject("storage");
  clerk = await startClerkIssuer();
  apple = await startAppleDouble();
  backend = await startConvexBackend();
  deployFunctions(backend, {
    CLERK_JWT_ISSUER_DOMAIN: clerk.issuer,
    CLERK_API_URL: clerk.issuer,
    CLERK_SECRET_KEY: "sk_test_stand_in",
    R2_ENDPOINT: storage.endpoint,
    R2_BUCKET: storage.bucket,
    R2_ACCESS_KEY_ID: storage.accessKeyId,
    R2_SECRET_ACCESS_KEY: storage.secretAccessKey,
    R2_REGION: storage.region,
    JOIN_CODE_SECRET: randomBytes(32).toString("base64url"),
    ...apple.settings,
    APPLE_ENVIRONMENTS: "Sandbox",
    ROLL_PACKS: PACK_SIZES.map((rolls) => `${pack(rolls)}:${rolls}`).join(","),
  });
  api = httpApi(backend);
}, 240_000);

afterAll(async () => {
  await backend?.stop();
  await apple?.close();
  await clerk?.close();
});

async function newAccount(userId: string) {
  const person = api.as(clerk.sessionToken(userId, 30 * 60));
  expect(
    await person.mutation("accounts:createAccount", { displayName: userId, ageConfirmed: true, ageConfirmation: "birthMonthAndYear" }),
  ).toMatchObject({ ok: true });
  const token = await person.mutation("purchases:shoppingToken");
  return { person, token: (token.value as { appAccountToken: string }).appAccountToken };
}

async function balance(person: ReturnType<typeof api.as>) {
  const reply = await person.query("rolls:balance");
  return (reply.value as { rolls: number }).rolls;
}

function notify(signedPayload: string) {
  return fetch(`${backend.siteUrl}/apple/notifications`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ signedPayload }),
  });
}

let nextId = 2_000_000_400_000_000;

// Apple completes a purchase of a pack; the answer is what the app holds and reports.
async function buy(rolls: (typeof PACK_SIZES)[number], appAccountToken: string, environment: "Production" | "Sandbox" = "Sandbox") {
  nextId += 1;
  const fields = { transactionId: String(nextId), productId: pack(rolls), appAccountToken, environment };
  return { fields, signedTransaction: await apple.purchase(fields) };
}

async function catalog(person: ReturnType<typeof api.as>) {
  const { packs, testLimit } = (await person.query("purchases:catalog")).value as {
    packs: { rolls: number }[];
    testLimit: { rolls: number; reached: boolean } | null;
  };
  return { packs: packs.map((entry) => entry.rolls), testLimit };
}

describe("buying Rolls on Convex's local backend", () => {
  test("a purchase is credited once, a refund notification removes it and its reversal brings it back", async () => {
    const { person, token } = await newAccount("user_maya");
    const start = await balance(person);
    const fields = { transactionId: "2000000300000001", productId: pack(25), appAccountToken: token };
    const signedTransaction = await apple.purchase(fields);
    const replies = await Promise.all([1, 2, 3].map(() => person.action("appStore:creditPurchase", { signedTransaction })));
    for (const reply of replies) expect(reply).toMatchObject({ ok: true, value: { state: "credited", rolls: 25 } });
    expect(await balance(person)).toBe(start + 25);

    const refundedAt = Date.now();
    await apple.update(fields.transactionId, { revocationDate: refundedAt });
    expect((await notify(await apple.notification("REFUND", { ...fields, revocationDate: refundedAt, signedDate: refundedAt }))).status).toBe(200);
    expect(await balance(person)).toBe(start);
    expect((await notify(await apple.notification("REFUND", fields, { chain: apple.forger }))).status).toBe(401);
    await apple.update(fields.transactionId, { revocationDate: undefined });
    expect((await notify(await apple.notification("REFUND_REVERSED", { ...fields, signedDate: refundedAt + 1_000 }))).status).toBe(200);
    expect(await balance(person)).toBe(start + 25);

    const forged = await person.action("appStore:creditPurchase", { signedTransaction: signedTransaction.replace(/\.[^.]+$/, ".AAAA") });
    expect(forged).toMatchObject({ ok: false, code: "purchaseRefused" });
  });

  test("the subscriber's free Rolls go to one Account, after Apple confirms the subscription", async () => {
    const maya = await newAccount("user_maya_subscriber");
    const ana = await newAccount("user_ana_subscriber");
    const subscription = await apple.subscribe({ transactionId: "2000000300000101", productId: MONTHLY });
    const mayaStart = await balance(maya.person);
    const anaStart = await balance(ana.person);
    expect(await maya.person.action("appStore:linkSubscription", { signedTransaction: subscription })).toMatchObject({
      ok: true,
      value: { state: "credited", rolls: 20 },
    });
    expect(await ana.person.action("appStore:linkSubscription", { signedTransaction: subscription })).toMatchObject({
      ok: true,
      value: { state: "linkedElsewhere" },
    });
    expect(await balance(maya.person)).toBe(mayaStart + 20);
    expect(await balance(ana.person)).toBe(anaStart);
  });

  // The captain's plan of 2026-12-30 (ADR 0039): 5 free Rolls once, at most 200 Rolls through test purchases, a refund
  // frees its Rolls, and nothing bought in the App Store counts while the public sale is held.
  test("a tester starts with 5 free Rolls, buys up to 200 for nothing, and a refund makes room again", async () => {
    const { person, token } = await newAccount("user_tester");
    expect(await balance(person)).toBe(5);
    expect(await catalog(person)).toEqual({ packs: [10, 25, 50, 100], testLimit: { rolls: 200, reached: false } });

    const paid = await buy(10, token, "Production");
    expect(await person.action("appStore:creditPurchase", { signedTransaction: paid.signedTransaction })).toMatchObject({
      ok: false,
      code: "purchaseRefused",
    });
    expect((await notify(await apple.notification("ONE_TIME_CHARGE", paid.fields))).status).toBe(200);
    expect(await balance(person)).toBe(5);

    const hundred = await buy(100, token);
    for (const { signedTransaction } of [hundred, await buy(50, token)]) {
      expect(await person.action("appStore:creditPurchase", { signedTransaction })).toMatchObject({ ok: true });
    }
    expect(await catalog(person)).toEqual({ packs: [10, 25, 50], testLimit: { rolls: 200, reached: false } });
    const last = await buy(50, token);
    expect(await person.action("appStore:creditPurchase", { signedTransaction: last.signedTransaction })).toMatchObject({
      value: { state: "credited", rolls: 50, balance: 205 },
    });
    expect(await catalog(person)).toEqual({ packs: [], testLimit: { rolls: 200, reached: true } });

    const refundedAt = Date.now();
    const refund = { revocationDate: refundedAt, signedDate: refundedAt };
    await apple.update(hundred.fields.transactionId, refund);
    expect((await notify(await apple.notification("REFUND", { ...hundred.fields, ...refund }))).status).toBe(200);
    expect(await balance(person)).toBe(105);
    expect(await catalog(person)).toEqual({ packs: [10, 25, 50, 100], testLimit: { rolls: 200, reached: false } });
    const again = await buy(25, token);
    expect(await person.action("appStore:creditPurchase", { signedTransaction: again.signedTransaction })).toMatchObject({
      value: { state: "credited", rolls: 25, balance: 130 },
    });
    // Apple reverses the refund once its room is partly taken: it stays out.
    const reversal = { revocationDate: undefined, signedDate: refundedAt + 1_000 };
    await apple.update(hundred.fields.transactionId, reversal);
    expect((await notify(await apple.notification("REFUND_REVERSED", { ...hundred.fields, ...reversal }))).status).toBe(200);
    expect(await balance(person)).toBe(130);

    // Everyone's free Rolls are one credit of 5, made with the first event.
    const created = await person.mutation("hosting:create", {
      requestId: randomBytes(16).toString("base64url"), title: "Ana & Leo", camera: "disposable", rolls: 1,
      endsAt: Date.now() + 3_600_000, revealDelayMs: 0, treatmentVersion: "film-look-5",
    });
    expect(created).toMatchObject({ ok: true });
    const history = (await person.query("rolls:history")).value as { kind: string; rolls: number }[];
    expect(history.filter((row) => row.kind === "free").map((row) => row.rolls)).toEqual([5]);
    expect(await balance(person)).toBe(129);
  });

  test("two phones buying at once cannot pass the limit: one is credited and the other settled with no Rolls", async () => {
    // Several Accounts, because which transactions meet inside the backend differs from run to run.
    for (const name of ["user_twin_1", "user_twin_2", "user_twin_3", "user_twin_4"]) {
      const { person, token } = await newAccount(name);
      const first = await buy(100, token);
      await person.action("appStore:creditPurchase", { signedTransaction: first.signedTransaction });
      const pair = [await buy(100, token), await buy(100, token)];
      const replies = await Promise.all(
        pair.map(({ signedTransaction }) => person.action("appStore:creditPurchase", { signedTransaction })),
      );
      const values = replies.map((reply) => reply.value as { state: string; rolls: number });
      expect(values.map((value) => value.state)).toEqual(["credited", "credited"]);
      expect(values.map((value) => value.rolls).sort((a, b) => a - b)).toEqual([0, 100]);
      expect(await balance(person)).toBe(205);
    }
  });

  test("the app's own Swift client buys, reports and links through the HTTP API", async () => {
    const { token } = await newAccount("user_swift");
    const full = await newAccount("user_swift_at_the_limit");
    for (const { signedTransaction } of [await buy(100, full.token), await buy(100, full.token)]) {
      expect(await full.person.action("appStore:creditPurchase", { signedTransaction })).toMatchObject({ value: { rolls: 100 } });
    }
    const over = await buy(10, full.token);
    const purchase = await apple.purchase({ transactionId: "2000000300000201", productId: pack(10), appAccountToken: token });
    const subscription = await apple.subscribe({ transactionId: "2000000300000301", productId: MONTHLY });
    const { stdout } = await promisify(execFile)(
      "swift",
      ["test", "--package-path", resolve(import.meta.dirname, "../../Packages/ImmersiaServer"), "--filter", "LocalBackendRollTests"],
      {
        env: {
          ...process.env,
          IMMERSIA_LOCAL_CONVEX_URL: backend.url,
          IMMERSIA_LOCAL_SESSION_TOKEN: clerk.sessionToken("user_swift", 30 * 60),
          IMMERSIA_LOCAL_APP_ACCOUNT_TOKEN: token,
          IMMERSIA_LOCAL_SIGNED_PURCHASE: purchase,
          IMMERSIA_LOCAL_SIGNED_SUBSCRIPTION: subscription,
          IMMERSIA_LOCAL_SESSION_TOKEN_AT_THE_LIMIT: clerk.sessionToken("user_swift_at_the_limit", 30 * 60),
          IMMERSIA_LOCAL_SIGNED_PURCHASE_PAST_THE_LIMIT: over.signedTransaction,
        },
        encoding: "utf8",
        maxBuffer: 16 * 1024 * 1024,
      },
    );
    expect(stdout).toMatch(/LocalBackendRollTests.*passed/);
    expect(stdout).not.toMatch(/skipped/);
  });
});
