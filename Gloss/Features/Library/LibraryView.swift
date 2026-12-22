import GlossCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @Bindable var library: LibraryModel

    @State private var isImportingFiles = false
    @State private var isChoosingPhotos = false
    @State private var chosenPhotos: [PhotosPickerItem] = []
    @State private var isNamingCollection = false
    @State private var collectionName = ""
    @State private var isShowingDebug = false

    private static let importableTypes: [UTType] = [
        .pdf, .png, .jpeg, .heic, .plainText, UTType(filenameExtension: "md"),
    ].compactMap(\.self)

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Library")
                .toolbar { toolbar }
        }
        .fileImporter(
            isPresented: $isImportingFiles,
            allowedContentTypes: Self.importableTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls): Task { await library.importFiles(urls) }
            case .failure(let error): library.message = error.localizedDescription
            }
        }
        .photosPicker(
            isPresented: $isChoosingPhotos,
            selection: $chosenPhotos,
            matching: .images,
            preferredItemEncoding: .compatible
        )
        .onChange(of: chosenPhotos) {
            guard !chosenPhotos.isEmpty else { return }
            let photos = chosenPhotos
            chosenPhotos = []
            Task { await library.importPhotos(photos) }
        }
        .alert("New Collection", isPresented: $isNamingCollection) {
            TextField("Name", text: $collectionName)
            Button("Cancel", role: .cancel) {}
            Button("Create") {
                let name = collectionName
                Task { await library.addCollection(named: name) }
            }
        }
        .alert(
            "Library",
            isPresented: Binding(
                get: { library.message != nil },
                set: { if !$0 { library.message = nil } }
            )
        ) {} message: {
            Text(library.message ?? "")
        }
        .sheet(isPresented: $isShowingDebug) {
            DebugView(library: library)
        }
    }

    @ViewBuilder
    private var content: some View {
        if !library.hasLoaded {
            ProgressView()
        } else if library.documents.isEmpty, library.collections.isEmpty {
            ContentUnavailableView {
                Label("No Documents", systemImage: "doc.text")
            } description: {
                Text("Documents you import will appear here.")
            } actions: {
                Button("Import Files") { isImportingFiles = true }
                    .buttonStyle(.borderedProminent)
                Button("Choose Photos") { isChoosingPhotos = true }
            }
        } else {
            documentList
        }
    }

    private var documentList: some View {
        List {
            ForEach(library.collections) { collection in
                let documents = library.documents(in: collection)
                Section {
                    if documents.isEmpty {
                        Text("No documents")
                            .foregroundStyle(.secondary)
                    }
                    rows(for: documents)
                } header: {
                    CollectionHeader(name: collection.name) {
                        Task { await library.delete(collection) }
                    }
                }
            }

            let uncollected = library.documents(in: nil)
            if !uncollected.isEmpty {
                Section(library.collections.isEmpty ? "" : "Not in a Collection") {
                    rows(for: uncollected)
                }
            }
        }
    }

    private func rows(for documents: [Document]) -> some View {
        ForEach(documents) { document in
            DocumentRow(document: document, progress: library.progress) {
                Task { await library.retry(document) }
            }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { await library.delete(document) }
                    }
                }
                .contextMenu { actions(for: document) }
        }
    }

    @ViewBuilder
    private func actions(for document: Document) -> some View {
        if document.status == .failed {
            Button("Try Again", systemImage: "arrow.clockwise") {
                Task { await library.retry(document) }
            }
        }
        if !library.collections.isEmpty {
            Menu("Move to Collection", systemImage: "folder") {
                ForEach(library.collections) { collection in
                    Button(collection.name) {
                        Task { await library.move(document, to: collection) }
                    }
                    .disabled(document.collectionID == collection.id)
                }
                if document.collectionID != nil {
                    Divider()
                    Button("Remove from Collection") {
                        Task { await library.move(document, to: nil) }
                    }
                }
            }
        }
        Button("Delete", systemImage: "trash", role: .destructive) {
            Task { await library.delete(document) }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Debug", systemImage: "gauge") { isShowingDebug = true }
        }
        ToolbarItem(placement: .primaryAction) {
            Menu("Add", systemImage: "plus") {
                Button("Import Files", systemImage: "doc.badge.plus") { isImportingFiles = true }
                Button("Choose Photos", systemImage: "photo.badge.plus") { isChoosingPhotos = true }
                Button("New Collection", systemImage: "folder.badge.plus") {
                    collectionName = ""
                    isNamingCollection = true
                }
            }
        }
    }
}

private struct CollectionHeader: View {
    let name: String
    let delete: () -> Void

    var body: some View {
        HStack {
            Text(name)
            Spacer()
            Menu {
                Button("Delete Collection", systemImage: "trash", role: .destructive, action: delete)
                Text("Its documents stay in your library.")
            } label: {
                Image(systemName: "ellipsis")
                    .frame(minWidth: 44, minHeight: 28)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Options for \(name)")
        }
    }
}
