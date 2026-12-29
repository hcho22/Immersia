// The join page's words and markup (v2 PRD V2-FR-15, V2-FR-18, V2-FR-20, V2-FR-47, V2-FR-48).
//
// One page per link, which always says something plain: who can join and how, why this person cannot join here and
// what they can do instead, or the album while the Host shares it on the web. It offers no camera, no upload and no
// file picker (V2-FR-20), loads nothing from another site, and previews in Messages with the event's title only, never
// a picture (V2-FR-15): it carries no preview image of any kind.
import { type Device, isIPhone, MINIMUM_IOS } from "./device";

export type AlbumEntry =
  | { number: number; removed: true }
  | {
      number: number;
      removed: false;
      pictureId: string;
      shooterName: string;
      captureTime: number;
      contentType: string;
      size: number;
      crc32: number | null;
    };

export type EventDescription = {
  title: string;
  hostName: string | null;
  hostLeft: boolean;
  camera: "disposable" | "6x6" | "instant";
  filmStock: "color" | "blackAndWhite" | null;
  exposuresPerRoll: number;
  opensAt: number;
  endsAt: number;
  revealsAt: number;
  albumEndsAt: number;
  albumNotice: "none" | "month" | "week";
};

export type LivePage = {
  status: "scheduled" | "open" | "paused" | "full" | "ended" | "revealed";
  event: EventDescription;
  album: AlbumEntry[] | null;
  albumVersion?: string;
};

export type Page = { status: "unknown" } | { status: "unavailable" } | { status: "replaced" } | LivePage;

// What the page knows of the app: set where the Worker is deployed, never in the repository.
export type AppLinks = {
  // The App Store id of Immersia, once it has one; the App Clip's bundle identifier.
  appStoreId?: string;
  // The public TestFlight link of Immersia's beta (https://testflight.apple.com/join/<code>). Read only while there is
  // no App Store id: an App Clip card appears only for a version released on the App Store, so until then a guest
  // needs the beta.
  testFlightUrl?: string;
  appClipBundleId?: string;
  supportAddress?: string;
};

export function escapeHtml(text: string): string {
  return text.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);
}

const MONTHS = [
  "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
  "December",
];

// A time for a page with scripts off: in UTC, and said so. With scripts on, the page shows it in the reader's own time
// zone (V2-FR-12).
function utcWords(ms: number): string {
  const date = new Date(ms);
  const minutes = String(date.getUTCMinutes()).padStart(2, "0");
  const hours = String(date.getUTCHours()).padStart(2, "0");
  return `${date.getUTCDate()} ${MONTHS[date.getUTCMonth()]} ${date.getUTCFullYear()} at ${hours}:${minutes} UTC`;
}

function time(ms: number, kind: "moment" | "day" = "moment"): string {
  const words = kind === "day" ? utcWords(ms).replace(/ at .*$/, "") : utcWords(ms);
  return `<time datetime="${new Date(ms).toISOString()}" data-local="${kind}">${words}</time>`;
}

const CAMERAS = { disposable: "Disposable", "6x6": "6×6", instant: "Instant" } as const;
const STOCKS = { color: "Color", blackAndWhite: "Black and white" } as const;

const STYLE = `
:root{color-scheme:dark}
*{box-sizing:border-box}
body{margin:0;background:#000;color:#fff;font:17px/1.45 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;-webkit-text-size-adjust:100%}
main{max-width:44rem;margin:0 auto;padding:2.5rem 1.25rem 3rem}
h1{font-size:1.9rem;line-height:1.15;margin:0 0 .4rem;font-weight:700;overflow-wrap:anywhere}
h2{font-size:1.15rem;margin:2rem 0 .6rem;font-weight:650}
p{margin:.5rem 0}
.brand{letter-spacing:.14em;text-transform:uppercase;font-size:.8rem;color:#b8b8b8;margin:0 0 1.6rem}
.quiet{color:#c9c9c9}
.small{font-size:.9rem;color:#b8b8b8}
.note{border:1px solid #4a4a4a;border-radius:1rem;padding:1rem 1.1rem;margin:1.4rem 0;background:#0f0f0f}
.note p:first-child{margin-top:0}.note p:last-child{margin-bottom:0}
.lead{font-size:1.15rem;font-weight:600}
a{color:#fff}
a.action{display:inline-block;background:#f3ead9;color:#000;font-weight:650;text-decoration:none;padding:.85rem 1.4rem;border-radius:999px;margin:.6rem .6rem 0 0;min-height:44px}
a.plain{display:inline-block;border:1px solid #777;color:#fff;font-weight:600;text-decoration:none;padding:.8rem 1.3rem;border-radius:999px;margin:.6rem .6rem 0 0;min-height:44px}
a:focus-visible{outline:3px solid #fff;outline-offset:3px}
ol.album{list-style:none;margin:1rem 0 0;padding:0;display:grid;grid-template-columns:repeat(auto-fill,minmax(7.5rem,1fr));gap:6px}
ol.album li{position:relative;aspect-ratio:1;background:#141414;border-radius:3px;overflow:hidden}
ol.album a{display:block;width:100%;height:100%}
ol.album img{width:100%;height:100%;object-fit:cover;display:block}
ol.album .number{position:absolute;left:.35rem;bottom:.25rem;font-size:.8rem;font-variant-numeric:tabular-nums;text-shadow:0 0 4px #000,0 0 2px #000;pointer-events:none}
ol.album li.gap{background:none;border:1px solid #3d3d3d;display:flex;align-items:center;justify-content:center;color:#b8b8b8;font-size:.9rem}
figure{margin:1.2rem 0}
figure img{max-width:100%;max-height:78vh;display:block;margin:0 auto;border-radius:3px}
dl{margin:1rem 0;display:grid;grid-template-columns:auto 1fr;gap:.25rem 1rem}
dt{color:#b8b8b8}dd{margin:0}
footer{margin-top:3rem;border-top:1px solid #2c2c2c;padding-top:1rem}
`;

// Shows each time in the reader's own time zone, and makes "Back to the album" go back in the browser's history when the
// page before this one in the tab is the album the picture was opened from and the browser holds that page: the album is
// there at once, where it was left, and nothing downloads again. In every other case, and in a browser without the
// Navigation API, the link opens the album. The page reads the same without the script.
//
// A page sent with no referrer is told neither where it was opened from nor the address of the entries beside its own.
// So each page leaves word for the next as the state of its own history entry, which goes with the tab and holds no Join
// Code. The album's word is the picture that was opened and the version of the album it showed. It takes that back where the
// browser says it does not hold the page, as Safari never does: going back there would download the same pictures again.
//
// A page shown from memory asks the server nothing, and a switched-off web album goes off the web, and a removed picture
// out of it, within a minute (V2-FR-47, V2-FR-51). A picture's page is served only while the album is shared, so the
// link goes back for a minute after that, and only to an album with the same pictures. The browser's own Back is held to
// the same on the pages Chrome would not hold but for this script and index.ts: one beside which it asked for the icon,
// and an album left before its pictures had arrived. On every other it is left to the browser. After a refused page the
// one before it loads again. A page that has to is hidden until it has.
//
// Chrome drops a page that is still downloading, or lets it take its share of the connection from the opened picture. So
// the album ends its downloads as it is left, and on the way back asks again for the pictures that did not arrive: those
// on the screen first, the others as the viewer comes near them.
//
// A second tap on the link follows it, since a second step back would leave the album. One that lands on the album, which
// is under the finger at once, opens no picture.
const SCRIPT = `
for (const node of document.querySelectorAll("time[data-local]")) {
  const date = new Date(node.getAttribute("datetime"));
  if (isNaN(date)) continue;
  const day = { weekday: "long", day: "numeric", month: "long", year: "numeric" };
  node.textContent = node.dataset.local === "day"
    ? date.toLocaleDateString(undefined, day)
    : date.toLocaleString(undefined, { ...day, hour: "numeric", minute: "2-digit" });
}
const album = window.navigation && document.querySelector("ol.album");
const back = window.navigation && document.querySelector("a[data-back]");
const asked = Date.now() - performance.now();
const leave = (word) => navigation.updateCurrentEntry({ state: word });
const wordBeside = (steps) => navigation.entries()[navigation.currentEntry.index + steps]?.getState();
const old = (time) => Date.now() - time > 60000;
const missing = () => album ? [...album.querySelectorAll("img")].filter((picture) => picture.complete && picture.naturalWidth === 0) : [];
let onReturn = () => {};
if (window.navigation) addEventListener("pageshow", (event) => {
  if (!event.persisted) return;
  const told = wordBeside(1);
  const changed = told?.album && told.album !== wordBeside(0);
  const iconAsked = performance.getEntriesByName(location.origin + "/favicon.ico").length > 0;
  const heldAnyway = !iconAsked && missing().length === 0;
  if (told === "refused" || (!heldAnyway && (changed || old(told?.asked ?? asked)))) {
    document.querySelector("main").style.visibility = "hidden";
    location.reload();
  } else {
    onReturn(event);
  }
});
if (album) {
  let returned = -Infinity;
  album.addEventListener("click", (event) => {
    const link = event.target.closest("a");
    if (!link) return;
    if (event.timeStamp - returned < 300) event.preventDefault();
    else leave(link.pathname.split("/")[4] + " in " + album.dataset.holds);
  });
  addEventListener("pagehide", (event) => { if (event.persisted) stop(); else leave(null); });
  onReturn = (event) => {
    returned = event.timeStamp;
    for (const picture of missing()) {
      const { top, bottom } = picture.getBoundingClientRect();
      if (bottom > 0 && top < innerHeight) {
        picture.fetchPriority = "high";
        picture.src = picture.src;
      } else {
        picture.replaceWith(picture.cloneNode());
      }
    }
  };
} else if (back) {
  leave({ album: back.dataset.back, asked });
  let going = false;
  onReturn = () => { going = false; };
  back.addEventListener("click", (event) => {
    if (going || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    if (wordBeside(-1) !== back.dataset.back || old(asked)) return;
    event.preventDefault();
    going = true;
    history.back();
  });
} else if (window.navigation && performance.getEntriesByType("navigation")[0].responseStatus === 404) {
  leave("refused");
}
`;

export type Rendered = { html: string; nonce: string };

function document(options: {
  title: string;
  head?: string;
  body: string;
  links: AppLinks;
  nonce: string;
}): string {
  const support = options.links.supportAddress;
  const footer = support
    ? `<footer><p class="small">Immersia's support: <a href="mailto:${escapeHtml(support)}">${escapeHtml(support)}</a></p></footer>`
    : "";
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex, nofollow">
<meta name="referrer" content="no-referrer">
<meta name="color-scheme" content="dark">
<title>${escapeHtml(options.title)}</title>
<meta property="og:title" content="${escapeHtml(options.title)}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Immersia">
${options.head ?? ""}<style nonce="${options.nonce}">${STYLE}</style>
</head>
<body>
<main>
<p class="brand">Immersia</p>
${options.body}
${footer}
</main>
<script nonce="${options.nonce}">${SCRIPT}</script>
</body>
</html>
`;
}

// The Smart App Banner and App Clip card (Apple: "Supporting invocations from your website and the Messages app"),
// on an iPhone and only where the page has something the app could open.
function appBanner(links: AppLinks, device: Device): string {
  if (!isIPhone(device) || !links.appStoreId) return "";
  const clip = links.appClipBundleId ? `, app-clip-bundle-id=${links.appClipBundleId}, app-clip-display=card` : "";
  return `<meta name="apple-itunes-app" content="app-id=${escapeHtml(links.appStoreId)}${escapeHtml(clip)}">\n`;
}

function appStoreLink(links: AppLinks, words: string): string {
  if (!links.appStoreId) return "";
  return `<a class="action" href="https://apps.apple.com/app/id${escapeHtml(links.appStoreId)}">${words}</a>`;
}

function described(event: EventDescription): string {
  const host = event.hostLeft ? "The Host has left Immersia" : `Hosted by ${escapeHtml(event.hostName ?? "the Host")}`;
  const details = [CAMERAS[event.camera], `${event.exposuresPerRoll} exposures a Roll`];
  if (event.filmStock) details.push(STOCKS[event.filmStock]);
  return `<h1>${escapeHtml(event.title)}</h1>
<p class="quiet">${host}</p>
<p class="small">${details.join(" · ")}</p>`;
}

// What someone who cannot shoot here is told (V2-FR-18's first two rows), or nothing for an iPhone that can.
function deviceNote(device: Device, revealed: boolean): string {
  switch (device) {
    case "iphone":
      return "";
    case "iphoneUnknown":
      return `<p class="small">Shooting needs iOS ${MINIMUM_IOS} or later.</p>`;
    case "iphoneTooOld":
      return `<div class="note"><p>Shooting needs iOS ${MINIMUM_IOS} or later. Update this iPhone to join.</p></div>`;
    default:
      return revealed
        ? `<p class="small">Shooting needs an iPhone on iOS ${MINIMUM_IOS}.</p>`
        : `<div class="note"><p>Shooting needs an iPhone on iOS ${MINIMUM_IOS}. The pictures will be on this page after the reveal if the Host shares them.</p></div>`;
  }
}

// How an iPhone joins: the mini-app with nothing to install, or the full app where the mini-app cannot open, such as
// a child's Apple Account or one with Ask to Buy, where Apple does not offer App Clips. While Immersia is only a
// TestFlight beta, Apple shows no App Clip card for a scan or a link, so the page sends the guest to the beta instead.
function joinRoute(links: AppLinks, device: Device): string {
  if (device === "iphoneTooOld" || !isIPhone(device)) return "";
  if (!links.appStoreId && links.testFlightUrl) {
    return `<div class="note">
<p class="lead">Join on this iPhone</p>
<p>Immersia is in beta on TestFlight. Install TestFlight and the Immersia beta, then open this link again to give a name, take a Roll and start shooting.</p>
<a class="action" href="${escapeHtml(links.testFlightUrl)}">Get the Immersia beta</a>
</div>`;
  }
  return `<div class="note">
<p class="lead">Join on this iPhone</p>
<p>Tap <strong>Open</strong> on the Immersia card to join with nothing to install: give a name, take a Roll and start shooting.</p>
<p class="small">No card? It does not show in a private tab, inside another app's browser, or for an Apple Account that cannot use App Clips, such as a child's account or one with Ask to Buy. Install Immersia, then open this link again.</p>
${appStoreLink(links, "Get Immersia")}
</div>`;
}

// For someone who already joined: the same link opens the album in the app or the mini-app (V2-FR-15, V2-FR-71).
function memberRoute(links: AppLinks, device: Device, words: string): string {
  if (device === "iphoneTooOld" || !isIPhone(device)) return "";
  return `<p class="small">${words}</p>${appStoreLink(links, "Get Immersia")}`;
}

function albumNotice(event: EventDescription): string {
  if (event.albumNotice === "none") return "";
  return `<div class="note"><p>This album ends on ${time(event.albumEndsAt, "day")}. Save the pictures you want to keep.</p></div>`;
}

export type AlbumPart = { number: number; from: number; to: number; bytes: number };

function megabytes(bytes: number): string {
  const mb = bytes / 1_000_000;
  return mb >= 10 ? `${Math.round(mb)} MB` : `${Math.max(0.1, Math.round(mb * 10) / 10)} MB`;
}

// Changes with every picture that joins the album or leaves it, so that two pages can tell whether they show the same one.
// A deployment older than this Worker sends no version, and always the whole album, which can then be counted.
function holds({ album, albumVersion }: LivePage): string {
  if (albumVersion !== undefined) return albumVersion;
  const entries = album ?? [];
  return `${entries.filter((entry) => !entry.removed).length} of ${entries.length}`;
}

function album(code: string, entries: AlbumEntry[], parts: AlbumPart[], holding: string): string {
  const stored = entries.filter((entry) => !entry.removed);
  if (stored.length === 0) {
    return `<p class="quiet">The album has no pictures yet. Pictures still on their way appear here when they arrive.</p>`;
  }
  const width = String(entries.length).length < 2 ? 2 : String(entries.length).length;
  const pad = (n: number) => String(n).padStart(width, "0");
  const items = entries
    .map((entry) =>
      entry.removed
        ? `<li class="gap" aria-label="Picture ${entry.number}, removed">${pad(entry.number)}</li>`
        : `<li><a href="/j/${code}/v/${entry.pictureId}?n=${entry.number}"><img src="/j/${code}/p/${entry.pictureId}/view" alt="Picture ${entry.number}" loading="lazy" decoding="async"><span class="number" aria-hidden="true">${pad(entry.number)}</span></a></li>`,
    )
    .join("\n");
  const downloads =
    parts.length === 1
      ? `<a class="plain" href="/j/${code}/album.zip">Download the album (${megabytes(parts[0]!.bytes)})</a>`
      : parts
          .map(
            (part) =>
              `<a class="plain" href="/j/${code}/album.zip?part=${part.number}">Pictures ${part.from} to ${part.to} (${megabytes(part.bytes)})</a>`,
          )
          .join("\n");
  return `<h2>The album</h2>
<p class="small">${stored.length} ${stored.length === 1 ? "picture" : "pictures"}, in the order they were taken. Open one to see who took it and to save it.</p>
<ol class="album" data-holds="${holding}">
${items}
</ol>
${parts.length === 0 ? "" : `<h2>${parts.length === 1 ? "Save them all" : "Save them all, in parts"}</h2>
${downloads}
`}<p class="small">A saved picture is your own copy. Removing it from the album later cannot recall it.</p>`;
}

export function joinPage(options: {
  code: string;
  page: Page;
  device: Device;
  links: AppLinks;
  parts: AlbumPart[];
  nonce: string;
}): { html: string; status: number } {
  const { page, device, links, nonce } = options;
  if (page.status === "unknown" || page.status === "unavailable") {
    return { status: 404, html: messagePage("This event is no longer available.", links, nonce) };
  }
  if (page.status === "replaced") {
    return { status: 410, html: messagePage("This link no longer works. Ask the Host for the new one.", links, nonce) };
  }
  const event = page.event;
  const head = appBanner(links, device);
  const parts: string[] = [described(event)];
  switch (page.status) {
    case "scheduled":
      parts.push(`<div class="note"><p class="lead">This event opens ${time(event.opensAt)}.</p><p>Come back then.</p></div>`);
      parts.push(`<p class="small">Shooting ends ${time(event.endsAt)}. The album reveals ${time(event.revealsAt)}.</p>`);
      parts.push(deviceNote(device, false));
      break;
    case "paused":
      parts.push(`<div class="note"><p class="lead">Joining is paused for now.</p></div>`);
      parts.push(memberRoute(links, device, "Already joined? Open this link in Immersia on your iPhone to keep shooting."));
      parts.push(deviceNote(device, false));
      break;
    case "full":
      parts.push(`<div class="note"><p class="lead">Every Roll has been taken.</p><p>The Host can add more.</p></div>`);
      parts.push(memberRoute(links, device, "Already joined? Open this link in Immersia on your iPhone to keep shooting."));
      parts.push(deviceNote(device, false));
      break;
    case "open":
      parts.push(`<p>Shooting ends ${time(event.endsAt)}. The album reveals ${time(event.revealsAt)}.</p>`);
      parts.push(`<p class="small">Every picture stays sealed until the reveal. After it, everyone who joined sees every picture.</p>`);
      parts.push(joinRoute(links, device));
      parts.push(deviceNote(device, false));
      break;
    case "ended":
      parts.push(`<div class="note"><p class="lead">Shooting has ended.</p><p>The album reveals ${time(event.revealsAt)}.</p></div>`);
      parts.push(memberRoute(links, device, "If you joined, open this link in Immersia on your iPhone after the reveal to see the album."));
      parts.push(deviceNote(device, false));
      break;
    case "revealed":
      if (page.album === null) {
        parts.push(`<div class="note"><p class="lead">This event's pictures are not shared on the web.</p></div>`);
        parts.push(memberRoute(links, device, "If you joined, open this link in Immersia on your iPhone to see the album."));
        parts.push(deviceNote(device, true));
      } else {
        parts.push(albumNotice(event));
        parts.push(album(options.code, page.album, options.parts, holds(page)));
        parts.push(deviceNote(device, true));
        parts.push(`<p class="small">This page is for looking and saving. To report a picture, write to Immersia's support.</p>`);
      }
      break;
  }
  return { status: 200, html: document({ title: event.title, head, body: parts.filter(Boolean).join("\n"), links, nonce }) };
}

// One picture with its details (V2-FR-45, V2-FR-47): the Guest Name, when it was taken and the Camera, and a way to
// save it. The name is here and nowhere else: not on the album's grid, not in the saved file.
export function picturePage(options: {
  code: string;
  page: LivePage;
  entry: Extract<AlbumEntry, { removed: false }>;
  links: AppLinks;
  nonce: string;
}): string {
  const { code, page, entry, links, nonce } = options;
  const { event } = page;
  const body = `<h1>Picture ${entry.number}</h1>
<p class="quiet">${escapeHtml(event.title)}</p>
<figure><img src="/j/${code}/p/${entry.pictureId}/view" alt="Picture ${entry.number}"></figure>
<dl>
<dt>Taken by</dt><dd>${escapeHtml(entry.shooterName)}</dd>
<dt>Taken</dt><dd>${time(entry.captureTime)}</dd>
<dt>Camera</dt><dd>${CAMERAS[event.camera]}</dd>
</dl>
<a class="action" href="/j/${code}/p/${entry.pictureId}/full?download=1" download>Save this picture (${megabytes(entry.size)})</a>
<a class="plain" href="/j/${code}" data-back="${entry.pictureId} in ${holds(page)}">Back to the album</a>
<p class="small">A saved picture is your own copy. Removing it from the album later cannot recall it.</p>`;
  return document({ title: event.title, body, links, nonce });
}

export function messagePage(message: string, links: AppLinks, nonce: string, title = "Immersia"): string {
  return document({ title, body: `<div class="note"><p class="lead">${escapeHtml(message)}</p></div>`, links, nonce });
}
