import Synchronization

/// Counts committed changes to the searchable content, so caches built from it
/// can tell they're out of date.
final class ChangeCounter: Sendable {
    private let count = Atomic(0)
    private let isCounting = Atomic(true)

    /// Differs from any earlier value if the content may have changed since.
    var value: Int {
        if isCounting.load(ordering: .acquiring) {
            count.load(ordering: .acquiring)
        } else {
            count.wrappingAdd(1, ordering: .acquiringAndReleasing).newValue
        }
    }

    func increment() {
        count.wrappingAdd(1, ordering: .acquiringAndReleasing)
    }

    /// For when changes can no longer be observed. Every read then counts as a
    /// change, so nothing is cached.
    func stopCounting() {
        isCounting.store(false, ordering: .releasing)
    }
}
