import CryptoKit
import Foundation

enum FileHash {
    private static let bufferSize = 1 << 20

    /// Hashes the file in pieces, so large PDFs aren't loaded whole.
    static func sha256(of url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }

        var hasher = SHA256()
        while try autoreleasepool(invoking: {
            guard let data = try file.read(upToCount: bufferSize), !data.isEmpty else { return false }
            hasher.update(data: data)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
