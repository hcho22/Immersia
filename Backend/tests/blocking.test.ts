// Blocking a person from every Group Film (v2 PRD V2-FR-58, for Apple's guideline 1.2): support blocks whoever took a
// picture, holds a place or hosts an event; the person can no longer host, join, shoot or see an album, not even after
// deleting their Account or guest identity; nothing of theirs is removed; and lifting the block gives everything back.
import { afterEach, beforeEach, describe, expect, test } from "vitest";
import { api, internal } from "../convex/_generated/api";
import type { Doc, Id } from "../convex/_generated/dataModel";
import { startClerkDouble } from "./support/clerk-double";
import { type Backend, everyRow, newBackend, newHost, pictureFile, randomId, readAddresses, refusalCode, signedIn } from "./support/convex";
import { credentials, joinAsGuest, loadFilm, storePicture } from "./support/events";

let clerk: Awaited<ReturnType<typeof startClerkDouble>>;
beforeEach(async () => {
  clerk = await startClerkDouble();
});
afterEach(async () => {
  await clerk.close();
});

// Maya hosts an event Jo joined as a guest and sent a picture to; Ben hosts another one.
async function twoEvents() {
  const t = newBackend();
  const { host: maya } = await newHost(t, "user_maya", "Maya");
  const { host: ben } = await newHost(t, "user_ben", "Ben");
  const first = await loadFilm(maya);
  const second = await loadFilm(ben, { title: "Ben's party" });
  const jo = await joinAsGuest(t, first.joinCode, "Jo");
  await storePicture(t, first.eventId, 1, { guestToken: jo.token });
  const [picture] = await t.run((ctx) => ctx.db.query("pictures").collect());
  return { t, maya, ben, first, second, jo, picture: picture! };
}

const newAccount = { displayName: "Maya", ageConfirmed: true, ageConfirmation: "birthMonthAndYear" } as const;

async function uploadRequest(eventId: Id<"events">, guestToken?: string) {
  const file = await pictureFile(1024);
  return { eventId, exposureNumber: 2, captureTime: Date.now(), contentType: file.contentType, size: file.size, sha256: file.sha256, guestToken };
}

async function blockShooterOf(t: Backend, picture: Doc<"pictures">): Promise<string> {
  const reply = await t.mutation(internal.support.block, { pictureId: picture._id });
  if (!reply.blocked) throw new Error("expected a block");
  return reply.reference;
}

describe("blocking a guest", () => {
  test("a guest blocked from a reported picture is out of every event, with the tokens they held", async () => {
    const { t, first, second, jo, picture } = await twoEvents();
    const reference = await blockShooterOf(t, picture);
    expect(reference).toMatch(/^[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}$/);

    expect(await t.query(api.joining.preview, { code: second.joinCode, guest: jo.guest })).toEqual({ status: "blocked", blockReference: reference });
    expect(
      await Promise.all([
        refusalCode(t.mutation(api.joining.join, { code: second.joinCode, guestName: "Someone else", guest: jo.guest })),
        refusalCode(t.mutation(api.joining.join, { code: first.joinCode, guestName: "Jo", guest: jo.guest })),
        refusalCode(t.mutation(api.guests.startSession, { ...jo.guest, eventId: first.eventId })),
        refusalCode(
          t.mutation(api.pushTokens.registerGuest, { installationId: randomId(), token: "ab".repeat(32), environment: "sandbox", guest: jo.guest }),
        ),
      ]),
    ).toEqual(["blocked", "blocked", "blocked", "blocked"]);
    // The token they already had is over too, so a phone mid-event sends nothing more.
    expect(await refusalCode(t.action(api.pictures.requestUpload, await uploadRequest(first.eventId, jo.token)))).toBe("guestTokenRefused");

    // Someone else still joins.
    expect((await joinAsGuest(t, second.joinCode, "Sam")).guestName).toBe("Sam");
  });

  test("removes nothing, and lifting it gives the guest their place and album back", async () => {
    const { t, first, jo, picture } = await twoEvents();
    const reference = await blockShooterOf(t, picture);
    // The phone learns of the block beside the place it still has, so it keeps what waits on it.
    expect(await t.query(api.joining.standing, { eventId: first.eventId, guest: jo.guest })).toMatchObject({ place: "joined", blockReference: reference });
    expect(await t.run((ctx) => ctx.db.get(picture._id))).toEqual(picture);

    await t.mutation(internal.proofs.revealProofEvent, { eventId: first.eventId });
    // Typed from an email: lower case, without the dash.
    expect(await t.mutation(internal.support.unblock, { reference: reference.toLowerCase().replace("-", " ") })).toEqual({ unblocked: true });
    expect((await t.query(api.joining.standing, { eventId: first.eventId, guest: jo.guest })).blockReference).toBeUndefined();
    const { token } = await t.mutation(api.guests.startSession, { ...jo.guest, eventId: first.eventId });
    expect((await readAddresses(t, { eventId: first.eventId, guestToken: token })).map((entry) => entry.shooterName)).toEqual(["Jo"]);
    expect(await t.query(internal.support.blocks, {})).toEqual([]);
    expect(await t.mutation(internal.support.unblock, { reference })).toEqual({ unblocked: false });
  });

  test("outlives Delete Guest Identity, which still removes their name and pictures", async () => {
    const { t, second, jo, picture } = await twoEvents();
    await blockShooterOf(t, picture);
    expect(await t.mutation(api.identities.deleteGuestIdentity, { guest: jo.guest })).toEqual({ deleted: true, blocked: true });
    await t.finishInProgressScheduledFunctions();
    expect((await t.run((ctx) => ctx.db.get(picture._id)))?.state).toBe("removed");
    expect((await everyRow(t)).filter(({ row }) => JSON.stringify(row).includes('"Jo"'))).toEqual([]);

    expect((await t.query(api.joining.preview, { code: second.joinCode, guest: jo.guest })).status).toBe("blocked");
    expect(await refusalCode(t.mutation(api.joining.join, { code: second.joinCode, guestName: "Jo", guest: jo.guest }))).toBe("blocked");
  });

  test("a blocked guest cannot move into an Account, and a guest who did is blocked with it", async () => {
    const { t, ben, first, jo, picture } = await twoEvents();
    const reference = await blockShooterOf(t, picture);
    expect(await refusalCode(ben.mutation(api.identities.claim, { guest: jo.guest }))).toBe("blocked");
    await t.mutation(internal.support.unblock, { reference });

    await ben.mutation(api.identities.claim, { guest: jo.guest });
    await blockShooterOf(t, picture);
    expect((await ben.query(api.accounts.me, {})).state).toBe("blocked");
    // The phone's own guest identity is no way round its Account's block.
    expect(await refusalCode(t.mutation(api.joining.join, { code: first.joinCode, guestName: "Jo", guest: jo.guest }))).toBe("blocked");
  });
});

describe("blocking a Host", () => {
  test("closes the Account: no hosting, joining or shopping, while the events they host run on", async () => {
    const { t, maya, first, second } = await twoEvents();
    const reply = await t.mutation(internal.support.block, { hostOfEventId: first.eventId });
    expect(reply).toMatchObject({ blocked: true, kind: "account", names: ["Maya"] });
    const reference = (reply as { reference: string }).reference;
    expect(await maya.query(api.accounts.me, {})).toEqual({ state: "blocked", reference });
    expect(
      await Promise.all([
        refusalCode(loadFilm(maya)),
        refusalCode(maya.query(api.hosting.view, { eventId: first.eventId })),
        refusalCode(maya.mutation(api.joining.join, { code: second.joinCode, guestName: "Maya" })),
        refusalCode(maya.query(api.joining.mine, {})),
        refusalCode(maya.mutation(api.purchases.shoppingToken, {})),
        refusalCode(maya.mutation(api.accounts.createAccount, newAccount)),
      ]),
    ).toEqual(["blocked", "blocked", "blocked", "blocked", "blocked", "blocked"]);

    // Her guests notice nothing: the link still takes a new guest.
    const sam = await joinAsGuest(t, first.joinCode, "Sam");
    expect((await t.query(api.joining.memberView, { eventId: first.eventId, guestToken: sam.token })).event.hostName).toBe("Maya");

    await t.mutation(internal.support.unblock, { reference });
    expect((await maya.query(api.hosting.view, { eventId: first.eventId })).title).toBe("Ana & Leo");
  });

  test("outlives Delete Account: the sign-in stays at Clerk until the block is lifted, then goes", async () => {
    const { t, maya, first } = await twoEvents();
    const reply = await t.mutation(internal.support.block, { hostOfEventId: first.eventId });
    const reference = (reply as { reference: string }).reference;
    expect(await maya.action(api.deletion.deleteAccount, {})).toEqual({ deleted: true });
    expect((await everyRow(t)).filter(({ row }) => JSON.stringify(row).includes("Maya"))).toEqual([]);
    expect(clerk.requests).toEqual([]);
    // The same sign-in cannot start again with a new Account.
    expect(await maya.query(api.accounts.me, {})).toEqual({ state: "blocked", reference });
    expect(await refusalCode(maya.mutation(api.accounts.createAccount, newAccount))).toBe("blocked");

    await t.mutation(internal.support.unblock, { reference });
    await t.finishAllScheduledFunctions(() => undefined);
    expect(clerk.requests.map((request) => [request.method, request.path])).toEqual([["DELETE", "/v1/users/user_maya"]]);
    expect((await everyRow(t)).filter(({ row }) => JSON.stringify(row).includes("user_maya"))).toEqual([]);
  });

  test("a blocked person can still sign this iPhone out of its alerts, and gets none", async () => {
    const { t, maya, ben, first, jo, picture } = await twoEvents();
    await ben.mutation(api.joining.join, { code: first.joinCode, guestName: "Ben" });
    const phones = { maya: "aa".repeat(32), ben: "bb".repeat(32), jo: "cc".repeat(32) };
    const mayasInstallation = randomId();
    await maya.mutation(api.pushTokens.register, { installationId: mayasInstallation, token: phones.maya, environment: "sandbox" });
    await ben.mutation(api.pushTokens.register, { installationId: randomId(), token: phones.ben, environment: "sandbox" });
    await t.mutation(api.pushTokens.registerGuest, { installationId: randomId(), token: phones.jo, environment: "sandbox", guest: jo.guest });
    await t.mutation(internal.support.block, { hostOfEventId: first.eventId });
    await blockShooterOf(t, picture);
    await t.run((ctx) => ctx.db.patch(first.eventId, { state: "revealed", alertSentAt: undefined }));
    const alert = await t.mutation(internal.pushTokens.claimFilmReadyAlert, { eventId: first.eventId });
    expect(alert?.tokens.map((phone) => phone.token)).toEqual([phones.ben]);

    expect(await maya.mutation(api.pushTokens.unregister, { installationId: mayasInstallation })).toEqual({ unregistered: true });
    expect((await t.run((ctx) => ctx.db.query("pushTokens").collect())).map((row) => row.token)).not.toContain(phones.maya);
  });
});

describe("support's commands", () => {
  test("a person is blocked once, and the list and the open reports show it", async () => {
    const { t, first, picture } = await twoEvents();
    const sam = await joinAsGuest(t, first.joinCode, "Sam");
    await t.mutation(internal.proofs.revealProofEvent, { eventId: first.eventId });
    await t.mutation(api.reports.report, { eventId: first.eventId, pictureId: picture._id, reason: "harassment", guestToken: sam.token });
    expect(await t.query(internal.support.openReports, {})).toMatchObject([{ shooterName: "Jo", shooterBlocked: false, hostBlocked: false }]);
    const reference = await blockShooterOf(t, picture);
    expect(await blockShooterOf(t, picture)).toBe(reference);
    expect(await t.query(internal.support.blocks, {})).toMatchObject([{ reference, kind: "guest", names: ["Jo"] }]);
    expect(await t.query(internal.support.openReports, {})).toMatchObject([{ shooterBlocked: true, hostBlocked: false }]);
  });

  test("nobody is blocked when the person is already deleted or there is no such Account", async () => {
    const { t, jo, picture } = await twoEvents();
    await t.mutation(api.identities.deleteGuestIdentity, { guest: jo.guest });
    await t.finishInProgressScheduledFunctions();
    expect(await t.mutation(internal.support.block, { pictureId: picture._id })).toEqual({ blocked: false });
    expect(await t.mutation(internal.support.block, { clerkUserId: "user_mistyped" })).toEqual({ blocked: false });
    await expect(t.mutation(internal.support.block, {})).rejects.toThrow("Name one of");
    expect(await t.query(internal.support.blocks, {})).toEqual([]);
  });
});
