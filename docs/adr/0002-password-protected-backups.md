# ADR 0002 — Password-protected backups

Status: Accepted

## Context

SYS-02 requires portable local backups with optional password protection. Nummus already restores versioned SQLite archives and previews migrated data before replacement.

## Decision

Keep the existing archive format for plaintext exports and app-private recovery. For protected exports, wrap the serialized archive in a versioned JSON envelope using AES-256-GCM from CryptoKit. Derive the key using CommonCrypto PBKDF2-HMAC-SHA256 with 600,000 iterations and a fresh 16-byte Security framework salt. CryptoKit provides a fresh default nonce and combines it with the ciphertext and authentication tag. The authenticated context binds the ciphertext to the Nummus encrypted-backup format. Use NFC-normalized UTF-8 for the passphrase.

The version selects the cryptographic parameters with a fixed maximum derivation cost for supported files. Restore authenticates the protected export before entering the existing archive validation and recovery path. Passphrases stay in memory while entered and used. The file size limit applies to both formats. Application-private recovery files continue to use iOS file protection.

## References

- [OWASP Password Storage Cheat Sheet, PBKDF2 settings](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html#pbkdf2)
- [Apple CryptoKit, AES-GCM](https://developer.apple.com/documentation/cryptokit/aes/gcm)
