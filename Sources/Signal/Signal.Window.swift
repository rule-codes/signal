public import Trigonometry

extension Signal {
    /// A taper laid over a frame before its spectrum is taken, so that a tone between bins leaks less into the
    /// bins far from it.
    public enum Window: Hashable, Sendable {
        /// Every tick weighs one.
        case rectangular
        /// 0.5 − 0.5 cos(2πi / (n − 1)).
        case hann
        /// 0.54 − 0.46 cos(2πi / (n − 1)).
        case hamming
        /// 0.42 − 0.5 cos(2πi / (n − 1)) + 0.08 cos(4πi / (n − 1)).
        case blackman
    }
}

extension Signal.Window {
    /// The window's weight at each of `count` ticks, symmetric: the first half is computed and the second is its
    /// mirror, so tick i and tick n − 1 − i weigh exactly the same. A window of one tick weighs one.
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
        let half = (0..<(length + 1) / 2).map { tick in
            let angle = 2 * Weight.pi * Weight(tick) / span
            return a0 - a1 * Weight.cos(angle) + a2 * Weight.cos(2 * angle)
        }
        return half + half.prefix(length / 2).reversed()
    }
}
