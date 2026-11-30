import crypto from 'node:crypto';

export function sha256Hex(value) {
  return crypto.createHash('sha256').update(String(value)).digest('hex');
}

export function randomToken(prefix = 'nk_tok') {
  return `${prefix}_${crypto.randomBytes(24).toString('hex')}`;
}

export function deriveIdentityId(publicKeySpkiBase64) {
  if (!publicKeySpkiBase64) {
    return 'nk_' + crypto.randomBytes(6).toString('hex');
  }
  return 'nk_' + sha256Hex(publicKeySpkiBase64).slice(0, 12);
}

export function generateInviteCode() {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  let out = '';
  const bytes = crypto.randomBytes(6);
  for (let i = 0; i < 6; i++) {
    out += alphabet[bytes[i] % alphabet.length];
  }
  return out.slice(0, 3) + '-' + out.slice(3);
}

export function commitVoteHash(agreementId, tier, jurorId, verdict, salt) {
  return sha256Hex(`${agreementId}:${tier}:${jurorId}:${verdict}:${salt}`);
}

/**
 * Verifies an ECDSA SHA-256 signature from either Android JCA (ASN.1 DER)
 * or Browser WebCrypto (IEEE P1363 64-byte r||s) given an X.509 SPKI base64 key.
 */
export function verifySpkiSignature(publicKeySpkiBase64, payloadText, signatureBase64) {
  if (!publicKeySpkiBase64 || !payloadText || !signatureBase64) return false;
  try {
    const keyDer = Buffer.from(publicKeySpkiBase64, 'base64');
    const sigBuf = Buffer.from(signatureBase64, 'base64');
    const publicKey = crypto.createPublicKey({
      key: keyDer,
      format: 'der',
      type: 'spki',
    });
    const dsaEncoding = sigBuf.length === 64 ? 'ieee-p1363' : 'der';
    return crypto.verify(
      'sha256',
      Buffer.from(payloadText, 'utf8'),
      { key: publicKey, dsaEncoding },
      sigBuf,
    );
  } catch {
    return false;
  }
}
