extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    public struct Room: Hashable {
        public var level: Decibel
        public var cutoff: Sample

        @inlinable
        public init(level: Decibel = -58, cutoff: Sample = 500) {
            self.level = level
            self.cutoff = cutoff
        }
    }
}

extension Signal.Room: Sendable where Sample: Sendable {}

extension Signal.Room {
    @inlinable
    public func tone(
        rate: Rate,
        channels: Cardinal,
        count: Cardinal,
        using generator: inout some Swift.RandomNumberGenerator
    ) throws(Signal<Sample>.Error) -> Signal<Sample> {
        let cutoff = self.cutoff
        let shaped = try Signal<Sample>.noise(rate: rate, channels: channels, count: count, using: &generator)
            .filtered(.low, damping: Sample(2).squareRoot(), cutoff: { _ in cutoff })
        let root = shaped.rootMeanSquare
        guard root > 0 else { return shaped }
        return shaped.scaled(by: level.amplitude / root)
    }
}
