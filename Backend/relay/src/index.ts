// The support relay (v2 PRD V2-FR-54, OQ-12): takes each report the deployment posts (convex/reports.ts), checks that
// the deployment signed it, and emails it to Immersia's support inbox through Cloudflare's `send_email` binding. The
// deployment tries again until it gets a 2xx, so this answers one only once Cloudflare has taken the email.

type EmailSender = { send(message: { to: string; from: string; subject: string; text: string }): Promise<unknown> };

export type Env = {
  EMAIL: EmailSender;
  // The same value as the deployment's, set with `wrangler secret put`.
  SUPPORT_REPORT_WEBHOOK_SECRET?: string;
  // An address on the operator's own domain.
  REPORT_FROM?: string;
  // The inbox itself, a verified destination address: Cloudflare's free plan sends to no other, not even to a routed
  // address of the same domain.
  REPORT_TO?: string;
};

type Report = {
  type: "picture.reported";
  reportId: string;
  eventId: string;
  eventTitle: string;
  hostLeft: boolean;
  pictureId: string;
  pictureState: string;
  reason: string;
  reportedAt: number;
  reporter: string;
};

const REASONS: Record<string, string> = {
  sexual: "Sexual content",
  violence: "Violence",
  harassment: "Harassment",
  privacy: "Privacy",
  other: "Another reason",
};
const ANSWER_WITHIN_MS = 48 * 60 * 60 * 1000;
const MOST_BODY_BYTES = 16_384;

async function isSigned(secret: string, body: Uint8Array<ArrayBuffer>, header: string | null): Promise<boolean> {
  const hex = header?.match(/^sha256=([0-9a-f]{64})$/)?.[1];
  if (hex === undefined) return false;
  const signature = Uint8Array.from(hex.match(/../g)!, (pair) => parseInt(pair, 16));
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["verify"]);
  return await crypto.subtle.verify("HMAC", key, signature, body);
}

function parse(body: Uint8Array): Report | null {
  try {
    const report = JSON.parse(new TextDecoder().decode(body)) as Partial<Report> | null;
    return report?.type === "picture.reported" && typeof report.reportId === "string" && typeof report.reportedAt === "number"
      ? (report as Report) : null;
  } catch {
    return null;
  }
}

const utc = (at: number) => `${new Date(at).toISOString().slice(0, 16).replace("T", " ")} UTC`;

function emailFor(report: Report) {
  const reason = REASONS[report.reason] ?? report.reason;
  // A Host writes the title, so no line break of theirs may pass for a line of this email or of its headers.
  const title = report.eventTitle.replace(/\s+/g, " ").trim() || "Untitled";
  const id = JSON.stringify({ pictureId: report.pictureId });
  return {
    subject: `Picture reported: ${reason} (${title})`,
    text: [
      `A guest reported a picture in the Group Film "${title}".`,
      "",
      `Reason: ${reason}`,
      `Reported: ${utc(report.reportedAt)}`,
      `Answer by: ${utc(report.reportedAt + ANSWER_WITHIN_MS)}`,
      `Host: ${report.hostLeft ? "deleted their Account, so only support can remove the picture" : "can also remove the picture in the app"}`,
      `Picture's state: ${report.pictureState}`,
      "",
      "From Backend, with this deployment selected (add --prod for the public server), remove the picture for everyone or keep it:",
      `npx convex run support:removePictureForSupport '${id}'`,
      `npx convex run support:keepPicture '${id}'`,
      "",
      `Report ${report.reportId}, event ${report.eventId}, picture ${report.pictureId}, reporter ${report.reporter}`,
    ].join("\n"),
  };
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method !== "POST") return new Response("Not found", { status: 404 });
    if (!env.SUPPORT_REPORT_WEBHOOK_SECRET || !env.REPORT_FROM || !env.REPORT_TO) {
      console.error("The relay has no signing secret, REPORT_FROM or REPORT_TO");
      return new Response("Not configured", { status: 503 });
    }
    const body = new Uint8Array(await request.arrayBuffer());
    if (body.length > MOST_BODY_BYTES) return new Response("Too large", { status: 413 });
    if (!(await isSigned(env.SUPPORT_REPORT_WEBHOOK_SECRET, body, request.headers.get("x-immersia-signature")))) {
      return new Response("Not signed", { status: 401 });
    }
    const report = parse(body);
    if (report === null) return new Response("Not a report", { status: 400 });
    try {
      await env.EMAIL.send({ to: env.REPORT_TO, from: env.REPORT_FROM, ...emailFor(report) });
    } catch (error) {
      console.error(`Report ${report.reportId} was not emailed: ${String((error as { code?: string }).code ?? error)}`);
      return new Response("Not emailed", { status: 502 });
    }
    return new Response("Emailed", { status: 202 });
  },
};
