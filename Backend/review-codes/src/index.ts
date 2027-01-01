// The review code page (SETUP.md, "The sign-in for App Review"). Immersia signs in with emailed codes alone, and App
// Review has no inbox of ours to read, so this Worker takes the mail of the made-up Accounts' addresses and shows the
// newest sign-in code of one at a secret address. It keeps no mail: one code and its time for each address.
import { DurableObject } from "cloudflare:workers";

// Clerk's codes last ten minutes; an older one only misleads.
const CODE_LASTS_MS = 10 * 60_000;
const NEWEST = "newest";

type Code = { code: string; at: number };

export type Env = {
  // One object for each address, rather than KV: a KV read can miss a code for up to a minute after it came.
  CODES: DurableObjectNamespace<LatestCode>;
  // The page's secret address, set with `wrangler secret put`.
  REVIEW_PAGE_SECRET?: string;
  // The domain Clerk sends from, so a stranger's mail cannot put a false code on the page.
  CODE_SENDER_DOMAIN?: string;
};

export class LatestCode extends DurableObject<Env> {
  async keep(code: string): Promise<void> {
    await this.ctx.storage.put<Code>(NEWEST, { code, at: Date.now() });
    await this.ctx.storage.setAlarm(Date.now() + CODE_LASTS_MS);
  }

  async newest(): Promise<Code | null> {
    const kept = await this.ctx.storage.get<Code>(NEWEST);
    return kept !== undefined && Date.now() - kept.at < CODE_LASTS_MS ? kept : null;
  }

  override async alarm(): Promise<void> {
    await this.ctx.storage.deleteAll();
  }
}

// Clerk writes the code in the subject, so the body, which would need MIME decoding, is never read.
const codeIn = (subject: string | null): string | null => subject?.match(/(?<!\d)\d{6}(?!\d)/)?.[0] ?? null;

const isFrom = (sender: string, domain: string) => {
  const host = sender.slice(sender.lastIndexOf("@") + 1).toLowerCase();
  return host === domain || host.endsWith(`.${domain}`);
};

async function isSame(given: string, secret: string): Promise<boolean> {
  const digest = async (text: string) => new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
  const [a, b] = await Promise.all([digest(given), digest(secret)]);
  return a.reduce((difference, byte, index) => difference | (byte ^ b[index]!), 0) === 0;
}

const page = (kept: Code | null) => `<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="refresh" content="5">
<title>Immersia sign-in code</title>
<style>
  :root { color-scheme: light dark; }
  body { font: 17px/1.5 system-ui, sans-serif; margin: 0; min-height: 100vh; display: grid; place-content: center; text-align: center; padding: 24px; }
  strong { display: block; font: 600 56px/1.2 ui-monospace, monospace; letter-spacing: .08em; }
</style>
${kept === null
    ? "<p>No sign-in code yet.</p><p>Ask for one in Immersia. It shows here within a minute.</p>"
    : `<p>The newest sign-in code</p><strong>${kept.code}</strong><p>It came at ${new Date(kept.at).toISOString().slice(11, 19)} UTC and lasts 10 minutes.</p>`}
</html>`;

export default {
  async email(message: ForwardableEmailMessage, env: Env): Promise<void> {
    const code = codeIn(message.headers.get("subject"));
    // Other mail is dropped, never refused: a refusal bounces, and Clerk's mail service sends no more codes to an address
    // that bounced. Clerk also writes to these addresses about each new device.
    if (code === null || !env.CODE_SENDER_DOMAIN || !isFrom(message.from, env.CODE_SENDER_DOMAIN)) return;
    await env.CODES.getByName(message.to.toLowerCase().split("@")[0]!).keep(code);
  },

  async fetch(request: Request, env: Env): Promise<Response> {
    const [secret, name, ...rest] = new URL(request.url).pathname.slice(1).split("/");
    if (request.method !== "GET" || !env.REVIEW_PAGE_SECRET || !secret || !name || rest.length > 0 || !(await isSame(secret, env.REVIEW_PAGE_SECRET))) {
      return new Response("Not found", { status: 404 });
    }
    return new Response(page(await env.CODES.getByName(name.toLowerCase()).newest()), {
      headers: {
        "content-type": "text/html; charset=utf-8",
        "cache-control": "no-store",
        "referrer-policy": "no-referrer",
        "x-robots-tag": "noindex",
        "content-security-policy": "default-src 'none'; style-src 'unsafe-inline'",
      },
    });
  },
};
