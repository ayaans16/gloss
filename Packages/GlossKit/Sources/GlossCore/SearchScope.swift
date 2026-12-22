/// The documents a question is asked about.
public enum SearchScope: Hashable, Sendable {
    case allDocuments
    case collection(CollectionID)
}
