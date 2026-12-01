extension Signal where Sample: BinaryFloatingPoint {
    /// The levels of one frame's frequencies, from zero up to half the rate.
    ///
    /// Bin k of a frame of n ticks is at k × rate / n cycles per the unit the rate is per. Its level is in decibels
    /// of amplitude: a sine of amplitude A on a bin's frequency reads 20 log₁₀ A there, whatever the window.
    public struct Spectrum {
        public let rate: Rate
        /// The number of ticks in the frame.
        public let count: Cardinal
        /// One level per bin, ⌊count / 2⌋ + 1 of them.
        public let levels: [Decibel]

        @inlinable
        public init(rate: Rate, count: Cardinal, levels: [Decibel]) {
            self.rate = rate
            self.count = count
            self.levels = levels
        }
    }
}

extension Signal.Spectrum: Equatable {}
extension Signal.Spectrum: Sendable where Sample: Sendable {}

extension Signal.Spectrum {
    /// The frequency of a bin, bin × rate / count, in cycles per the unit the rate is per.
    @inlinable
    public func frequency(of bin: Ordinal) -> Sample {
        Sample(Int(bitPattern: bin)) * rate.frequency.approximation(as: Sample.self) / Sample(Int(bitPattern: count))
    }

    /// The first bin at or above a frequency, clamped to the bins there are: the bins from `bin(from: low)` up to
    /// but not at `bin(from: high)` are those from `low` up to but not at `high`.
    @usableFromInline
    internal func bin(from frequency: Sample) -> Int {
        let width = self.frequency(of: 1)
        let position = (frequency / width).rounded(.up)
        guard position > 0 else { return 0 }
        guard position < Sample(levels.count) else { return levels.count }
        return Int(position)
    }
}
