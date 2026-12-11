extension Signal where Sample: BinaryFloatingPoint {
    public struct Spectrum {
        public let rate: Rate
        public let count: Cardinal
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
    @inlinable
    public func frequency(of bin: Ordinal) -> Sample {
        Sample(Int(bitPattern: bin)) * rate.frequency.approximation(as: Sample.self) / Sample(Int(bitPattern: count))
    }

    @usableFromInline
    internal func bin(from frequency: Sample) -> Int {
        let width = self.frequency(of: 1)
        let position = (frequency / width).rounded(.up)
        guard position > 0 else { return 0 }
        guard position < Sample(levels.count) else { return levels.count }
        return Int(position)
    }
}
