// One tab of a browser, as far as the join page's own script uses it: its history with each entry's state, the elements
// of its pages as the Worker sent them, what a tap on one of them does, and a clock that moves only when a test moves
// it. Pages, pictures and the icon come from the Worker, and `asked` lists the path of each the tab asked it for. An entry
// of another page tells this one its state but not its address, as Chrome and WebKit answer for pages sent with no
// referrer (Evidence/NativeApp/web-album-return-134.md has the same cases in the real browsers). Each picture of a page
// is one screen tall, and one that loads lazily is asked for once it is on the screen or one screen away from it.
import { runInNewContext } from "node:vm";
import { JOIN_HOST } from "./web";

type Keys = { metaKey?: boolean; ctrlKey?: boolean; shiftKey?: boolean; altKey?: boolean };
type PageEvent = Record<string, unknown>;
type Listeners = Map<string, Array<(event: PageEvent) => void>>;
// `held` once the page was left: whether the browser holds it.
type Shown = { elements: Element[]; window: Listeners; iconAnswer?: Response; held?: boolean };
// `query` is what the address holds after the path, asked for with it.
type Entry = { path: string; query: string; state: unknown; shown: Shown };
type Browser = {
  // Whether the browser holds a page that was left, to show it again as it was: Chrome does, Safari never holds this
  // one, and Chrome may say it does and then let the page go.
  holds: "every page" | "no page" | "every page, then lets them go";
  // False for a browser older than Chrome 102, Safari 26.2 or Firefox 147.
  navigationApi: boolean;
};

const SCREEN = 800;

const addTo = (listeners: Listeners) => (type: string, handle: (event: PageEvent) => void, ...options: unknown[]) => {
  if (options.length > 0) throw new Error("the tab knows no listener options");
  listeners.set(type, [...(listeners.get(type) ?? []), handle]);
};
const send = (listeners: Listeners, type: string, event: PageEvent) => {
  for (const handle of listeners.get(type) ?? []) handle(event);
};

class Element {
  listeners: Listeners = new Map();
  addEventListener = addTo(this.listeners);
  dataset: Record<string, string>;
  style: Record<string, string> = {};
  textContent = "";
  // A picture's own: whether it was asked for, whether that is over, and its width once it is there.
  requested = false;
  complete = false;
  naturalWidth = 0;
  fetchPriority = "auto";
  children: Element[] = [];
  page: { request: (picture: Element) => void; placeOf: (picture: Element) => number; put: (old: Element, element: Element) => void } | null = null;

  constructor(
    readonly tag: string,
    readonly attributes: Map<string, string>,
    public parent: Element | null,
  ) {
    parent?.children.push(this);
    this.dataset = Object.fromEntries([...attributes].flatMap(([name, value]) => (name.startsWith("data-") ? [[name.slice(5), value]] : [])));
  }

  getAttribute(name: string) {
    return this.attributes.get(name) ?? null;
  }
  get pathname() {
    return new URL(this.getAttribute("href")!, JOIN_HOST).pathname;
  }
  get search() {
    return new URL(this.getAttribute("href")!, JOIN_HOST).search;
  }
  get src() {
    return this.getAttribute("src")!;
  }
  set src(path: string) {
    this.attributes.set("src", path);
    this.page!.request(this);
  }
  getBoundingClientRect() {
    const top = this.page!.placeOf(this);
    return { top, bottom: top + SCREEN };
  }
  cloneNode() {
    return new Element(this.tag, new Map(this.attributes), null);
  }
  replaceWith(element: Element) {
    this.page!.put(this, element);
  }
  // `tag`, `tag.class` and `tag[attribute]`, the only selectors the page's script needs.
  matches(selector: string) {
    const [, tag, name, attribute] = /^(\w+)(?:\.([\w-]+)|\[([\w-]+)\])?$/.exec(selector) ?? [];
    if (!tag) throw new Error(`the tab has no answer for ${selector}`);
    if (tag !== this.tag) return false;
    if (name) return (this.getAttribute("class") ?? "").split(" ").includes(name);
    return attribute === undefined || this.attributes.has(attribute);
  }
  closest(selector: string): Element | null {
    return this.matches(selector) ? this : (this.parent?.closest(selector) ?? null);
  }
  querySelectorAll(selector: string): Element[] {
    return this.children.flatMap((child) => [...(child.matches(selector) ? [child] : []), ...child.querySelectorAll(selector)]);
  }
}

function elementsOf(html: string): Element[] {
  const body = html.slice(html.indexOf("<body>"), html.indexOf("<script"));
  const elements: Element[] = [];
  let inside = null as Element | null;
  for (const [, closing, tag, rest] of body.matchAll(/<(\/?)(\w+)((?:"[^"]*"|[^">])*)>/g)) {
    if (closing) {
      inside = inside?.closest(tag!)?.parent ?? null;
      continue;
    }
    const attributes = new Map([...rest!.matchAll(/([\w-]+)(?:="([^"]*)")?/g)].map(([, name, value]) => [name!, value ?? ""]));
    const element: Element = new Element(tag!, attributes, inside);
    elements.push(element);
    if (tag !== "img") inside = element;
  }
  return elements;
}

export class Tab {
  asked: string[] = [];
  // Those of `asked` the page wanted before the others.
  askedFirst: string[] = [];
  // What the viewer saved, and each time a page was shown again as the browser held it, with the time.
  saved: string[] = [];
  shownFromMemory: Array<{ path: string; at: number }> = [];
  entries: Entry[] = [];
  index = -1;
  now = Date.UTC(2026, 11, 1);
  scrollY = 0;
  // While true, no picture arrives.
  stalled = false;
  // Chrome asks for the site's icon beside the first page it opens here, in any of its tabs, and beside no page after it.
  asksForIcon = true;
  // What the page or a tap started and the browser has not finished. Going back twice in a row goes two pages back.
  private underWay: { open: string } | { go: number } | { reload: true } | null = null;
  private coming: Array<Promise<void>> = [];

  constructor(
    private get: (path: string) => Promise<Response>,
    private browser: Browser = { holds: "every page", navigationApi: true },
  ) {}

  get path() {
    return this.entries[this.index]!.path;
  }
  get shown() {
    return this.entries[this.index]!.shown;
  }
  all(selector: string) {
    return this.shown.elements.filter((element) => element.matches(selector));
  }
  onTheirWay({ elements }: Shown) {
    return elements.filter((element) => element.requested && !element.complete).map((picture) => picture.src);
  }

  async scrollTo(place: number) {
    this.scrollY = place * SCREEN;
    this.askForNearPictures(this.shown);
    await this.finish();
  }

  // An address typed, a link followed: a new entry in place of every one after this.
  async open(address: string) {
    this.leavePage();
    const { pathname: path, search: query } = new URL(address, JOIN_HOST);
    const entry: Entry = { path, query, state: undefined, shown: { elements: [], window: new Map() } };
    this.entries = [...this.entries.slice(0, this.index + 1), entry];
    this.index += 1;
    await this.load(entry);
  }

  async go(by: number) {
    const entry = this.entries[this.index + by];
    if (!entry) return;
    this.leavePage();
    this.index += by;
    if (!entry.shown.held || this.browser.holds !== "every page") return this.load(entry);
    send(entry.shown.window, "pageshow", { persisted: true, timeStamp: this.now });
    if (this.all("main").every((main) => main.style.visibility !== "hidden")) this.shownFromMemory.push({ path: entry.path, at: this.now });
    await this.finish();
  }

  async reload() {
    this.leavePage(false);
    await this.load(this.entries[this.index]!);
  }

  tapPicture(id: string, keys: Keys = {}) {
    return this.tap(this.all("img").find((picture) => picture.closest("a")?.pathname.endsWith(`/v/${id}`))!, keys);
  }

  // Taps in quick succession: the page is still there for each, and the last one that starts something wins.
  tapBack({ times = 1, ...keys }: Keys & { times?: number } = {}) {
    return this.tap(this.all("a").find((link) => /^\/j\/[^/]+$/.test(link.pathname))!, keys, times);
  }

  tapSave() {
    return this.tap(this.all("a[download]")[0]!);
  }

  private async tap(target: Element, keys: Keys = {}, times = 1) {
    for (let time = 0; time < times; time += 1) {
      let prevented = false;
      const event = { ...keys, target, timeStamp: this.now, preventDefault: () => (prevented = true) };
      for (let element: Element | null = target; element; element = element.parent) send(element.listeners, "click", event);
      const link = target.closest("a")!;
      // With a key held the browser opens another tab, or saves, and this one stays.
      const elsewhere = keys.metaKey || keys.ctrlKey || keys.shiftKey || keys.altKey;
      if (prevented || elsewhere) continue;
      if (link.matches("a[download]")) this.saved.push(link.getAttribute("href")!);
      else this.underWay = { open: link.pathname + link.search };
    }
    await this.finish();
  }

  private async finish() {
    await Promise.all(this.coming.splice(0));
    const started = this.underWay;
    this.underWay = null;
    if (started === null) return;
    if ("open" in started) await this.open(started.open);
    else if ("go" in started) await this.go(started.go);
    else await this.reload();
  }

  // Chrome holds no page beside an icon whose answer may not be stored, and drops one that goes on downloading.
  private leavePage(wanted = true) {
    if (this.index < 0) return;
    const storable = !/no-store/.test(this.shown.iconAnswer?.headers.get("cache-control") ?? "");
    this.shown.held = wanted && storable && this.browser.holds !== "no page";
    send(this.shown.window, "pagehide", { persisted: this.shown.held });
    if (this.onTheirWay(this.shown).length > 0) this.shown.held = false;
  }

  private async askForPicture(picture: Element) {
    Object.assign(picture, { requested: true, complete: false, naturalWidth: 0 });
    this.asked.push(picture.src);
    if (picture.fetchPriority === "high") this.askedFirst.push(picture.src);
    if (this.stalled) return;
    const answer = await this.get(picture.src);
    const width = answer.ok ? (await answer.arrayBuffer()).byteLength : 0;
    Object.assign(picture, { complete: true, naturalWidth: width });
  }

  private askForNearPictures({ elements }: Shown) {
    for (const picture of elements.filter((element) => element.tag === "img" && !element.requested)) {
      const { top } = picture.getBoundingClientRect();
      if (picture.getAttribute("loading") !== "lazy" || Math.abs(top) <= SCREEN) picture.page!.request(picture);
    }
  }

  private async load(entry: Entry) {
    const askedAt = this.now;
    this.asked.push(entry.path);
    const answer = await this.get(entry.path + entry.query);
    const html = await answer.text();
    const elements = elementsOf(html);
    const pageListeners: Listeners = new Map();
    const shown: Shown = { elements, window: pageListeners };
    entry.shown = shown;
    const page = {
      request: (picture: Element) => this.coming.push(this.askForPicture(picture)),
      placeOf: (picture: Element) => elements.filter((element) => element.tag === "img").indexOf(picture) * SCREEN - this.scrollY,
      put: (old: Element, element: Element) => {
        Object.assign(element, { parent: old.parent, page });
        old.parent!.children.splice(old.parent!.children.indexOf(old), 1, element);
        elements.splice(elements.indexOf(old), 1, element);
        this.askForNearPictures(shown);
      },
    };
    for (const element of elements) element.page = page;
    const now = () => this.now;
    const window: Record<string, unknown> = {
      location: { origin: JOIN_HOST, pathname: entry.path, reload: () => (this.underWay = { reload: true }) },
      document: {
        querySelectorAll: (selector: string) => elements.filter((element) => element.matches(selector)),
        querySelector: (selector: string) => elements.find((element) => element.matches(selector)) ?? null,
      },
      history: { back: () => (this.underWay = { go: (this.underWay && "go" in this.underWay ? this.underWay.go : 0) - 1 }) },
      addEventListener: addTo(pageListeners),
      stop: () => {
        for (const picture of elements.filter((element) => element.requested && !element.complete)) picture.complete = true;
      },
      innerHeight: SCREEN,
      performance: {
        now: () => this.now - askedAt,
        getEntriesByType: () => [{ responseStatus: answer.status }],
        getEntriesByName: (address: string) => (shown.iconAnswer && address === `${JOIN_HOST}/favicon.ico` ? [{}] : []),
      },
      Date: class extends Date {
        static override now = now;
      },
    };
    if (this.browser.navigationApi) {
      window.navigation = {
        currentEntry: { index: this.entries.indexOf(entry) },
        entries: () =>
          this.entries.map((other) => ({ url: other === entry ? `${JOIN_HOST}${other.path}` : null, getState: () => other.state })),
        updateCurrentEntry: ({ state }: { state: unknown }) => (entry.state = structuredClone(state)),
      };
    }
    window.window = window;
    runInNewContext(/<script nonce="[^"]+">([\s\S]*?)<\/script>/.exec(html)![1]!, window);
    this.askForNearPictures(shown);
    if (this.asksForIcon) {
      this.asksForIcon = false;
      this.asked.push("/favicon.ico");
      shown.iconAnswer = await this.get("/favicon.ico");
    }
    send(pageListeners, "pageshow", { persisted: false, timeStamp: this.now });
    await this.finish();
  }
}
