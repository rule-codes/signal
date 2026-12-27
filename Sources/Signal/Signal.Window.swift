public import Trigonometry

extension Signal {
    public enum Window: Hashable, Sendable {
        case rectangular
        case hann
        case hamming
        case blackman
    }
}

extension Signal.Window {
    @inlinable
    public func weights<Weight: BinaryFloatingPoint & Trigonometry.Circular>(
        count: Cardinal,
        as type: Weight.Type = Weight.self
    ) -> [Weight] {
        let length = Int(bitPattern: count)
        guard length > 1 else { return [Weight](repeating: 1, count: Swift.max(length, 0)) }
        let (a0, a1, a2): (Weight, Weight, Weight) =
            switch self {
            case .rectangular: (1, 0, 0)
            case .hann: (0.5, 0.5, 0)
            case .hamming: (0.54, 0.46, 0)
            case .blackman: (0.42, 0.5, 0.08)
            }
        let span = Weight(length - 1)
        let half = (0..<length / 2 + length % 2).map { tick in
            let angle = (Weight.pi + Weight.pi) * Weight(tick) / span
            return a0 - a1 * Weight.cos(angle) + a2 * Weight.cos(angle + angle)
        }
        return half + half.prefix(length / 2).reversed()
    }
}
