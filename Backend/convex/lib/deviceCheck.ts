"use node";
// Apple's DeviceCheck, which keeps two yes-or-no bits for each iPhone and this developer team and never says which
// iPhone it is. Immersia uses the first as the mark of a blocked iPhone (v2 PRD V2-FR-58). The second is left as it is
// found: every app of the team shares the two.
//
// Apple keeps the bits through a reinstall and an erase, so only a request from that iPhone takes the mark off.
//
// Only Node modules are used here, so this file is imported only from Node actions and tests.
import { randomUUID } from "node:crypto";
import { type AppleKey, providerToken } from "./apns";

export type DeviceCheckEnvironment = "development" | "production";

export const DEVICECHECK_ORIGINS: Record<DeviceCheckEnvironment, string> = {
  development: "https://api.development.devicecheck.apple.com",
  production: "https://api.devicecheck.apple.com",
};

// Apple could not be asked, or did not answer: nothing is known of the iPhone's mark.
export class DeviceCheckUnavailable extends Error {}

// A person waits for this beside joining or making an Account.
const TIMEOUT_MS = 5_000;

export type PhoneBits = { bit0: boolean; bit1: boolean };

function deviceCheckKey(): AppleKey {
  const read = (name: string) => {
    const value = process.env[name];
    if (value === undefined || value === "") throw new DeviceCheckUnavailable(`DeviceCheck is not configured: ${name} is not set`);
    return value;
  };
  return {
    keyId: read("DEVICECHECK_KEY_ID"),
    teamId: read("DEVICECHECK_TEAM_ID"),
    privateKey: read("DEVICECHECK_PRIVATE_KEY").replace(/\\n/g, "\n"),
  };
}

async function post(environment: DeviceCheckEnvironment, path: string, deviceToken: string, bits?: PhoneBits): Promise<string> {
  const key = deviceCheckKey();
  // Only the tests set DEVICECHECK_ORIGIN, to a stand-in; a real deployment leaves it unset.
  const origin = process.env.DEVICECHECK_ORIGIN || DEVICECHECK_ORIGINS[environment];
  let response: Response;
  let body: string;
  try {
    response = await fetch(`${origin}${path}`, {
      method: "POST",
      headers: { authorization: `Bearer ${providerToken(key)}`, "content-type": "application/json" },
      body: JSON.stringify({ device_token: deviceToken, transaction_id: randomUUID(), timestamp: Date.now(), ...bits }),
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    body = await response.text();
  } catch (error) {
    throw new DeviceCheckUnavailable(`DeviceCheck could not be reached: ${(error as Error).message}`);
  }
  if (!response.ok) throw new DeviceCheckUnavailable(`DeviceCheck answered HTTP ${response.status}: ${body.slice(0, 200)}`);
  return body;
}

// The iPhone's bits. Apple answers 200 with a sentence in place of JSON for an iPhone whose bits were never set.
export async function phoneBits(environment: DeviceCheckEnvironment, deviceToken: string): Promise<PhoneBits> {
  const body = await post(environment, "/v1/query_two_bits", deviceToken);
  if (/bit state/i.test(body)) return { bit0: false, bit1: false };
  try {
    const { bit0, bit1 } = JSON.parse(body) as Record<string, unknown>;
    if (typeof bit0 !== "boolean" || typeof bit1 !== "boolean") throw new Error("no bits");
    return { bit0, bit1 };
  } catch {
    throw new DeviceCheckUnavailable("DeviceCheck's answer could not be read");
  }
}

export async function setPhoneBits(environment: DeviceCheckEnvironment, deviceToken: string, bits: PhoneBits): Promise<void> {
  await post(environment, "/v1/update_two_bits", deviceToken, bits);
}
