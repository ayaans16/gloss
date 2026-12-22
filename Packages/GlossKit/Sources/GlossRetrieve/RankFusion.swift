import GlossCore

/// Reciprocal rank fusion: each list adds weight / (k + rank) to every
/// chunk in it, counting ranks from 1.
enum RankFusion {
    struct Entry: Hashable {
        let chunkID: ChunkID
        let score: Double
    }

    /// The lists one after the other, each chunk once. The score is 1 / rank.
    static func concatenate(_ rankings: [[ChunkID]]) -> [Entry] {
        var seen: Set<ChunkID> = []
        return rankings.joined()
            .filter { seen.insert($0).inserted }
            .enumerated()
            .map { Entry(chunkID: $1, score: 1 / Double($0 + 1)) }
    }

    /// Weighs every list the same.
    static func fuse(_ rankings: [[ChunkID]], k: Int) -> [Entry] {
        fuse(rankings.map { ($0, 1) }, k: k)
    }

    /// Highest score first. Ties keep the order chunks first appeared in,
    /// reading the lists in turn from the top.
    static func fuse(_ rankings: [(chunkIDs: [ChunkID], weight: Double)], k: Int) -> [Entry] {
        var scores: [ChunkID: Double] = [:]
        var firstSeen: [ChunkID: Int] = [:]
        let longest = rankings.map(\.chunkIDs.count).max() ?? 0
        for position in 0..<longest {
            for (chunkIDs, weight) in rankings where position < chunkIDs.count {
                let chunkID = chunkIDs[position]
                scores[chunkID, default: 0] += weight / Double(k + position + 1)
                if firstSeen[chunkID] == nil {
                    firstSeen[chunkID] = firstSeen.count
                }
            }
        }
        return scores
            .map { Entry(chunkID: $0.key, score: $0.value) }
            .sorted { lhs, rhs in
                lhs.score != rhs.score
                    ? lhs.score > rhs.score
                    : firstSeen[lhs.chunkID, default: 0] < firstSeen[rhs.chunkID, default: 0]
            }
    }
}
