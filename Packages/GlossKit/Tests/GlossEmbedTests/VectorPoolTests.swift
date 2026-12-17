import Testing

@testable import GlossEmbed

struct VectorPoolTests {
    private func pool(_ vectors: [[Double]]) -> [Float]? {
        var pool = VectorPool(dimension: 2)
        for vector in vectors {
            pool.add(vector)
        }
        return pool.normalizedMean
    }

    @Test func averagesAndNormalizes() {
        #expect(pool([[6, 0], [0, 8]]) == [0.6, 0.8])
    }

    @Test func repeatingAVectorChangesNothing() {
        #expect(pool([[3, 4]]) == pool([[3, 4], [3, 4], [3, 4]]))
    }

    @Test(arguments: [[], [[0, 0]], [[1, -1], [-1, 1]], [[.nan, 1]]] as [[[Double]]])
    func hasNoResultWithoutADirection(vectors: [[Double]]) {
        #expect(pool(vectors) == nil)
    }
}
