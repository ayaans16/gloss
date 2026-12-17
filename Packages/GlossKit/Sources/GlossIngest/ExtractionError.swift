import Foundation

public enum ExtractionError: LocalizedError, Equatable {
    case unreadable
    case passwordProtected
    case noText

    public var errorDescription: String? {
        switch self {
        case .unreadable: "This file couldn’t be read."
        case .passwordProtected: "This PDF is password protected."
        case .noText: "No text was found in this file."
        }
    }
}
