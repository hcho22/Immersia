// The join page and the web album as a browser gets them (v2 PRD V2-FR-15, V2-FR-18, V2-FR-20, V2-FR-47, V2-FR-48): the
// Worker of Backend/worker, asking the in-memory Convex backend what it may show and reading pictures from the R2
// stand-in. Every row of V2-FR-18's table that a browser can meet has its words here, every route for everyone who can
// join, and the album only while the Host shares it.
import { describe, expect, test, vi } from "vitest";
import { api, internal } from "../convex/_generated/api";
import type { Id } from "../convex/_generated/dataModel";
import { crc32 } from "../convex/lib/crc32";
import { DAY_MS } from "../convex/lib/config";
import { deviceFor } from "../worker/src/device";
import { messagePage } from "../worker/src/pages";
import { zipStream } from "../worker/src/zip";
import { newBackend, newHost, type Backend } from "./support/convex";
import { joinAsGuest, loadFilm, storePicture } from "./support/events";
import { Tab } from "./support/tab";
import { AGENTS, joinPageWorker, unzip, words } from "./support/web";

async function hosted(setup: Parameters<typeof loadFilm>[1] = {}) {
  const t = newBackend();
  const { host } = await newHost(t, "user_maya", "Maya");
  const { eventId, joinCode } = await loadFilm(host, { rolls: 3, ...setup });
  return { t, host, eventId, joinCode, page: joinPageWorker(t) };
}

async function pictureIds(t: Backend, eventId: Id<"events">) {
  return t.run(async (ctx) =>
    (await ctx.db.query("pictures").withIndex("by_event", (q) => q.eq("eventId", eventId)).collect())
      .sort((a, b) => (a.captureTime ?? 0) - (b.captureTime ?? 0))
      .map((picture) => picture._id as string),
  );
}

// A revealed event with three pictures by two guests, the middle one removed by its shooter.
async function revealedAlbum(options: { shared: boolean } = { shared: true }) {
  const context = await hosted();
  const { t, host, eventId, joinCode } = context;
  const jo = await joinAsGuest(t, joinCode, "Jo <Jones>");
  const sam = await joinAsGuest(t, joinCode, "Sam");
  const start = Date.UTC(2026, 10, 20, 20, 0, 0);
  const first = await storePicture(t, eventId, 1, { guestToken: sam.token, captureTime: start });
  await storePicture(t, eventId, 1, { guestToken: jo.token, captureTime: start + 60_000 });
  const third = await storePicture(t, eventId, 2, { guestToken: jo.token, captureTime: start + 120_000 });
  await t.mutation(internal.proofs.revealProofEvent, { eventId });
  await t.mutation(api.joining.removeMyPicture, { eventId, guestToken: jo.token, exposureNumber: 1 });
  if (options.shared) await host.mutation(api.hosting.setWebAlbum, { eventId, on: true });
  return { ...context, jo, sam, first, third, ids: await pictureIds(t, eventId) };
}

describe("who is opening the link", () => {
  test("an iPhone that can shoot, one that is too old, one that cannot be told, and everything else", () => {
    expect(deviceFor(AGENTS.iphone26)).toBe("iphone");
    expect(deviceFor(AGENTS.iphone18)).toBe("iphoneTooOld");
    expect(deviceFor(AGENTS.iphone15)).toBe("iphoneTooOld");
    expect(deviceFor(AGENTS.iphoneInApp)).toBe("iphoneUnknown");
    expect(deviceFor(AGENTS.android)).toBe("android");
    expect(deviceFor(AGENTS.mac)).toBe("other");
    expect(deviceFor(AGENTS.firefox)).toBe("other");
    expect(deviceFor(null)).toBe("other");
    expect(deviceFor("Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148")).toBe("iphone");
    expect(deviceFor("Mozilla/5.0 (iPad; CPU OS 18_6 like Mac OS X) AppleWebKit/605.1.15 Version/26.0 Mobile/15E148 Safari/604.1")).toBe("other");
  });
});

describe("the message for everyone who cannot join (V2-FR-18)", () => {
  test("an iPhone on an iOS before 26 is told to update", async () => {
    const { page, joinCode } = await hosted();
    const response = await page.get(`/j/${joinCode}`, AGENTS.iphone18);
    expect(response.status).toBe(200);
    const text = await words(response);
    expect(text).toContain("Shooting needs iOS 26 or later. Update this iPhone to join.");
    expect(text).not.toContain("Join on this iPhone");
  });

  test("an Android phone and a computer are told shooting needs an iPhone, and where the pictures will be", async () => {
    const { page, joinCode } = await hosted();
    for (const agent of [AGENTS.android, AGENTS.mac, AGENTS.firefox]) {
      const response = await page.get(`/j/${joinCode}`, agent);
      const html = await response.clone().text();
      const text = await words(response);
      expect(text).toContain("Ana & Leo");
      expect(text).toContain("Hosted by Maya");
      expect(text).toContain("Shooting needs an iPhone on iOS 26. The pictures will be on this page after the reveal if the Host shares them.");
      expect(text).not.toContain("Join on this iPhone");
      expect(html).not.toContain("apple-itunes-app");
    }
  });

  test("before the Start Time, with the time for the reader's own time zone", async () => {
    const startsAt = Date.UTC(2031, 5, 14, 15, 30);
    const { page, joinCode } = await hosted({ startsAt, endsAt: startsAt + DAY_MS });
    const response = await page.get(`/j/${joinCode}`, AGENTS.iphone26);
    const html = await response.clone().text();
    const text = await words(response);
    expect(text).toContain("This event opens 14 June 2031 at 15:30 UTC. Come back then.");
    expect(html).toContain(`<time datetime="2031-06-14T15:30:00.000Z" data-local="moment">`);
    expect(text).not.toContain("Join on this iPhone");
  });

  test("while joining is paused, and when every Roll is taken", async () => {
    const { t, host, eventId, page, joinCode } = await hosted({ rolls: 1 });
    await host.mutation(api.hosting.setJoiningPaused, { eventId, paused: true });
    expect(await words(await page.get(`/j/${joinCode}`, AGENTS.iphone26))).toContain("Joining is paused for now.");
    await host.mutation(api.hosting.setJoiningPaused, { eventId, paused: false });
    await joinAsGuest(t, joinCode, "Jo");
    const text = await words(await page.get(`/j/${joinCode}`, AGENTS.iphone26));
    expect(text).toContain("Every Roll has been taken. The Host can add more.");
    expect(text).not.toContain("Join on this iPhone");
  });

  test("after the End Time, with the reveal time, and after the reveal with the album not shared", async () => {
    const { t, eventId, page, joinCode } = await hosted();
    await t.mutation(internal.proofs.endProofEvent, { eventId });
    const ended = await words(await page.get(`/j/${joinCode}`, AGENTS.android));
    expect(ended).toMatch(/Shooting has ended\. The album reveals \d+ \w+ \d{4} at \d\d:\d\d UTC\./);
    expect(ended).toContain("The pictures will be on this page after the reveal if the Host shares them.");
    await t.mutation(internal.proofs.revealProofEvent, { eventId });
    const revealed = await words(await page.get(`/j/${joinCode}`, AGENTS.android));
    expect(revealed).toContain("Ana & Leo");
    expect(revealed).toContain("This event's pictures are not shared on the web.");
  });

  test("a deleted event, an album that has ended and a code that never was say the event is no longer available", async () => {
    const { t, host, eventId, page, joinCode } = await hosted();
    await t.run((ctx) => ctx.db.patch(eventId, { state: "gone" }));
    const gone = await page.get(`/j/${joinCode}`, AGENTS.iphone26);
    expect(gone.status).toBe(404);
    expect(await words(gone)).toContain("This event is no longer available.");
    await t.run((ctx) => ctx.db.patch(eventId, { state: "open" }));
    await host.mutation(api.hosting.deleteEvent, { eventId });
    for (const path of [`/j/${joinCode}`, "/j/NoSuchEventCodeAtAll00", "/j/short", "/elsewhere", "/j/"]) {
      const response = await page.get(path, AGENTS.android);
      expect(response.status).toBe(404);
      const text = await words(response);
      expect(text).toContain("This event is no longer available.");
      expect(text).not.toContain("Ana");
    }
  });

  test("a replaced code says the link no longer works, and names nothing of the event", async () => {
    const { host, eventId, page, joinCode } = await hosted();
    const { joinCode: next } = await host.mutation(api.hosting.replaceJoinCode, { eventId, generation: 1 });
    const old = await page.get(`/j/${joinCode}`, AGENTS.iphone26);
    expect(old.status).toBe(410);
    const text = await words(old);
    expect(text).toContain("This link no longer works. Ask the Host for the new one.");
    expect(text).not.toContain("Ana");
    expect(await words(await page.get(`/j/${next}`, AGENTS.iphone26))).toContain("Join on this iPhone");
  });

  test("no case is an empty page or an error code: the server out of reach, a method the page does not take, too many tries", async () => {
    const { t, page, joinCode } = await hosted();
    const unreachable = joinPageWorker(t, { CONVEX_SITE_URL: undefined });
    const response = await unreachable.get(`/j/${joinCode}`);
    expect(response.status).toBe(503);
    expect(await words(response)).toContain("Immersia could not be reached just now. Try again in a moment.");
    const wrongSecret = joinPageWorker(t, { WEB_GATEWAY_SECRET: "not-the-secret-not-the-secret-not-the-secret" });
    expect(await words(await wrongSecret.get(`/j/${joinCode}`))).toContain("Immersia could not be reached just now.");
    expect((await page.request(`/j/${joinCode}`, { method: "POST" })).status).toBe(405);
    let asked = 0;
    const limited = joinPageWorker(t, { JOIN_LIMITER: { limit: async ({ key }) => ({ success: key !== "203.0.113.9" || (asked += 1) <= 2 }) } });
    const from = { "cf-connecting-ip": "203.0.113.9" };
    expect((await limited.get(`/j/${joinCode}`, AGENTS.mac, from)).status).toBe(200);
    expect((await limited.get(`/j/${joinCode}`, AGENTS.mac, from)).status).toBe(200);
    const third = await limited.get(`/j/NoSuchEventCodeAtAll00`, AGENTS.mac, from);
    expect(third.status).toBe(429);
    expect(third.headers.get("retry-after")).toBe("60");
    expect(await words(third)).toContain("Too many tries from this connection.");
    // Another address is not held back.
    expect((await limited.get(`/j/${joinCode}`, AGENTS.mac, { "cf-connecting-ip": "198.51.100.7" })).status).toBe(200);
  });
});

describe("the route for everyone who can join (V2-FR-19, V2-FR-21)", () => {
  test("an iPhone on iOS 26 gets the mini-app's card, the way in, and the full app for an account that cannot use App Clips", async () => {
    const { page, joinCode } = await hosted({ camera: "6x6", filmStock: "color" });
    const response = await page.get(`/j/${joinCode}`, AGENTS.iphone26);
    const html = await response.clone().text();
    const text = await words(response);
    expect(html).toContain(
      `<meta name="apple-itunes-app" content="app-id=1234567890, app-clip-bundle-id=app.immersiacamera.FilmJournal.Clip, app-clip-display=card">`,
    );
    expect(text).toContain("Ana & Leo");
    expect(text).toContain("Hosted by Maya");
    expect(text).toContain("6×6 · 12 exposures a Roll · Color");
    expect(text).toMatch(/Shooting ends .* The album reveals /);
    expect(text).toContain("Every picture stays sealed until the reveal.");
    expect(text).toContain("Tap Open on the Immersia card to join with nothing to install");
    expect(text).toContain("an Apple Account that cannot use App Clips, such as a child's account or one with Ask to Buy");
    expect(text).toContain("Install Immersia, then open this link again.");
    expect(html).toContain(`href="https://apps.apple.com/app/id1234567890"`);
    expect(text).not.toContain("Shooting needs");
  });

  test("an iPhone whose iOS cannot be told, as inside another app's browser, gets the way in with the requirement", async () => {
    const { page, joinCode } = await hosted();
    const text = await words(await page.get(`/j/${joinCode}`, AGENTS.iphoneInApp));
    expect(text).toContain("Join on this iPhone");
    expect(text).toContain("Shooting needs iOS 26 or later.");
  });

  test("until the app has an App Store id, the page names no store and shows no card", async () => {
    const { t, joinCode } = await hosted();
    const page = joinPageWorker(t, { APP_STORE_ID: "", APP_CLIP_BUNDLE_ID: "" });
    const html = await (await page.get(`/j/${joinCode}`, AGENTS.iphone26)).text();
    expect(html).not.toContain("apple-itunes-app");
    expect(html).not.toContain("apps.apple.com");
    expect(html).toContain("Join on this iPhone");
  });

  // An App Clip card appears only for a version Apple has released on the App Store, so while Immersia is a TestFlight
  // beta the page must not promise one (the operator's choice of the TestFlight link for the beta's join page).
  describe("while Immersia is a TestFlight beta", () => {
    const BETA = "https://testflight.apple.com/join/Ab12Cd34";

    test("an iPhone that can shoot is sent to the beta, with no App Clip card promised", async () => {
      const { t, joinCode } = await hosted();
      const page = joinPageWorker(t, { APP_STORE_ID: "", TESTFLIGHT_URL: BETA });
      const response = await page.get(`/j/${joinCode}`, AGENTS.iphone26);
      const html = await response.clone().text();
      const text = await words(response);
      expect(text).toContain("Join on this iPhone");
      expect(text).toContain(
        "Immersia is in beta on TestFlight. Install TestFlight and the Immersia beta, then open this link again to give a name, take a Roll and start shooting.",
      );
      expect(html).toContain(`<a class="action" href="${BETA}">Get the Immersia beta</a>`);
      expect(text).not.toContain("Immersia card");
      expect(text).not.toContain("nothing to install");
      expect(html).not.toContain("apple-itunes-app");
    });

    test("an Android phone and a computer get no beta link, since the beta is for iPhones", async () => {
      const { t, joinCode } = await hosted();
      const page = joinPageWorker(t, { APP_STORE_ID: "", TESTFLIGHT_URL: BETA });
      for (const agent of [AGENTS.android, AGENTS.mac, AGENTS.iphone18]) {
        expect(await (await page.get(`/j/${joinCode}`, agent)).text()).not.toContain("testflight.apple.com");
      }
    });

    test("once the app has an App Store id, the page reads as before and the beta link goes", async () => {
      const { t, joinCode } = await hosted();
      const page = joinPageWorker(t, { APP_STORE_ID: "1234567890", TESTFLIGHT_URL: BETA });
      const response = await page.get(`/j/${joinCode}`, AGENTS.iphone26);
      const html = await response.clone().text();
      const text = await words(response);
      expect(text).toContain("Tap Open on the Immersia card to join with nothing to install");
      expect(html).toContain(`href="https://apps.apple.com/app/id1234567890"`);
      expect(html).not.toContain("testflight.apple.com");
    });

    test("a setting that is not a public TestFlight link is left out, and the page reads as with none", async () => {
      const { t, joinCode } = await hosted();
      for (const setting of ["https://example.com/join/Ab12Cd34", "http://testflight.apple.com/join/Ab12Cd34", "testflight"]) {
        const page = joinPageWorker(t, { APP_STORE_ID: "", TESTFLIGHT_URL: setting });
        const response = await page.get(`/j/${joinCode}`, AGENTS.iphone26);
        const html = await response.clone().text();
        expect(await words(response)).toContain("Tap Open on the Immersia card");
        expect(html).not.toContain(setting);
      }
    });
  });

  test("Apple's association file names the app and the App Clip from configuration", async () => {
    const { t, page } = await hosted();
    const response = await page.get("/.well-known/apple-app-site-association");
    expect(response.status).toBe(200);
    expect(response.headers.get("content-type")).toBe("application/json");
    expect(await response.json()).toEqual({
      applinks: { details: [{ appIDs: ["TEAM123456.app.immersiacamera.FilmJournal"], components: [{ "/": "/j/*" }] }] },
      appclips: { apps: ["TEAM123456.app.immersiacamera.FilmJournal.Clip"] },
    });
    expect((await joinPageWorker(t, { APPLE_TEAM_ID: "" }).get("/.well-known/apple-app-site-association")).status).toBe(404);
    const noClip = await joinPageWorker(t, { APP_CLIP_BUNDLE_ID: "" }).get("/.well-known/apple-app-site-association");
    expect(Object.keys(await noClip.json())).toEqual(["applinks"]);
  });
});

describe("what the page never does (V2-FR-15, V2-FR-20)", () => {
  test("no camera, upload or file picker, nothing from another site, and a preview of the title only", async () => {
    const { page, joinCode, ids } = await revealedAlbum();
    for (const path of [`/j/${joinCode}`, `/j/${joinCode}/v/${ids[0]}`]) {
      const response = await page.get(path, AGENTS.iphone26);
      const html = await response.text();
      expect(html).not.toMatch(/<input|<form|<button|capture=|getUserMedia|type="file"|<iframe|<video|<canvas/i);
      expect(html).not.toMatch(/(src|href)="https?:\/\/(?!apps\.apple\.com\/)/);
      expect(html).not.toMatch(/og:image|twitter:image/);
      expect(html).toContain("<title>Ana &amp; Leo</title>");
      expect(html).toContain(`<meta property="og:title" content="Ana &amp; Leo">`);
      expect(response.headers.get("cache-control")).toBe("no-store");
      expect(response.headers.get("referrer-policy")).toBe("no-referrer");
      expect(response.headers.get("x-robots-tag")).toBe("noindex, nofollow");
      const policy = response.headers.get("content-security-policy")!;
      expect(policy).toContain("default-src 'none'");
      expect(policy).toContain("img-src 'self'");
      expect(policy).not.toContain("unsafe");
      const nonce = /script-src 'nonce-([^']+)'/.exec(policy)![1];
      expect(html).toContain(`<script nonce="${nonce}">`);
    }
  });

  test("a title or a name is shown as written, never as markup", async () => {
    const { page, joinCode, ids } = await revealedAlbum();
    const html = await (await page.get(`/j/${joinCode}/v/${ids[2]}`)).text();
    expect(html).toContain("Jo &lt;Jones&gt;");
    expect(html).not.toContain("<Jones>");
  });
});

describe("the view-only web album (V2-FR-47)", () => {
  test("off, the page shows only the event's title and that its pictures are not shared, and every picture address gives nothing", async () => {
    const { page, joinCode, ids } = await revealedAlbum({ shared: false });
    const response = await page.get(`/j/${joinCode}`, AGENTS.android);
    const html = await response.clone().text();
    const text = await words(response);
    expect(text).toContain("Ana & Leo");
    expect(text).toContain("This event's pictures are not shared on the web.");
    expect(html).not.toMatch(/<img|album\.zip|\/p\//);
    expect(text).not.toMatch(/Jo|Sam/);
    for (const id of ids) {
      for (const path of [`/j/${joinCode}/p/${id}/view`, `/j/${joinCode}/p/${id}/full`, `/j/${joinCode}/v/${id}`]) {
        const picture = await page.get(path);
        expect(picture.status).toBe(404);
        expect(await picture.text()).toContain("not shared on the web");
      }
    }
    expect((await page.get(`/j/${joinCode}/album.zip`)).status).toBe(404);
  });

  test("before the reveal the page shows no picture and every picture address gives nothing", async () => {
    const { t, eventId, joinCode, page } = await hosted();
    const jo = await joinAsGuest(t, joinCode, "Jo");
    await storePicture(t, eventId, 1, { guestToken: jo.token });
    const [id] = await pictureIds(t, eventId);
    const html = await (await page.get(`/j/${joinCode}`, AGENTS.android)).text();
    expect(html).not.toMatch(/<img|album\.zip|\/p\//);
    for (const path of [`/j/${joinCode}/p/${id}/view`, `/j/${joinCode}/p/${id}/full`, `/j/${joinCode}/v/${id}`, `/j/${joinCode}/album.zip`]) {
      expect((await page.get(path)).status).toBe(404);
    }
  });

  test("on, anyone with the link sees the pictures in capture order with numbered gaps, on an Android phone and a computer", async () => {
    const { page, joinCode, ids, first, third } = await revealedAlbum();
    for (const agent of [AGENTS.android, AGENTS.mac, AGENTS.firefox, AGENTS.iphone26]) {
      const response = await page.get(`/j/${joinCode}`, agent);
      expect(response.status).toBe(200);
      const html = await response.clone().text();
      const text = await words(response);
      expect(text).toContain("Ana & Leo");
      expect(text).toContain("2 pictures, in the order they were taken.");
      const order = [...html.matchAll(/<li(?: class="gap" aria-label="Picture (\d+), removed"|><a href="\/j\/[^"]+\/v\/([^"]+)">)/g)].map(
        (match) => match[1] ?? match[2],
      );
      expect(order).toEqual([`${ids[0]}?n=1`, "2", `${ids[2]}?n=3`]);
      // Guest Names are in each picture's details, not on the album.
      expect(text).not.toMatch(/Sam|Jones/);
      if (agent !== AGENTS.iphone26) expect(text).toContain("Shooting needs an iPhone on iOS 26.");
      expect(text).toContain("support@immersia.test");
    }
    const view = await page.get(`/j/${joinCode}/p/${ids[0]}/view`);
    expect(view.headers.get("content-type")).toBe("image/jpeg");
    expect(view.headers.get("cache-control")).toBe("private, no-store");
    expect(new Uint8Array(await view.arrayBuffer())).toEqual(first.view.bytes);
    const full = await page.get(`/j/${joinCode}/p/${ids[2]}/full?download=1`);
    expect(full.headers.get("content-disposition")).toMatch(/^attachment; filename="immersia-[^"]+\.jpg"$/);
    expect(new Uint8Array(await full.arrayBuffer())).toEqual(third.file.bytes);
  });

  test("a picture's details give its Guest Name, when it was taken and the Camera, and a way to save it", async () => {
    const { page, joinCode, ids } = await revealedAlbum();
    const response = await page.get(`/j/${joinCode}/v/${ids[0]}`, AGENTS.android);
    const html = await response.clone().text();
    const text = await words(response);
    expect(text).toContain("Picture 1");
    expect(text).toContain("Taken by Sam");
    expect(text).toContain("Taken 20 November 2026 at 20:00 UTC");
    expect(text).toContain("Camera Disposable");
    expect(html).toContain(`href="/j/${joinCode}/p/${ids[0]}/full?download=1" download`);
    expect((await page.get(`/j/${joinCode}/v/${ids[1]}`)).status).toBe(404);
  });

  // The cost this holds is in Evidence/NativeApp/web-picture-page-155.md. Links from before the number stay good.
  test("a picture opened from the album asks for that picture alone, and one with no number, or a wrong one, shows the same page", async () => {
    const { t, joinCode, ids } = await revealedAlbum();
    const answered: number[] = [];
    const counted = async (path: string, init?: RequestInit) => {
      const response = await t.fetch(path, init);
      answered.push((await response.clone().json()).album.length);
      return response;
    };
    const page = joinPageWorker({ ...t, fetch: counted } as Backend);
    const album = await (await page.get(`/j/${joinCode}`)).text();
    const links = [...album.matchAll(/<a href="(\/j\/[^"]+\/v\/[^"]+)">/g)].map((match) => match[1]!);
    expect(links).toHaveLength(2);
    expect(await words(await page.get(links[0]!))).toContain("Picture 1 Ana & Leo Taken by Sam");
    expect(await words(await page.get(links[1]!))).toContain("Picture 3 Ana & Leo Taken by Jo &lt;Jones&gt;");
    expect(answered.splice(0)).toEqual([3, 1, 1]);
    for (const n of ["", "?n=", "?n=x", "?n=0", "?n=-1", "?n=1.5", "?n=1e3", "?n=9999999"]) {
      expect(await words(await page.get(`/j/${joinCode}/v/${ids[2]}${n}`))).toContain("Picture 3 Ana & Leo Taken by Jo &lt;Jones&gt;");
      expect(answered.splice(0)).toEqual([3]);
    }
    expect(await words(await page.get(`/j/${joinCode}/v/${ids[1]}?n=2`))).toContain("This picture is no longer in the album.");
  });

  test("the album downloads as a ZIP of the pictures as uploaded, named by number and carrying no Guest Name", async () => {
    const { page, joinCode, first, third } = await revealedAlbum();
    const html = await (await page.get(`/j/${joinCode}`)).text();
    expect(html).toContain(`href="/j/${joinCode}/album.zip"`);
    const response = await page.get(`/j/${joinCode}/album.zip`);
    expect(response.headers.get("content-type")).toBe("application/zip");
    expect(response.headers.get("content-disposition")).toBe(`attachment; filename="immersia-album.zip"`);
    const bytes = new Uint8Array(await response.arrayBuffer());
    expect(Number(response.headers.get("content-length"))).toBe(bytes.length);
    const entries = unzip(bytes);
    expect(entries.map((entry) => entry.name)).toEqual(["001.jpg", "003.jpg"]);
    expect(entries[0]!.bytes).toEqual(first.file.bytes);
    expect(entries[1]!.bytes).toEqual(third.file.bytes);
    expect(entries.map((entry) => entry.crc32)).toEqual([crc32(first.file.bytes), crc32(third.file.bytes)]);
    expect(new TextDecoder("latin1").decode(bytes)).not.toMatch(/Sam|Jones/);
  });

  // Cloudflare's free plan allows a request 10 ms of processor time, and reading a part of 20 pictures piece by piece in
  // the script takes hundreds (Evidence/NativeApp/web-album-download-146.md).
  test("the script reads none of a picture's bytes on their way into the download", async () => {
    const picture = crypto.getRandomValues(new Uint8Array(64 * 1024));
    const stored = new Blob([picture]).stream();
    const reads = vi.spyOn(stored, "getReader");
    const archive = await new Response(
      zipStream([{ name: "001.jpg", size: picture.length, crc32: crc32(picture), modified: new Date(), body: async () => stored }]),
    ).arrayBuffer();
    expect(unzip(new Uint8Array(archive))[0]!.bytes).toEqual(picture);
    expect(reads).toHaveBeenCalledTimes(0);
  });

  test("a large album downloads in parts, each a whole ZIP", async () => {
    const { t, joinCode, first, third } = await revealedAlbum();
    const page = joinPageWorker(t, { ALBUM_PART_PICTURES: "1" });
    const html = await (await page.get(`/j/${joinCode}`)).text();
    expect(html).toContain(`href="/j/${joinCode}/album.zip?part=1"`);
    expect(html).toContain(`href="/j/${joinCode}/album.zip?part=2"`);
    expect(html).toContain("Pictures 3 to 3");
    const one = unzip(new Uint8Array(await (await page.get(`/j/${joinCode}/album.zip?part=1`)).arrayBuffer()));
    const two = unzip(new Uint8Array(await (await page.get(`/j/${joinCode}/album.zip?part=2`)).arrayBuffer()));
    expect(one.map((entry) => entry.name)).toEqual(["001.jpg"]);
    expect(one[0]!.bytes).toEqual(first.file.bytes);
    expect(two[0]!.bytes).toEqual(third.file.bytes);
    expect((await page.get(`/j/${joinCode}/album.zip?part=3`)).status).toBe(404);
    expect((await page.get(`/j/${joinCode}/album.zip?part=x`)).status).toBe(404);
  });

  test("a picture stored with no checksum is shown but never promised in a download, and none offers no download", async () => {
    const { t, page, joinCode, ids, third } = await revealedAlbum();
    await t.run(async (ctx) => ctx.db.patch(ids[0] as Id<"pictures">, { crc32: undefined }));
    const one = await page.get(`/j/${joinCode}`);
    const html = await one.clone().text();
    expect(await words(one)).toContain("2 pictures, in the order they were taken.");
    expect(html).toContain(`href="/j/${joinCode}/album.zip"`);
    const entries = unzip(new Uint8Array(await (await page.get(`/j/${joinCode}/album.zip`)).arrayBuffer()));
    expect(entries.map((entry) => entry.name)).toEqual(["003.jpg"]);
    expect(entries[0]!.bytes).toEqual(third.file.bytes);

    await t.run(async (ctx) => ctx.db.patch(ids[2] as Id<"pictures">, { crc32: undefined }));
    const none = await page.get(`/j/${joinCode}`);
    const noneHtml = await none.clone().text();
    const text = await words(none);
    expect(text).toContain("2 pictures, in the order they were taken.");
    expect(text).not.toContain("Save them all");
    expect(text).not.toContain("Download the album");
    expect(noneHtml).not.toContain("album.zip");
    expect((await page.get(`/j/${joinCode}/album.zip`)).status).toBe(404);
  });

  // Evidence/NativeApp/web-album-kept-pictures-150.md: a return to the album downloaded every picture again.
  test("a picture the browser kept is not sent again, and is shown again only once the server grants it", async () => {
    const { host, eventId, page, joinCode, ids, first } = await revealedAlbum();
    const view = `/j/${joinCode}/p/${ids[0]}/view`;
    const inPage = (headers: Record<string, string> = {}) => page.get(view, AGENTS.android, { "sec-fetch-dest": "image", ...headers });
    const cost = async (request: () => Promise<Response>) => {
      const before = { ...page.asked };
      const response = await request();
      const bytes = (await response.arrayBuffer()).byteLength;
      return { status: response.status, bytes, convex: page.asked.convex - before.convex, storage: page.asked.storage - before.storage };
    };

    const whole = await inPage();
    expect(new Uint8Array(await whole.arrayBuffer())).toEqual(first.view.bytes);
    const tag = whole.headers.get("etag") ?? "";
    const sentWhole = { status: 200, bytes: first.view.bytes.length, convex: 1, storage: 1 };
    const notSent = { status: 304, bytes: 0, convex: 1, storage: 0 };
    const refused = { status: 404, convex: 1, storage: 0 };
    expect(await cost(() => inPage({ "if-none-match": tag }))).toEqual(notSent);
    expect(whole.headers.get("cache-control")).toBe("private, no-cache");
    // Chrome and Firefox ask only for this on a page reached by going back; WebKit asks anyway, and keeps nothing with it.
    const vary = async (agent: string) => (await page.get(view, agent, { "sec-fetch-dest": "image", "if-none-match": tag })).headers.get("vary");
    const edge = `${AGENTS.mac.replace(/Version.*/, "")}Chrome/142.0.0.0 Safari/537.36 Edg/142.0.0.0`;
    for (const agent of [AGENTS.android, AGENTS.firefox, edge, ""]) expect(await vary(agent), agent).toBe("*");
    for (const agent of [AGENTS.mac, AGENTS.iphone26, AGENTS.iphoneInApp]) expect(await vary(agent), agent).toBe("sec-fetch-dest");
    expect(whole.headers.get("vary")).toBe("*");
    expect(await cost(() => inPage({ "if-none-match": `W/${tag}` }))).toEqual(notSent);
    expect(await cost(() => inPage({ "if-none-match": `"${ids[2]}"` }))).toEqual(sentWhole);

    // Opened by its own address, and as the full file, a picture is never kept: the browser's Back would show it unasked.
    for (const [path, destination] of [[view, "document"], [`/j/${joinCode}/p/${ids[0]}/full`, "image"]] as const) {
      const response = await page.get(path, AGENTS.android, { "sec-fetch-dest": destination, "if-none-match": tag });
      expect(response.status).toBe(200);
      expect(response.headers.get("cache-control")).toBe("private, no-store");
      expect(response.headers.get("etag")).toBeNull();
      expect(response.headers.get("vary")).toBe("sec-fetch-dest");
      await response.arrayBuffer();
    }

    await host.mutation(api.hosting.setWebAlbum, { eventId, on: false });
    expect(await cost(() => inPage({ "if-none-match": tag }))).toMatchObject(refused);
    await host.mutation(api.hosting.setWebAlbum, { eventId, on: true });
    expect(await cost(() => inPage({ "if-none-match": tag }))).toEqual(notSent);
    await host.mutation(api.hosting.removePictureAsHost, { eventId, pictureId: ids[0] as Id<"pictures"> });
    expect(await cost(() => inPage({ "if-none-match": tag }))).toMatchObject(refused);
  });

  test("switched off while someone is viewing, their next picture load fails and the page says the pictures are no longer shared", async () => {
    const { host, eventId, page, joinCode, ids } = await revealedAlbum();
    expect((await page.get(`/j/${joinCode}/p/${ids[0]}/view`)).status).toBe(200);
    await host.mutation(api.hosting.setWebAlbum, { eventId, on: false });
    for (const path of [`/j/${joinCode}/p/${ids[0]}/view`, `/j/${joinCode}/p/${ids[0]}/full`, `/j/${joinCode}/album.zip`, `/j/${joinCode}/v/${ids[0]}`]) {
      expect((await page.get(path)).status).toBe(404);
    }
    const again = await page.get(`/j/${joinCode}`);
    const html = await again.clone().text();
    expect(await words(again)).toContain("This event's pictures are not shared on the web.");
    expect(html).not.toMatch(/<img|\/p\//);
    // And on again shows them again.
    await host.mutation(api.hosting.setWebAlbum, { eventId, on: true });
    expect((await page.get(`/j/${joinCode}/p/${ids[0]}/view`)).status).toBe(200);
  });

  test("a download that is under way stops when the album is switched off, and is never a whole file", async () => {
    const { t, host, eventId, joinCode } = await revealedAlbum();
    const page = joinPageWorker(t);
    const response = await page.get(`/j/${joinCode}/album.zip`);
    const reader = response.body!.getReader();
    await reader.read();
    await host.mutation(api.hosting.setWebAlbum, { eventId, on: false });
    await expect((async () => {
      for (;;) if ((await reader.read()).done) return "whole";
    })()).rejects.toThrow();
  });

  test("the notice before the album ends shows on the web album too (V2-FR-48)", async () => {
    const { t, eventId, page, joinCode } = await revealedAlbum();
    expect(await words(await page.get(`/j/${joinCode}`))).not.toContain("This album ends on");
    const revealsAt = Date.now() - 350 * DAY_MS;
    await t.run((ctx) => ctx.db.patch(eventId, { endsAt: revealsAt, revealsAt, revealedAt: revealsAt }));
    expect(await words(await page.get(`/j/${joinCode}`))).toMatch(/This album ends on \d+ \w+ \d{4}\. Save the pictures you want to keep\./);
  });
});

// The owner asked for the waits hiding in the product to be found and ended. This one: the link opened the album as a
// new page, at its top, and every picture on the screen downloaded again (Evidence/NativeApp/web-album-return-134.md).
describe("going back from a picture to the web album (V2-FR-47)", () => {
  async function visit(browser?: ConstructorParameters<typeof Tab>[1]) {
    const { page, joinCode, ids, ...rest } = await revealedAlbum();
    const album = `/j/${joinCode}`;
    const pictures = [ids[0]!, ids[2]!];
    const everything = [album, ...pictures.map((id) => `${album}/p/${id}/view`)];
    return { ...rest, page, joinCode, album, pictures, everything, tab: new Tab((path) => page.get(path), browser) };
  }

  test("the link goes back to the album the picture was opened from, asking for no page and no picture", async () => {
    const { tab, album, pictures } = await visit();
    await tab.open(album);
    const left = tab.shown;
    const returns = async () => {
      const before = tab.asked.length;
      await tab.tapBack();
      expect(tab.asked.slice(before)).toEqual([]);
      expect(tab.path).toBe(album);
      expect(tab.shown).toBe(left);
      expect(tab.index).toBe(0);
      expect(tab.shownFromMemory.at(-1)).toEqual({ path: album, at: tab.now });
      tab.now += 5_000;
    };
    await tab.tapPicture(pictures[0]!);
    await returns();
    // The browser's Forward to that picture, which it held too.
    await tab.go(1);
    await returns();
    // Another picture after the browser's own Back.
    await tab.tapPicture(pictures[0]!);
    await tab.go(-1);
    tab.now += 5_000;
    await tab.tapPicture(pictures[1]!);
    await returns();
    // The picture loaded again.
    await tab.tapPicture(pictures[1]!);
    await tab.reload();
    await returns();
  });

  test("the link goes back too while the deployment is older than the Worker, and sends the whole album and no version", async () => {
    const { t, album, pictures } = await visit();
    const older = async (path: string, init?: RequestInit) => {
      const { code } = JSON.parse(String(init!.body));
      if (path !== "/web/page") return t.fetch(path, init);
      return Response.json({ ...(await (await t.fetch(path, { ...init, body: JSON.stringify({ code }) })).json()), albumVersion: undefined });
    };
    const page = joinPageWorker({ ...t, fetch: older } as Backend);
    const tab = new Tab((path) => page.get(path));
    await tab.open(album);
    await tab.tapPicture(pictures[1]!);
    await tab.tapBack();
    expect(tab.shownFromMemory).toEqual([{ path: album, at: tab.now }]);
  });

  // Safari asked for the pictures again when it went back, and showed its first full screen later than the link did.
  test("where the browser does not hold the album, the link opens it as before", async () => {
    const { tab, album, pictures, everything } = await visit({ holds: "no page", navigationApi: true });
    await tab.open(album);
    await tab.tapPicture(pictures[0]!);
    const before = tab.asked.length;
    await tab.tapBack();
    expect(tab.asked.slice(before)).toEqual(everything);
    expect(tab.entries.map((entry) => entry.path)).toEqual([album, `${album}/v/${pictures[0]}`, album]);
  });

  test("where the browser held the album and let it go, it loads again in its own place in the history", async () => {
    const { tab, album, pictures, everything } = await visit({ holds: "every page, then lets them go", navigationApi: true });
    await tab.open(album);
    await tab.tapPicture(pictures[0]!);
    const before = tab.asked.length;
    await tab.tapBack();
    expect(tab.asked.slice(before)).toEqual(everything);
    expect(tab.entries.map((entry) => entry.path)).toEqual([album, `${album}/v/${pictures[0]}`]);
    expect(tab.index).toBe(0);
  });

  test("a second tap while the album is on its way neither leaves the album nor stays on the picture", async () => {
    const { tab, album, pictures } = await visit();
    await tab.open("/");
    await tab.open(album);
    await tab.tapPicture(pictures[0]!);
    await tab.tapBack({ times: 2 });
    expect(tab.path).toBe(album);
  });

  // The album is there so soon that the second tap of a double tap on the link lands on it.
  test("the second tap of a double tap on the link does not open the picture that came under it", async () => {
    const { tab, album, pictures } = await visit();
    await tab.open(album);
    await tab.tapPicture(pictures[0]!);
    await tab.tapBack();
    tab.now += 120;
    await tab.tapPicture(pictures[1]!);
    expect(tab.path).toBe(album);
    tab.now += 400;
    await tab.tapPicture(pictures[1]!);
    expect(tab.path).toBe(`${album}/v/${pictures[1]}`);
  });

  test("a picture that was not opened from the page before it follows the link, as does a browser without the Navigation API", async () => {
    const { page, album, pictures, everything } = await visit();
    const picture = `${album}/v/${pictures[0]}`;
    const cases: Array<[string, (tab: Tab) => Promise<void>, ConstructorParameters<typeof Tab>[1]?]> = [
      ["its address opened", async (tab) => tab.open(picture)],
      ["its address opened, the link, and the browser's Back to it", async (tab) => {
        await tab.open(picture);
        await tab.tapBack();
        await tab.go(-1);
      }],
      ["its address opened, the link, the same picture, and the browser's Back twice", async (tab) => {
        await tab.open(picture);
        await tab.tapBack();
        await tab.tapPicture(pictures[0]!);
        await tab.go(-2);
      }],
      ["its address typed over the album", async (tab) => {
        await tab.open(album);
        await tab.open(picture);
      }],
      ["its address typed over another page, after the album", async (tab) => {
        await tab.open(album);
        await tab.tapPicture(pictures[0]!);
        await tab.go(-1);
        await tab.open("/");
        await tab.open(picture);
      }],
      ["another picture's address typed over the album it was opened from", async (tab) => {
        await tab.open(album);
        await tab.tapPicture(pictures[1]!);
        await tab.go(-1);
        await tab.open(picture);
      }],
      ["a browser without the Navigation API", async (tab) => {
        await tab.open(album);
        await tab.tapPicture(pictures[0]!);
      }, { holds: "every page", navigationApi: false }],
    ];
    for (const [name, steps, browser] of cases) {
      const tab = new Tab((path) => page.get(path), browser);
      await steps(tab);
      expect(tab.path, name).toBe(picture);
      const before = tab.asked.length;
      const place = tab.index;
      await tab.tapBack();
      expect(tab.asked.slice(before), name).toEqual(everything);
      expect([tab.path, tab.index], name).toEqual([album, place + 1]);
    }
  });

  test("a tap with a key held is the browser's: the picture stays, and another tab opens the album", async () => {
    const { tab, album, pictures } = await visit();
    await tab.open(album);
    await tab.tapPicture(pictures[0]!);
    for (const key of ["metaKey", "ctrlKey", "shiftKey", "altKey"]) {
      const before = tab.asked.length;
      await tab.tapBack({ [key]: true });
      expect([tab.path, tab.asked.length], key).toEqual([`${album}/v/${pictures[0]}`, before]);
    }
  });

  test("saving the picture saves it and stays on its page", async () => {
    const { tab, album, pictures } = await visit();
    await tab.open(album);
    await tab.tapPicture(pictures[0]!);
    const before = tab.asked.length;
    await tab.tapSave();
    expect(tab.saved).toEqual([`${album}/p/${pictures[0]}/full?download=1`]);
    expect([tab.path, tab.asked.length]).toEqual([`${album}/v/${pictures[0]}`, before]);
  });

  // The link carries the Join Code, so no page repeats it anywhere else (V2-FR-15).
  test("what the pages leave in the tab's history holds no Join Code", async () => {
    const { tab, album, pictures, joinCode } = await visit();
    await tab.open(album);
    await tab.tapPicture(pictures[0]!);
    const states = tab.entries.map((entry) => entry.state);
    expect(states[0]).toContain(pictures[0]);
    expect(JSON.stringify(states)).not.toContain(joinCode);
  });

  // V2-FR-47 gives the switch a minute. A page shown from memory asks the server nothing, so the link goes by what the
  // server said when the picture was opened, and not by when the viewer last came back.
  test("the link shows the album from memory for a minute after the server last shared it, and after that asks", async () => {
    const { tab, album, pictures, host, eventId } = await visit();
    await tab.open(album);
    tab.now += 300_000;
    await tab.tapPicture(pictures[0]!);
    const shared = tab.now;
    await host.mutation(api.hosting.setWebAlbum, { eventId, on: false });
    tab.now += 60_000;
    await tab.tapBack();
    expect(tab.shownFromMemory).toEqual([{ path: album, at: shared + 60_000 }]);
    // The browser's Forward to the picture it held, and the link again.
    await tab.go(1);
    tab.now += 1;
    const before = tab.asked.length;
    await tab.tapBack();
    expect(tab.asked.slice(before)).toEqual([album]);
    expect(tab.all("img")).toEqual([]);
    expect(tab.entries.map((entry) => entry.path)).toEqual([album, `${album}/v/${pictures[0]}`, album]);
  });

  test("after a refused picture the browser's Back asks for the album again, and shows nothing of it until it is there", async () => {
    const { tab, album, pictures, host, eventId } = await visit();
    await tab.open(album);
    await host.mutation(api.hosting.setWebAlbum, { eventId, on: false });
    await tab.tapPicture(pictures[0]!);
    expect(tab.all("a").map((link) => link.pathname)).not.toContain(album);
    const before = tab.asked.length;
    await tab.go(-1);
    expect(tab.shownFromMemory).toEqual([]);
    expect(tab.asked.slice(before)).toEqual([album]);
    expect(tab.all("img")).toEqual([]);
  });

  // Chrome did not hold the page beside which it asked for the icon, so Back asked for that one again, and for no other.
  test("the browser's Back shows the first page Chrome opened from memory for the same minute, and any other as it did", async () => {
    const { page, tab, album, pictures } = await visit();
    await tab.open(album);
    const returnsAfter = async (ms: number, tab: Tab) => {
      tab.now += 1_000;
      await tab.tapPicture(pictures[0]!);
      tab.now += ms;
      const before = tab.asked.length;
      await tab.go(-1);
      return tab.asked.slice(before);
    };
    expect(await returnsAfter(60_000, tab)).toEqual([]);
    expect((await returnsAfter(60_001, tab))[0]).toBe(album);
    // The album loaded again, the album after another page of the tab, and the first page of another tab.
    expect(await returnsAfter(170_000, tab)).toEqual([]);
    await tab.open(album);
    expect(await returnsAfter(170_000, tab)).toEqual([]);
    expect([tab.shownFromMemory.length, tab.path, tab.index]).toEqual([3, album, 1]);
    const another = new Tab((path) => page.get(path));
    another.asksForIcon = false;
    await another.open(album);
    expect(await returnsAfter(170_000, another)).toEqual([]);
    expect(another.shownFromMemory).toHaveLength(1);
  });

  // Chrome held none of these either, and Back asked the server for them again.
  test("the browser's Back to any other first page Chrome opened keeps to the minute since the server answered it", async () => {
    const { page, album, pictures } = await visit();
    const firstPages: Array<[string, (tab: Tab) => Promise<void>]> = [
      [`${album}/v/${pictures[0]}`, (tab) => tab.tapBack()],
      [album, (tab) => tab.open("/")],
    ];
    for (const [first, leave] of firstPages) {
      const tab = new Tab((path) => page.get(path));
      await tab.open(first);
      await leave(tab);
      tab.now += 60_000;
      await tab.go(-1);
      expect(tab.shownFromMemory, first).toEqual([{ path: first, at: tab.now }]);
      await tab.go(1);
      tab.now += 1;
      const before = tab.asked.length;
      await tab.go(-1);
      expect(tab.asked[before], first).toBe(first);
      expect(tab.shownFromMemory.map(({ path }) => path), first).toHaveLength(2);
    }
  });

  // Chrome dropped an album that was still downloading, and Back asked the server for it again.
  test("the browser's Back to an album left before its pictures arrived keeps to the minute too", async () => {
    const { page, album, pictures, everything } = await visit();
    const returnsAfter = async (ms: number) => {
      const tab = new Tab((path) => page.get(path));
      tab.asksForIcon = false;
      tab.stalled = true;
      await tab.open(album);
      await tab.tapPicture(pictures[0]!);
      tab.stalled = false;
      tab.now += ms;
      const before = tab.asked.length;
      await tab.go(-1);
      return { fromMemory: tab.shownFromMemory.length, asked: tab.asked.slice(before) };
    };
    expect(await returnsAfter(60_000)).toEqual({ fromMemory: 1, asked: everything.slice(1) });
    expect(await returnsAfter(60_001)).toEqual({ fromMemory: 0, asked: everything });
  });

  test("a picture's page that failed refused nothing: the browser's Back shows the album it holds", async () => {
    const { page, album, pictures } = await visit();
    for (const status of [429, 503]) {
      const failed = () => new Response(messagePage("Wait a minute.", {}, "nonce"), { status });
      const tab = new Tab(async (path) => (path.includes("/v/") ? failed() : page.get(path)));
      await tab.open(album);
      await tab.tapPicture(pictures[0]!);
      const before = tab.asked.length;
      await tab.go(-1);
      expect(tab.shownFromMemory, `${status}`).toEqual([{ path: album, at: tab.now }]);
      expect(tab.asked.slice(before), `${status}`).toEqual([]);
    }
  });

  // The link opens the album anew, which brings in late pictures (V2-FR-41) and takes out removed ones (V2-FR-51).
  test("an album that has changed by the time the picture opens loads again, by the link and by the browser's Back", async () => {
    type Visit = Awaited<ReturnType<typeof visit>>;
    const remove = ({ t, eventId, jo }: Visit) => t.mutation(api.joining.removeMyPicture, { eventId, guestToken: jo.token, exposureNumber: 2 });
    const arrive = ({ t, eventId, sam }: Visit) => storePicture(t, eventId, 2, { guestToken: sam.token, captureTime: Date.UTC(2026, 10, 20, 21) });
    const changes: Array<[string, Array<(context: Visit) => Promise<unknown>>, number]> = [
      ["a picture removed", [remove], 1],
      ["a picture arrived late", [arrive], 3],
      ["one removed and one arrived", [remove, arrive], 2],
    ];
    for (const [name, steps, pictures] of changes) {
      for (const way of ["link", "Back"]) {
        const context = await visit();
        const { tab, album } = context;
        await tab.open(album);
        for (const step of steps) await step(context);
        await tab.tapPicture(context.pictures[0]!);
        const before = tab.asked.length;
        await (way === "link" ? tab.tapBack() : tab.go(-1));
        expect(tab.shownFromMemory, `${name}, ${way}`).toEqual([]);
        expect(tab.asked[before], `${name}, ${way}`).toBe(album);
        expect(tab.all("img"), `${name}, ${way}`).toHaveLength(pictures);
      }
    }
  });

  // Five pictures, each a screen tall, so that some are too far from the screen to be asked for.
  async function longAlbum() {
    const context = await visit();
    const { t, eventId, sam, album, tab } = context;
    for (const exposure of [2, 3, 4]) {
      await storePicture(t, eventId, exposure, { guestToken: sam.token, captureTime: Date.UTC(2026, 10, 20, 20, exposure + 1) });
    }
    await tab.open(album);
    return { ...context, views: tab.all("img").map((picture) => picture.src) };
  }

  // The link used to load the album anew, which brought back the pictures a dropped connection had cut off.
  test("on the way back the pictures that failed ask again, those on the screen first and those far from it later", async () => {
    const { tab, views } = await longAlbum();
    for (const place of [1, 2, 3, 4]) await tab.scrollTo(place);
    const [far, , near, onScreen] = tab.all("img");
    for (const picture of [far, near, onScreen]) Object.assign(picture!, { complete: true, naturalWidth: 0 });
    await tab.scrollTo(3);
    await tab.tapPicture(views[4]!.split("/")[4]!);
    const before = tab.asked.length;
    await tab.tapBack();
    expect(tab.asked.slice(before)).toEqual([views[2], views[3]]);
    expect(tab.askedFirst).toEqual([views[3]]);
    await tab.scrollTo(0);
    expect(tab.asked.slice(before)).toEqual([views[2], views[3], views[0]]);
    expect(tab.all("img").every((picture) => picture.naturalWidth > 0)).toBe(true);
  });

  // Leaving the album used to end its downloads. Chrome drops a page that is still downloading, and one it holds would
  // take its share of the connection from the picture that was opened.
  test("opening a picture ends the album's own downloads, and they start again on the way back", async () => {
    const { tab, album, pictures, everything } = await visit();
    tab.stalled = true;
    await tab.open(album);
    const left = tab.shown;
    expect(tab.onTheirWay(left)).toEqual(everything.slice(1));
    tab.stalled = false;
    await tab.tapPicture(pictures[0]!);
    expect(tab.onTheirWay(left)).toEqual([]);
    const before = tab.asked.length;
    await tab.tapBack();
    expect(tab.asked.slice(before)).toEqual(everything.slice(1));
  });

  // Chrome asks for an icon beside the first page it opens, and holds no page beside an answer that may not be stored.
  test("the missing icon's answer lets a browser hold the album for going back, and the album itself is still never stored", async () => {
    const { page, album } = await visit();
    const icon = await page.get("/favicon.ico");
    expect(icon.status).toBe(404);
    expect(icon.headers.get("cache-control") ?? "").not.toContain("no-store");
    expect(await icon.text()).toBe("Not found");
    expect((await page.get(album)).headers.get("cache-control")).toBe("no-store");
  });
});
