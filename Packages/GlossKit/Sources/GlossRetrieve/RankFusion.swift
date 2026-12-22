import GlossCore

/// Reciprocal rank fusion: each list adds 1 / (k + rank) to every chunk in it,
/// counting ranks from 1.
enum RankFusion {
    struct Entry: Hashable {
        let chunkID: ChunkID
        let score: Double
    }

    /// Highest score first. Ties keep the order chunks first appeared in,
    /// reading the lists in turn from the top.
    static func fuse(_ rankings: [[ChunkID]], k: Int) -> [Entry] {
        var scores: [ChunkID: Double] = [:]
        var firstSeen: [ChunkID: Int] = [:]
        let longest = rankings.map(\.count).max() ?? 0
        for position in 0..<longest {
            for ranking in rankings where position < ranking.count {
                let chunkID = ranking[position]
                scores[chunkID, default: 0] += 1 / Double(k + position + 1)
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
