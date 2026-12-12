import CommonCrypto
import CryptoKit
import Foundation
import Security

enum BackupProtectionIssue: Error, Equatable {
    case keyDerivation, randomBytes, unlockFailed
}

struct EncryptedBackup: Codable, Sendable {
    private static let version = 1
    private static let saltSize = 16
    private static let keySize = 32
    private static let rounds: UInt32 = 600_000
    private static let purpose = Data("Nummus encrypted backup v1".utf8)

    let encryptedFormat: Int
    let salt: Data
    let sealed: Data

    private struct Header: Decodable {
        let encryptedFormat: Int
    }

    static func read(from data: Data) throws -> Self? {
        guard data.count <= StoreArchive.maximumFileBytes else { throw ArchiveIssue.tooLarge }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { return nil }
        guard header.encryptedFormat == version else { throw ArchiveIssue.unsupported }
        let backup = try JSONDecoder().decode(Self.self, from: data)
        guard backup.salt.count == saltSize, backup.sealed.count > 28 else {
            throw ArchiveIssue.corrupt
        }
        return backup
    }

    static func protect(_ archive: Data, password: String) throws -> Data {
        var random = [UInt8](repeating: 0, count: saltSize)
        let status = random.withUnsafeMutableBufferPointer {
            guard let bytes = $0.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, $0.count, bytes)
        }
        guard status == errSecSuccess else { throw BackupProtectionIssue.randomBytes }
        let salt = Data(random)
        let key = try deriveKey(password, salt: salt)
        let box = try AES.GCM.seal(archive, using: key, authenticating: purpose)
        guard let sealed = box.combined else { throw ArchiveIssue.corrupt }
        let envelope = try JSONEncoder().encode(
            Self(encryptedFormat: version, salt: salt, sealed: sealed))
        guard envelope.count <= StoreArchive.maximumFileBytes else { throw ArchiveIssue.tooLarge }
        return envelope
    }

    func unlock(password: String) throws -> Data {
        let key = try Self.deriveKey(password, salt: salt)
        do {
            let box = try AES.GCM.SealedBox(combined: sealed)
            return try AES.GCM.open(box, using: key, authenticating: Self.purpose)
        } catch {
            throw BackupProtectionIssue.unlockFailed
        }
    }

    private static func deriveKey(_ password: String, salt: Data) throws -> SymmetricKey {
        let normalized = password.precomposedStringWithCanonicalMapping
        guard !normalized.isEmpty else { throw BackupProtectionIssue.keyDerivation }
        var result = [UInt8](repeating: 0, count: keySize)
        let status = normalized.withCString { passwordBytes in
            salt.withUnsafeBytes { saltBuffer in
                result.withUnsafeMutableBufferPointer { key in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2), passwordBytes, normalized.utf8.count,
                        saltBuffer.bindMemory(to: UInt8.self).baseAddress, saltBuffer.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds,
                        key.baseAddress, key.count)
                }
            }
        }
        guard status == kCCSuccess else { throw BackupProtectionIssue.keyDerivation }
        return SymmetricKey(data: result)
    }
}
