import GlossCore
import Testing

@testable import GlossRetrieve

@Suite struct RankFusionTests {
    let a = ChunkID(), b = ChunkID(), c = ChunkID(), d = ChunkID()

    @Test func addsOneOverKPlusRankFromEachList() throws {
        let fused = RankFusion.fuse([[a, b], [b, c]], k: 60)
        let scores = Dictionary(uniqueKeysWithValues: fused.map { ($0.chunkID, $0.score) })
        #expect(try #require(scores[a]) == 1.0 / 61)
        #expect(try #require(scores[b]) == 1.0 / 62 + 1.0 / 61)
        #expect(try #require(scores[c]) == 1.0 / 62)
    }

    @Test func chunksInBothListsComeFirst() {
        let fused = RankFusion.fuse([[a, b, c], [d, c]], k: 60)
        #expect(fused.map(\.chunkID) == [c, a, d, b])
    }

    @Test func tiesKeepTheOrderChunksFirstAppeared() {
        #expect(RankFusion.fuse([[a, b], [c, d]], k: 60).map(\.chunkID) == [a, c, b, d])
    }

    @Test func handlesEmptyLists() {
        #expect(RankFusion.fuse([[], []], k: 60).isEmpty)
        #expect(RankFusion.fuse([[a], []], k: 60).map(\.chunkID) == [a])
    }
}
