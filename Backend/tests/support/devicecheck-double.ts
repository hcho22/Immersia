// A stand-in for Apple's DeviceCheck service: it keeps two bits for each iPhone, as Apple does, and knows an iPhone only
// by the one-time tokens that iPhone made (Apple, "Accessing and modifying per-device data").
import { randomBytes } from "node:crypto";
import { createServer, type IncomingMessage } from "node:http";
import { makeAppleKey } from "./apple-key";

type Bits = { bit0: boolean; bit1: boolean };

const KEY_ID = "DEVICE1234";
const TEAM_ID = "TEAM123456";

export async function startDeviceCheckDouble() {
  const key = makeAppleKey();
  const phones = new Map<string, Bits>();
  const madeBy = new Map<string, string>();
  const requests: string[] = [];
  let down = false;
  let updatesFail = false;

  function answer(path: string, authorization: string, body: string): { status: number; text: string } {
    requests.push(path);
    if (down || (updatesFail && path === "/v1/update_two_bits")) return { status: 503, text: "Service Unavailable" };
    const token = key.verifyProviderToken(authorization.replace(/^Bearer /, ""));
    if (!token.valid || token.header.kid !== KEY_ID || token.claims.iss !== TEAM_ID) return { status: 401, text: "Unable to verify authorization token" };
    const payload = JSON.parse(body) as { device_token?: string; transaction_id?: string; timestamp?: number } & Partial<Bits>;
    if (!payload.transaction_id || Math.abs(Date.now() - (payload.timestamp ?? 0)) > 60_000) return { status: 400, text: "Missing or badly formatted timestamp" };
    const phone = madeBy.get(payload.device_token ?? "");
    if (phone === undefined) return { status: 400, text: "Missing or badly formatted device token payload" };
    if (path === "/v1/update_two_bits") {
      phones.set(phone, { bit0: payload.bit0 === true, bit1: payload.bit1 === true });
      return { status: 200, text: "" };
    }
    const bits = phones.get(phone);
    return { status: 200, text: bits === undefined ? "Failed to find bit state" : JSON.stringify({ ...bits, last_update_time: "2026-12" }) };
  }

  const server = createServer((request: IncomingMessage, response) => {
    let body = "";
    request.setEncoding("utf8");
    request.on("data", (chunk: string) => (body += chunk));
    request.on("end", () => {
      const { status, text } = answer(request.url ?? "", request.headers.authorization ?? "", body);
      response.writeHead(status);
      response.end(text);
    });
  });
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  const address = server.address();
  if (address === null || typeof address === "string") throw new Error("no address");
  const config = {
    DEVICECHECK_KEY_ID: KEY_ID,
    DEVICECHECK_TEAM_ID: TEAM_ID,
    DEVICECHECK_PRIVATE_KEY: key.pem,
    DEVICECHECK_ORIGIN: `http://127.0.0.1:${address.port}`,
  };
  return {
    config,
    requests,
    // What an iPhone's `DCDevice.generateToken` gives: another one each time.
    tokenFrom(phone: string): string {
      const token = randomBytes(1_500).toString("base64");
      madeBy.set(token, phone);
      return token;
    },
    bits: (phone: string) => phones.get(phone),
    setBits(phone: string, bits: Bits) {
      phones.set(phone, bits);
    },
    goDown() {
      down = true;
    },
    failUpdates(fail: boolean) {
      updatesFail = fail;
    },
    close: () => new Promise<void>((resolve) => server.close(() => resolve())),
  };
}
