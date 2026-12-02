extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    /// The tone of a quiet room: noise so low it is felt more than heard, laid under a whole mix so that where
    /// nothing sounds it is not dead digital silence. `level` is its root mean square against full scale at 1, and
    /// above `cutoff` cycles a second it falls away by 12 dB an octave, as the hum of a room does.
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
    /// The tone, `count` ticks of `rate` on `channels`: white noise from `generator`, as
    /// `noise(rate:channels:count:using:)` draws it, through `filtered(_:damping:cutoff:)` as a low-pass at `cutoff`
    /// with a damping of √2, which does not ring, and scaled to a root mean square of `level`. A seeded generator
    /// gives the same tone on every platform. Fails with `.channels` for no channels.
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
