extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    /// Two channels of a fixed number of ticks, silent until signals are laid on them, each from its instant, at
    /// its gain and placed between the two by its pan. What is laid adds to what is there.
    public struct Bus {
        public let rate: Rate
        @usableFromInline
        internal var left: [Sample]
        @usableFromInline
        internal var right: [Sample]

        /// `count` ticks of silence on two channels.
        @inlinable
        public init(rate: Rate, count: Cardinal) {
            let long = Swift.max(0, Int(bitPattern: count))
            self.rate = rate
            self.left = [Sample](repeating: 0, count: long)
            self.right = [Sample](repeating: 0, count: long)
        }
    }
}

extension Signal.Bus: Sendable where Sample: Sendable {}

extension Signal.Bus {
    /// Adds the first channel of `signal` from the tick nearest `instant` on, an instant in the unit the rate is
    /// per, by `rate.nearest(to:)`, the later of two as near; times `gain`, and placed by the pan law `Pan.gains`.
    /// What falls before the first tick or after the last is left out.
    @inlinable
    public mutating func lay(_ signal: Signal<Sample>, at instant: Rational, gain: Signal<Sample>.Gain = .unity, pan: Signal<Sample>.Pan = .middle) {
        let samples = signal.channel(Ordinal.zero)
        let from = rate.nearest(to: instant)
        guard from < Integer(left.count), from > -Integer(samples.count), let start = from.exactly(Int.self) else { return }
        let first = Swift.max(0, -start)
        let last = Swift.min(samples.count, left.count - start)
        guard first < last else { return }
        let toLeft = gain.value * pan.gains.left.value
        let toRight = gain.value * pan.gains.right.value
        (first..<last).forEach { index in
            left[start + index] += toLeft * samples[index]
            right[start + index] += toRight * samples[index]
        }
    }

    /// The bus as a signal of two channels, left then right.
    @inlinable
    public func signal() -> Signal<Sample> {
        var storage: [Sample] = []
        storage.reserveCapacity(left.count * 2)
        for index in left.indices {
            storage.append(left[index])
            storage.append(right[index])
        }
        return Signal<Sample>(rate: rate, wide: 2, storage: storage)
    }
}
