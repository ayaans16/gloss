import Foundation
import GlossCore
import GlossIndex
import Observation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// SwiftUI has a `Document` too. Inside the app, the name means this one.
typealias Document = GlossCore.Document

@MainActor
@Observable
final class LibraryModel {
    private(set) var collections: [DocumentCollection] = []
    private(set) var documents: [Document] = []
    private(set) var progress: IndexingProgress?
    private(set) var hasLoaded = false
    /// Shown in an alert, then cleared.
    var message: String?

    private let store: GlossStore
    private let indexer: DocumentIndexer

    init(store: GlossStore, indexer: DocumentIndexer) {
        self.store = store
        self.indexer = indexer
        Task { await followLibrary() }
        Task { await followProgress() }
    }

    func documents(in collection: DocumentCollection?) -> [Document] {
        documents.filter { $0.collectionID == collection?.id }
    }

    /// Documents whose text can't be searched yet.
    var unreadCount: Int {
        documents.count { $0.status == .queued || $0.status == .extracting }
    }

    func stats() async throws -> GlossStore.Stats {
        try await store.stats()
    }

    // MARK: - Indexing

    func indexPendingDocuments() {
        Task(priority: .utility) { [indexer] in
            await indexer.indexPendingDocuments()
        }
    }

    private func followLibrary() async {
        do {
            for try await library in store.libraryUpdates() {
                collections = library.collections
                documents = library.documents
                hasLoaded = true
            }
        } catch {
            message = error.localizedDescription
        }
    }

    private func followProgress() async {
        for await progress in indexer.progress {
            self.progress = progress
        }
    }

    // MARK: - Import

    func importFiles(_ urls: [URL]) async {
        var problems: [String] = []
        for url in urls {
            let isScoped = url.startAccessingSecurityScopedResource()
            if let problem = await importFile(at: url) {
                problems.append(problem)
            }
            if isScoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        finishImport(problems)
    }

    func importPhotos(_ items: [PhotosPickerItem]) async {
        var problems: [String] = []
        let timestamp = Date.now.formatted(.verbatim(
            "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)).\(minute: .twoDigits).\(second: .twoDigits)",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: .current,
            calendar: Calendar(identifier: .gregorian)
        ))

        for (index, item) in items.enumerated() {
            let name = items.count == 1 ? "Photo \(timestamp)" : "Photo \(timestamp) (\(index + 1))"
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw CocoaError(.fileReadUnknown)
                }
                let url = URL.temporaryDirectory
                    .appending(path: name)
                    .appendingPathExtension(item.imageFileExtension)
                try data.write(to: url)
                defer { try? FileManager.default.removeItem(at: url) }
                if let problem = await importFile(at: url) {
                    problems.append(problem)
                }
            } catch {
                problems.append("“\(name)” couldn’t be loaded.")
            }
        }
        finishImport(problems)
    }

    /// Returns what to tell the user if the file wasn't added.
    private func importFile(at url: URL) async -> String? {
        let name = url.lastPathComponent
        do {
            switch try await store.importFile(at: url) {
            case .added:
                return nil
            case .duplicate(let existing):
                return "“\(name)” is already in your library as “\(existing.title)”."
            }
        } catch GlossStore.StoreError.unsupportedFileType {
            return "“\(name)” isn’t a supported file type."
        } catch {
            return "“\(name)” couldn’t be added. \(error.localizedDescription)"
        }
    }

    private func finishImport(_ problems: [String]) {
        if !problems.isEmpty {
            message = problems.joined(separator: "\n")
        }
        indexPendingDocuments()
    }

    // MARK: - Changes

    func addCollection(named name: String) async {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        await perform { _ = try await $0.addCollection(named: name) }
    }

    func delete(_ collection: DocumentCollection) async {
        await perform { try await $0.deleteCollection(collection.id) }
    }

    func delete(_ document: Document) async {
        await perform { try await $0.deleteDocument(document.id) }
    }

    func move(_ document: Document, to collection: DocumentCollection?) async {
        await perform { try await $0.moveDocument(document.id, to: collection?.id) }
    }

    func retry(_ document: Document) async {
        await perform { try await $0.requeueDocument(document.id) }
        indexPendingDocuments()
    }

    private func perform(_ change: (GlossStore) async throws -> Void) async {
        do {
            try await change(store)
        } catch {
            message = error.localizedDescription
        }
    }
}

private extension PhotosPickerItem {
    var imageFileExtension: String {
        let supported: [UTType] = [.heic, .png, .jpeg]
        let type = supported.first { supportedContentTypes.contains($0) } ?? .jpeg
        return type.preferredFilenameExtension ?? "jpeg"
    }
}
