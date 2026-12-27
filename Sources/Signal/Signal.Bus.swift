extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    public struct Bus {
        public let rate: Rate
        @usableFromInline
        internal var left: [Sample]
        @usableFromInline
        internal var right: [Sample]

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
    @inlinable
    public mutating func lay(_ signal: Signal<Sample>, at instant: Rational, gain: Signal<Sample>.Gain = .unity, pan: Signal<Sample>.Pan = .middle) {
        let samples = signal.column(0)
        let start = Swift.min(Swift.max(rate.nearest(to: instant).clamped(Int.self), -samples.count), left.count)
        let first = Swift.max(0, -start)
        let last = Swift.min(samples.count, left.count - start)
        let toLeft = gain.value * pan.gains.left.value
        let toRight = gain.value * pan.gains.right.value
        for index in first..<last {
            left[start + index] += toLeft * samples[index]
            right[start + index] += toRight * samples[index]
        }
    }

    @inlinable
    public func signal() -> Signal<Sample> {
        var storage: [Sample] = []
        storage.reserveCapacity(left.count * 2)
        for (left, right) in Swift.zip(left, right) {
            storage.append(left)
            storage.append(right)
        }
        return Signal<Sample>(rate: rate, wide: 2, storage: storage)
    }
}
