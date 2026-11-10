# Cryptography design

> **STATUS: DESIGN — NOT YET IMPLEMENTED.** This document specifies the intended
> secure-channel design for the agent↔collector link. No code in this
> repository implements it yet. It is owned by Member 3 (crypto & testing).

## Goal

Agents (traffic simulators / sensors) must send security events to the Django
collector over a channel that provides **confidentiality**, **integrity**, and
**authenticity**, even if the transport is observed or tampered with. We use
modern authenticated key exchange plus authenticated encryption.

## Primitives

| Purpose | Primitive | Why |
|---------|-----------|-----|
| Ephemeral key agreement | **X25519** (ECDH) | Fast, safe curve; forward secrecy per session |
| Identity / signing | **Ed25519** | Authenticates the ephemeral keys (prevents MITM) |
| Key derivation | **HKDF-SHA256** | Turns the shared secret into keys with context binding |
| Record encryption | **AES-256-GCM** | Authenticated encryption (confidentiality + integrity) |

## Handshake (authenticated ECDH)

Each party holds a long-term **Ed25519** identity keypair (public keys exchanged
out of band / registered during enrollment).

1. Each side generates a fresh **X25519** ephemeral keypair per session.
2. Each side **signs its ephemeral public key with its Ed25519 identity key**.
   The peer verifies the signature before using the key — this is what makes the
   exchange *authenticated* and defeats a man-in-the-middle who swaps keys.
3. Both compute the shared secret `s = X25519(my_ephemeral_priv, peer_ephemeral_pub)`.
4. Derive session keys:
   `key = HKDF-SHA256(secret=s, salt=<session_salt>, info="cloud-idps v1 <agent_id> <session_id>")`.
   The `info` string binds the key to the protocol version and session identity.

Because the ephemeral keys are per session, compromising a long-term key does
**not** retroactively decrypt past sessions (forward secrecy).

## Message envelope

Every encrypted record is wrapped in an authenticated envelope. The header
fields are passed to AES-GCM as **additional authenticated data (AAD)**, so they
are integrity-protected even though they are not encrypted:

```json
{
  "version":    "1",
  "agent_id":   "<registered agent id>",
  "session_id": "<per-handshake id>",
  "seq":        1234,
  "timestamp":  "2026-01-01T00:00:00Z",
  "nonce":      "<96-bit base64, unique per key>",
  "ciphertext": "<AES-256-GCM output incl. tag, base64>"
}
```

- `nonce`: 96-bit, **never reused** under the same key (random or a counter).
- `ciphertext`: AES-256-GCM over the plaintext event, with the header as AAD.

## Anti-replay

- `seq` is a strictly increasing per-session counter.
- The receiver tracks the highest accepted `seq` (plus a small sliding window for
  out-of-order delivery) and **rejects** any `seq` it has already seen.
- `timestamp` bounds freshness: records outside an allowed clock-skew window are
  rejected. Together these stop an attacker from replaying captured records.

## Classroom example (teaching aid only — NOT the production scheme)

To illustrate the Diffie-Hellman idea with small numbers, use the classic finite-
field DH with public parameters `p = 23`, `g = 5`:

- Alice picks secret `a = 6` → sends `A = g^a mod p = 5^6 mod 23 = 8`.
- Bob picks secret `b = 15` → sends `B = g^b mod p = 5^15 mod 23 = 19`.
- Shared secret: Alice computes `B^a mod p = 19^6 mod 23 = 2`;
  Bob computes `A^b mod p = 8^15 mod 23 = 2`. Both get **2**.

These numbers are far too small to be secure; they only show the symmetry.

### ECDH vs. classic DH

Classic DH works in the multiplicative group modulo a large prime and needs
very large keys (≥2048-bit) for security. **ECDH** (here, X25519) works over an
elliptic curve, achieving comparable security with ~256-bit keys — so it is much
faster and uses far less bandwidth, which matters for many small agent messages.
X25519 is also designed to avoid common implementation pitfalls of classic DH.

## Implementation notes (for Member 3)

- Use the `cryptography` library (already pinned): `X25519PrivateKey`,
  `Ed25519PrivateKey`, `HKDF`, and `AESGCM`.
- Keep all key material out of logs, settings, and git. Load identity keys from
  the environment or a secrets store at runtime only.
- Add known-answer / round-trip tests and an explicit replay-rejection test.
