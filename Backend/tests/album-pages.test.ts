// The album a page at a time, and addresses for named pictures (v2 PRD V2-FR-37, V2-FR-41, V2-FR-43, V2-FR-45,
// V2-FR-51, V2-FR-53; Evidence/NativeApp/album-pages-130.md): the pages are the album, to the same callers, whatever is
// removed or arrives between two of them, and what one page reads does not grow with the event.
import { convexTest } from "convex-test";
import { describe, expect, test, vi } from "vitest";
import { api, internal } from "../convex/_generated/api";
import type { Id } from "../convex/_generated/dataModel";
import type { AlbumPicture } from "../convex/reads";
import schema from "../convex/schema";
import { type Backend, modules, newBackend, newHost, refusalCode, signedIn } from "./support/convex";
import { freshToken, joinAsGuest, loadFilm, type Runner, storePicture } from "./support/events";

async function party(t: Backend = newBackend()) {
  const { host } = await newHost(t, "user_maya", "Maya");
  const { eventId, joinCode } = await loadFilm(host, { rolls: 3 });
  const jo = await joinAsGuest(t, joinCode, "Jo");
  const sam = await joinAsGuest(t, joinCode, "Sam");
  return { t, host, eventId, jo, sam };
}

type Row = { state?: "stored" | "uploading" | "removed"; everStored?: boolean; captureTime?: number };

// Pictures as the upload path and the removals leave their rows, taken in turn by the event's guests, whose counts are
// written as the upload path writes them unless the event is from before it did.
async function seed(t: Backend, eventId: Id<"events">, rows: Row[], { counted = true } = {}) {
  await t.run(async (ctx) => {
    const shooters = await ctx.db.query("memberships").withIndex("by_event", (q) => q.eq("eventId", eventId)).collect();
    for (const [index, { state = "stored", everStored = state === "stored", captureTime }] of rows.entries()) {
      const shooter = shooters[index % shooters.length]!;
      const exposureNumber = Math.floor(index / shooters.length) + 1;
      const file = state === "removed" ? {} : { storageKey: `pictures/${index}`, viewStorageKey: `views/${index}`, size: 4_000_000 + index, sha256: `sha-${index}`, contentType: "image/jpeg" };
      await ctx.db.insert("pictures", { eventId, membershipId: shooter._id, exposureNumber, state, everStored, captureTime, requestedAt: 1, ...file });
    }
    for (const [index, shooter] of shooters.entries()) {
      const own = rows.filter((_, row) => row % shooters.length === index);
      const picturesEverStored = own.filter((row) => row.everStored ?? (row.state ?? "stored") === "stored").length;
      await ctx.db.patch(shooter._id, { picturesEverStored: counted ? picturesEverStored : undefined });
    }
  });
}

type AlbumArgs = { eventId: Id<"events">; guestToken?: string };

async function pages(runner: Runner, args: AlbumArgs, limit: number) {
  const all = [await runner.action(api.reads.albumPage, { ...args, limit })];
  for (let last = all[0]!; last.next !== null; last = all.at(-1)!) {
    all.push(await runner.action(api.reads.albumPage, { ...args, limit, after: last.next }));
  }
  return all;
}

// An entry with the objects its addresses read in place of the addresses, which are signed anew each time.
function object(entry: AlbumPicture | { number: number; removed: true }) {
  if (entry.removed) return entry;
  const { expiresAt: _, ...picture } = entry;
  return { ...picture, url: new URL(entry.url).pathname, viewUrl: new URL(entry.viewUrl).pathname };
}

describe("the pages are the album (V2-FR-43, V2-FR-45)", () => {
  test("joined they hold the same entries in the same order, gaps and pictures of one moment included, and each tells the album's length", async () => {
    const { t, host, eventId, jo } = await party();
    const at = 1_780_000_000_000;
    await seed(t, eventId, [
      { captureTime: at + 9_000 },
      { captureTime: at + 5_000 }, { captureTime: at + 5_000 }, { captureTime: at + 5_000 },
      { captureTime: at + 1_000, state: "removed", everStored: true },
      // Never stored: neither takes a number.
      { captureTime: at + 2_000, state: "uploading" },
      { captureTime: at + 2_500, state: "removed" },
      {},
      { captureTime: at + 5_000, state: "removed", everStored: true },
      { captureTime: at + 7_000 },
    ]);
    await t.mutation(internal.proofs.revealProofEvent, { eventId });
    for (const [runner, args] of [[host, { eventId }], [t, { eventId, guestToken: jo.token }]] as Array<[Runner, AlbumArgs]>) {
      const album = await runner.action(api.reads.album, args);
      expect(album.entries).toHaveLength(8);
      for (const limit of [1, 3, 8, 200]) {
        const read = await pages(runner, args, limit);
        expect(read.flatMap((page) => page.entries.map(object))).toEqual(album.entries.map(object));
        expect(read.map((page) => page.entries.length)).toEqual({ 1: Array(8).fill(1), 3: [3, 3, 2], 8: [8], 200: [8] }[limit]);
        for (const page of read) {
          expect({ camera: page.camera, isHost: page.isHost, length: page.length }).toEqual({ camera: album.camera, isHost: album.isHost, length: 8 });
          expect(page.gone).toHaveLength(2);
        }
      }
    }
  });

  test("a page reads no more of an event of 600 pictures than of one of 60", async () => {
    const read = async (pictures: number, after?: { captureTime: number; createdAt: number; number: number }) => {
      const { t, eventId, jo } = await party(convexTest({ schema, modules, transactionLimits: true }) as Backend);
      await seed(t, eventId, Array.from({ length: pictures }, (_, index) => ({ captureTime: 1_000 + index })));
      await t.mutation(internal.proofs.revealProofEvent, { eventId });
      return t.run(async (ctx) => {
        await ctx.runQuery(internal.reads.albumPageEntries, { eventId, guestToken: jo.token, limit: 20, after });
        return (await ctx.meta.getTransactionMetrics()).documentsRead.used;
      });
    };
    // The page's 20 pictures and the one after them, the two guests' places, and the caller's token, event and place.
    expect(await read(60)).toBe(26);
    expect(await read(600)).toBe(26);
    expect(await read(600, { captureTime: 1_299, createdAt: 0, number: 299 })).toBe(26);
  });

  test("an event from before the server counted has the right length at once, and is counted for good", async () => {
    const { t, eventId, jo } = await party();
    await seed(t, eventId, [{ captureTime: 1 }, { captureTime: 2 }, { captureTime: 3, state: "removed", everStored: true }], { counted: false });
    const counts = () => t.run(async (ctx) => (await ctx.db.query("memberships").collect()).map((place) => [place.guestName, place.picturesEverStored ?? "uncounted"]));
    // Jo's next picture arrives before anyone opens the album.
    await storePicture(t, eventId, 9, { guestToken: jo.token });
    expect(await counts()).toEqual([["Jo", 3], ["Sam", "uncounted"]]);
    await t.mutation(internal.proofs.revealProofEvent, { eventId });
    expect((await t.action(api.reads.albumPage, { eventId, guestToken: jo.token })).length).toBe(4);
    await vi.waitFor(async () => expect(await counts()).toEqual([["Jo", 3], ["Sam", 1]]));
    expect((await t.action(api.reads.albumPage, { eventId, guestToken: jo.token })).length).toBe(4);
  });
});

describe("the pages and the addresses let in whom the album lets in (V2-FR-37, V2-FR-43, V2-FR-53, V2-FR-55)", () => {
  async function refusals(runner: Runner, args: AlbumArgs, pictureId: Id<"pictures">) {
    return {
      album: await refusalCode(runner.action(api.reads.album, args)),
      page: await refusalCode(runner.action(api.reads.albumPage, args)),
      addresses: await refusalCode(runner.action(api.reads.pictureAddresses, { ...args, pictureIds: [pictureId] })),
    };
  }
  const all = (code: string) => ({ album: code, page: code, addresses: code });

  test("nobody before the reveal; after it no stranger, no guest of another event and no removed guest; nobody once the event is deleted", async () => {
    const { t, host, eventId, jo, sam } = await party();
    await storePicture(t, eventId, 1, { guestToken: jo.token });
    const pictureId = await t.run(async (ctx) => (await ctx.db.query("pictures").first())!._id);
    for (const [runner, args] of [[host, { eventId }], [t, { eventId, guestToken: jo.token }], [t, { eventId, guestToken: sam.token }]] as Array<[Runner, AlbumArgs]>) {
      expect(await refusals(runner, args, pictureId)).toEqual(all("sealed"));
    }
    const samsPlace = await t.run(async (ctx) => (await ctx.db.query("memberships").collect()).find((place) => place.guestName === "Sam")!._id);
    await host.mutation(api.hosting.removeGuest, { eventId, membershipId: samsPlace });
    await t.mutation(internal.proofs.revealProofEvent, { eventId });
    expect(await refusals(t, { eventId, guestToken: sam.token }, pictureId)).toEqual(all("guestTokenRefused"));
    const { host: stranger } = await newHost(t, "user_stranger", "Stranger");
    expect(await refusals(stranger, { eventId }, pictureId)).toEqual(all("notAMember"));
    expect(await refusals(t, { eventId }, pictureId)).toEqual(all("unauthenticated"));
    const elsewhere = await loadFilm(signedIn(t, "user_stranger"));
    const lee = await joinAsGuest(t, elsewhere.joinCode, "Lee");
    expect(await refusals(t, { eventId, guestToken: lee.token }, pictureId)).toEqual(all("guestTokenRefused"));
    // In an album of their own, they still get nothing for a picture that is not in it.
    await t.mutation(internal.proofs.revealProofEvent, { eventId: elsewhere.eventId });
    expect(await t.action(api.reads.pictureAddresses, { eventId: elsewhere.eventId, guestToken: lee.token, pictureIds: [pictureId] })).toEqual([]);
    await host.mutation(api.hosting.deleteEvent, { eventId });
    expect(await refusals(host, { eventId }, pictureId)).toEqual(all("eventGone"));
  });

  test("one call gives no more than 200 pictures, named or in a page", async () => {
    const { t, host, eventId } = await party();
    await seed(t, eventId, [{ captureTime: 1 }]);
    await t.mutation(internal.proofs.revealProofEvent, { eventId });
    const pictureId = await t.run(async (ctx) => (await ctx.db.query("pictures").first())!._id);
    for (const limit of [0, 1.5, 201]) expect(await refusalCode(host.action(api.reads.albumPage, { eventId, limit }))).toBe("invalid");
    expect(await refusalCode(host.action(api.reads.pictureAddresses, { eventId, pictureIds: Array(201).fill(pictureId) }))).toBe("invalid");
  });
});

describe("what happens between two pages (V2-FR-41, V2-FR-51)", () => {
  test("a removed picture leaves its gap, the next page's numbers hold still, and neither a page nor its name gives an address to it", async () => {
    const { t, eventId, jo } = await party();
    const start = Date.now() - 60_000;
    const files = [];
    for (let exposure = 1; exposure <= 4; exposure += 1) {
      files.push(await storePicture(t, eventId, exposure, { guestToken: jo.token, captureTime: start + exposure }));
    }
    await t.mutation(internal.proofs.revealProofEvent, { eventId });
    const args = { eventId, guestToken: await freshToken(t, eventId, jo.guest) };
    const first = await t.action(api.reads.albumPage, { ...args, limit: 2 });
    const [, second] = first.entries as AlbumPicture[];
    await t.mutation(api.joining.removeMyPicture, { ...args, exposureNumber: 2 });
    const next = await t.action(api.reads.albumPage, { ...args, limit: 2, after: first.next! });
    expect(next.entries.map((entry) => !entry.removed && [entry.number, entry.exposureNumber])).toEqual([[3, 3], [4, 4]]);
    expect(next).toMatchObject({ next: null, length: 4, gone: [second!.pictureId] });
    const named = [first.entries[0], second, next.entries[0]].map((entry) => (entry as AlbumPicture).pictureId as Id<"pictures">);
    const addresses = await t.action(api.reads.pictureAddresses, { ...args, pictureIds: named });
    expect(addresses.map((address) => address.pictureId)).toEqual([named[0], named[2]]);
    // The addresses read the pictures' own two files.
    const sizes = await Promise.all(addresses.flatMap(({ url, viewUrl }) => [url, viewUrl]).map(async (url) => (await (await fetch(url)).arrayBuffer()).byteLength));
    expect(sizes).toEqual([files[0], files[2]].flatMap((stored) => [stored!.file.size, stored!.view.size]));
    expect(new URL(addresses[0]!.url).searchParams.get("X-Amz-Expires")).toBe("60");
  });

  test("a late picture that lands on a page already read shows in the album's length, and takes its number when the pages are read again", async () => {
    const { t, host, eventId, jo, sam } = await party();
    const start = Date.now() - 60_000;
    for (let exposure = 1; exposure <= 4; exposure += 1) {
      await storePicture(t, eventId, exposure, { guestToken: sam.token, captureTime: start + exposure * 1_000 });
    }
    await t.mutation(internal.proofs.revealProofEvent, { eventId });
    const first = await host.action(api.reads.albumPage, { eventId, limit: 2 });
    expect(first.length).toBe(4);
    await storePicture(t, eventId, 1, { guestToken: await freshToken(t, eventId, jo.guest), captureTime: start + 1_500 });
    const next = await host.action(api.reads.albumPage, { eventId, limit: 2, after: first.next! });
    expect(next.length).toBe(5);
    const again = (await pages(host, { eventId }, 2)).flatMap((page) => page.entries as AlbumPicture[]);
    expect(again.map((entry) => [entry.number, entry.shooterName, entry.exposureNumber])).toEqual([
      [1, "Sam", 1], [2, "Jo", 1], [3, "Sam", 2], [4, "Sam", 3], [5, "Sam", 4],
    ]);
  });
});
