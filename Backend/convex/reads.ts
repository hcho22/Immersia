// The album and its read grants (V2-FR-37, V2-FR-41, V2-FR-43, V2-FR-45, section 9.4, open check OC-4).
//
// Before the reveal the server issues no read address for any picture, to anyone, the Host and the picture's own
// shooter included. After it, a member who was not removed (a guest who left included) or the event's Host gets the
// album: every picture in capture order across all guests, numbered, with a numbered gap where one was withdrawn or
// removed (V2-FR-45), and for each picture still there presigned GET addresses for its viewing copy and the full
// picture, valid for one minute. The bucket is private, so an object's key alone reads nothing, and a removed picture's
// objects are deleted, so an address issued before its removal stops working when they go (deletion.ts,
// storageQueue.ts). This is the one place a read address is made, and where a key could be released later should
// sealing ever need encryption.
//
// The app opens the album a page at a time (`albumPage`) and asks again for the addresses of the pictures it needs
// (`pictureAddresses`), so what a person waits for does not grow with the event. `album` is the whole of it at once,
// for every app installed before the pages. All three let in the same callers, in `openAlbum`.
import { type Infer, v } from "convex/values";
import { internal } from "./_generated/api";
import type { Doc, Id } from "./_generated/dataModel";
import { action, internalQuery, type QueryCtx } from "./_generated/server";
import { isHostOf, liveEvent, maySeeAlbum, membershipOf, resolveCaller } from "./lib/callers";
import { refusalForPlace } from "./lib/callers";
import { refuse } from "./lib/errors";
import { phaseOf } from "./lib/phase";
import { presignRead, READ_ADDRESS_SECONDS, storageConfig } from "./lib/storage";
import { countEverStored, wasEverStored } from "./pictures";

type StoredEntry = {
  number: number;
  removed: false;
  pictureId: string;
  exposureNumber: number;
  shooterName: string;
  captureTime: number;
  contentType: string;
  size: number;
  sha256: string;
  storageKey: string;
  viewStorageKey: string | null;
  // The caller took it: they may remove it (V2-FR-51) and not report it.
  mine: boolean;
};
type GapEntry = { number: number; removed: true };
type AlbumEntry = StoredEntry | GapEntry;

// Album order: capture time across all guests, then arrival, so a late picture takes its place by capture time
// (V2-FR-41) and the numbering holds still for everything already there.
function captureOrder(a: Doc<"pictures">, b: Doc<"pictures">) {
  return (a.captureTime ?? 0) - (b.captureTime ?? 0) || a._creationTime - b._creationTime;
}

const albumArgs = { eventId: v.id("events"), guestToken: v.optional(v.string()) };

// The event, to a caller who may see its album now; refused to everyone else, and before the reveal to everyone.
async function openAlbum(ctx: QueryCtx, { eventId, guestToken }: { eventId: Id<"events">; guestToken?: string }) {
  const caller = await resolveCaller(ctx, eventId, guestToken);
  const event = await liveEvent(ctx, eventId);
  const isHost = isHostOf(event, caller);
  const membership = await membershipOf(ctx, eventId, caller);
  if (!isHost && !maySeeAlbum(membership)) refuse(refusalForPlace(membership));
  // Sealed until the reveal, for everyone (V2-FR-37).
  if (phaseOf(event, Date.now()) !== "revealed") refuse("sealed");
  return { event, isHost, membership };
}

function albumEntry(
  picture: Doc<"pictures">,
  number: number,
  shooterName: string,
  membership: Doc<"memberships"> | null,
): AlbumEntry {
  if (picture.state !== "stored") return { number, removed: true };
  return {
    number,
    removed: false,
    pictureId: picture._id,
    exposureNumber: picture.exposureNumber,
    shooterName,
    captureTime: picture.captureTime ?? 0,
    contentType: picture.contentType ?? "",
    size: picture.size ?? 0,
    sha256: picture.sha256 ?? "",
    storageKey: picture.storageKey ?? "",
    viewStorageKey: picture.viewStorageKey ?? null,
    mine: membership !== null && picture.membershipId === membership._id,
  };
}

export const albumEntries = internalQuery({
  args: albumArgs,
  handler: async (ctx, args) => {
    const { event, isHost, membership } = await openAlbum(ctx, args);
    const pictures = (await ctx.db
      .query("pictures")
      .withIndex("by_event", (q) => q.eq("eventId", event._id))
      .collect())
      .filter(wasEverStored)
      .sort(captureOrder);
    const names = new Map<string, string>();
    const entries: AlbumEntry[] = [];
    for (const [index, picture] of pictures.entries()) {
      if (picture.state === "stored" && !names.has(picture.membershipId)) {
        names.set(picture.membershipId, (await ctx.db.get(picture.membershipId))?.guestName ?? "");
      }
      entries.push(albumEntry(picture, index + 1, names.get(picture.membershipId) ?? "", membership));
    }
    return { camera: event.camera, isHost, entries };
  },
});

export type AlbumPicture = Omit<StoredEntry, "storageKey" | "viewStorageKey"> & {
  url: string;
  viewUrl: string;
  expiresAt: number;
};

type Keys = { storageKey: string; viewStorageKey: string | null };

// Signs the read addresses of one reply's pictures, which all run out together.
function addressSigner() {
  const config = storageConfig();
  const expiresAt = Date.now() + READ_ADDRESS_SECONDS * 1000;
  return async ({ storageKey, viewStorageKey }: Keys) => {
    const url = (await presignRead(config, storageKey)).url;
    const viewUrl = viewStorageKey !== null ? (await presignRead(config, viewStorageKey)).url : url;
    return { url, viewUrl, expiresAt };
  };
}

function withAddresses(entries: AlbumEntry[]): Promise<Array<AlbumPicture | GapEntry>> {
  const addresses = addressSigner();
  return Promise.all(
    entries.map(async (entry) => {
      if (entry.removed) return entry;
      const { storageKey, viewStorageKey, ...picture } = entry;
      return { ...picture, ...(await addresses({ storageKey, viewStorageKey })) };
    }),
  );
}

// The revealed album, with read addresses for every picture still in it. An app that knows no pages asks again for
// fresh addresses when they run out.
export const album = action({
  args: albumArgs,
  handler: async (ctx, args): Promise<{ camera: string; isHost: boolean; entries: Array<AlbumPicture | GapEntry> }> => {
    const { camera, isHost, entries }: { camera: string; isHost: boolean; entries: AlbumEntry[] } = await ctx.runQuery(
      internal.reads.albumEntries,
      args,
    );
    return { camera, isHost, entries: await withAddresses(entries) };
  },
});

// A page's length when the app names none, about three screens of its grid, and the most entries of a page or pictures
// of `pictureAddresses` that one call signs addresses for.
const PAGE = 60;
const MOST = 200;

// Where a page ended: the last entry's place in album order, and its number. It holds a position and not a picture, so
// it stays right when that picture is removed.
const placeValidator = v.object({ captureTime: v.optional(v.number()), createdAt: v.number(), number: v.number() });
type Place = Infer<typeof placeValidator>;

const pageArgs = { ...albumArgs, after: v.optional(placeValidator), limit: v.optional(v.number()) };

type Page<Entry> = {
  camera: string;
  isHost: boolean;
  entries: Entry[];
  // Where the next page begins; null at the album's end.
  next: Place | null;
  // How many entries the whole album has, gaps included. It only grows, so an app that finds it changed between two
  // pages knows a late picture has arrived, perhaps on a page it already has.
  length: number;
  // Every picture that left the album and became a gap, so an app can drop its copy of one on any page (V2-FR-51,
  // V2-FR-53). An id alone reads nothing.
  gone: Id<"pictures">[];
};

export const albumPageEntries = internalQuery({
  args: pageArgs,
  handler: async (ctx, { after, limit = PAGE, ...args }): Promise<Page<AlbumEntry> & { uncounted: boolean }> => {
    const { event, isHost, membership } = await openAlbum(ctx, args);
    if (!Number.isInteger(limit) || limit < 1 || limit > MOST) refuse("invalid");
    const all = () => ctx.db.query("pictures");
    const ranges =
      after === undefined
        ? [all().withIndex("by_event_and_capture_time", (q) => q.eq("eventId", event._id))]
        : [
            all().withIndex("by_event_and_capture_time", (q) =>
              q.eq("eventId", event._id).eq("captureTime", after.captureTime).gt("_creationTime", after.createdAt),
            ),
            all().withIndex("by_event_and_capture_time", (q) => q.eq("eventId", event._id).gt("captureTime", after.captureTime)),
          ];
    // One more than the page holds, which says whether another follows.
    const pictures: Doc<"pictures">[] = [];
    for (const range of ranges) {
      if (pictures.length > limit) break;
      const everStored = range.filter((q) => q.or(q.eq(q.field("state"), "stored"), q.eq(q.field("everStored"), true)));
      pictures.push(...(await everStored.take(limit + 1 - pictures.length)));
    }
    const memberships = await ctx.db
      .query("memberships")
      .withIndex("by_event", (q) => q.eq("eventId", event._id))
      .collect();
    const names = new Map(memberships.map((shooter) => [shooter._id, shooter.guestName]));
    const counts = await Promise.all(
      memberships.map((shooter) => shooter.picturesEverStored ?? countEverStored(ctx, shooter._id)),
    );
    const removed = await ctx.db
      .query("pictures")
      .withIndex("by_event_and_state", (q) => q.eq("eventId", event._id).eq("state", "removed"))
      .collect();
    const before = after?.number ?? 0;
    const entries = pictures
      .slice(0, limit)
      .map((picture, index) => albumEntry(picture, before + index + 1, names.get(picture.membershipId) ?? "", membership));
    const last = pictures[limit - 1];
    return {
      camera: event.camera,
      isHost,
      entries,
      next:
        last !== undefined && pictures.length > limit
          ? { captureTime: last.captureTime, createdAt: last._creationTime, number: before + limit }
          : null,
      length: counts.reduce((sum, count) => sum + count, 0),
      gone: removed.filter(wasEverStored).map((picture) => picture._id),
      uncounted: memberships.some((shooter) => shooter.picturesEverStored === undefined),
    };
  },
});

// One page of the revealed album, with read addresses for its pictures.
export const albumPage = action({
  args: pageArgs,
  handler: async (ctx, args): Promise<Page<AlbumPicture | GapEntry>> => {
    const { entries, uncounted, ...rest }: Page<AlbumEntry> & { uncounted: boolean } = await ctx.runQuery(
      internal.reads.albumPageEntries,
      args,
    );
    // An event from before the counts reads its pictures once to find its length; the next page finds it written.
    if (uncounted) await ctx.scheduler.runAfter(0, internal.pictures.keepEverStoredCounts, { eventId: args.eventId });
    return { ...rest, entries: await withAddresses(entries) };
  },
});

export const pictureKeys = internalQuery({
  args: { ...albumArgs, pictureIds: v.array(v.id("pictures")) },
  handler: async (ctx, { pictureIds, ...args }): Promise<Array<{ pictureId: Id<"pictures"> } & Keys>> => {
    const { event } = await openAlbum(ctx, args);
    if (pictureIds.length > MOST) refuse("invalid");
    const pictures = await Promise.all(pictureIds.map((pictureId) => ctx.db.get(pictureId)));
    return pictures
      .filter((picture) => picture !== null && picture.eventId === event._id && picture.state === "stored")
      .map((picture) => ({
        pictureId: picture!._id,
        storageKey: picture!.storageKey ?? "",
        viewStorageKey: picture!.viewStorageKey ?? null,
      }));
  },
});

// Read addresses for named pictures of the revealed album. One that is no longer in it, or never was, is left out, and
// nothing says which.
export const pictureAddresses = action({
  args: { ...albumArgs, pictureIds: v.array(v.id("pictures")) },
  handler: async (
    ctx,
    args,
  ): Promise<Array<{ pictureId: Id<"pictures">; url: string; viewUrl: string; expiresAt: number }>> => {
    const pictures: Array<{ pictureId: Id<"pictures"> } & Keys> = await ctx.runQuery(internal.reads.pictureKeys, args);
    const addresses = addressSigner();
    return Promise.all(pictures.map(async ({ pictureId, ...keys }) => ({ pictureId, ...(await addresses(keys)) })));
  },
});
