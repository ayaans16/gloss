import Foundation

/// The commit a report was made from.
enum Git {
    /// The short hash of HEAD, or "unknown" outside a repository.
    static func shortCommit() -> String {
        run(["rev-parse", "--short", "HEAD"])?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "unknown"
    }

    static func hasUncommittedChanges() -> Bool {
        guard let status = run(["status", "--porcelain"]) else { return false }
        return !status.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func run(_ arguments: [String]) -> String? {
        #if os(macOS)
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/git")
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self)
        #else
        // The eval runs on macOS. Other platforms only build it alongside the package.
        return nil
        #endif
    }
}
