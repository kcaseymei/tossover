// Sealing a note to the Mac's X25519 public key. The Mac opens it with CryptoKit (phone.swift).
// Format (JSON, base64 fields): { v: 1, epk, nonce, ct } where ct = AES-256-GCM ciphertext + 16-byte tag.
// Key: HKDF-SHA256(X25519(ephemeral, mac), salt = epk || macPub, info = "tossover-phone-v1").

export const INFO = "tossover-phone-v1";
const enc = new TextEncoder();

export function b64(bytes: ArrayBuffer | Uint8Array): string {
  const u = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  let s = "";
  for (const b of u) s += String.fromCharCode(b);
  return btoa(s);
}

export function unb64(s: string): Uint8Array {
  const bin = atob(s);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

export function randomToken(bytes: number): string {
  const u = crypto.getRandomValues(new Uint8Array(bytes));
  return [...u].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export async function sha256(s: string): Promise<string> {
  return b64(await crypto.subtle.digest("SHA-256", enc.encode(s)));
}

/** A valid X25519 public key: 32 bytes, base64. */
export function isPublicKey(s: unknown): s is string {
  if (typeof s !== "string" || s.length > 64) return false;
  try { return unb64(s).length === 32; } catch { return false; }
}

export async function seal(macPublicKey: string, plaintext: string): Promise<string> {
  const macPub = unb64(macPublicKey);
  const eph = (await crypto.subtle.generateKey({ name: "X25519" }, true, ["deriveBits"])) as CryptoKeyPair;
  const macKey = await crypto.subtle.importKey("raw", macPub, { name: "X25519" }, false, []);
  const shared = await crypto.subtle.deriveBits({ name: "X25519", public: macKey } as any, eph.privateKey, 256);
  const epk = new Uint8Array((await crypto.subtle.exportKey("raw", eph.publicKey)) as ArrayBuffer);
  const salt = new Uint8Array(64);
  salt.set(epk, 0); salt.set(macPub, 32);
  const hkdf = await crypto.subtle.importKey("raw", shared, "HKDF", false, ["deriveKey"]);
  const key = await crypto.subtle.deriveKey(
    { name: "HKDF", hash: "SHA-256", salt, info: enc.encode(INFO) },
    hkdf, { name: "AES-GCM", length: 256 }, false, ["encrypt"]);
  const nonce = crypto.getRandomValues(new Uint8Array(12));
  const ct = await crypto.subtle.encrypt({ name: "AES-GCM", iv: nonce }, key, enc.encode(plaintext));
  return JSON.stringify({ v: 1, epk: b64(epk), nonce: b64(nonce), ct: b64(ct) });
}
