import Accelerate

/// Averages token vectors into a single vector of length one.
struct VectorPool {
    private var sum: [Double]

    init(dimension: Int) {
        sum = Array(repeating: 0, count: dimension)
    }

    mutating func add(_ vector: [Double]) {
        vDSP.add(sum, vector, result: &sum)
    }

    /// Nil if nothing was added, or if the vectors cancel out.
    var normalizedMean: [Float]? {
        // Scaling to unit length makes dividing by the count unnecessary.
        let length = vDSP.sumOfSquares(sum).squareRoot()
        guard length.isFinite, length > 0 else { return nil }
        return vDSP.doubleToFloat(vDSP.divide(sum, length))
    }
}
