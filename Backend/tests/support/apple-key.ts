// A signing key as Apple issues one for its services, made for the run, and the check Apple makes of a request's token:
// an ES256 signature by that key.
import { generateKeyPairSync, verify } from "node:crypto";

export function makeAppleKey() {
  const signing = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
  return {
    pem: signing.privateKey.export({ type: "pkcs8", format: "pem" }).toString(),
    verifyProviderToken(token: string) {
      const [header, claims, signature] = token.split(".");
      const valid = verify(
        "sha256",
        Buffer.from(`${header}.${claims}`),
        { key: signing.publicKey, dsaEncoding: "ieee-p1363" },
        Buffer.from(signature!, "base64url"),
      );
      return {
        valid,
        header: JSON.parse(Buffer.from(header!, "base64url").toString()),
        claims: JSON.parse(Buffer.from(claims!, "base64url").toString()),
      };
    },
  };
}
