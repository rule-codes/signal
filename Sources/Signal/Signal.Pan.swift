extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {

    public struct Pan: Hashable {
        public let position: Sample

        @inlinable
        public init(_ position: Sample) {
            self.position = Swift.min(Swift.max(position, -1), 1)
        }
    }
}

extension Signal.Pan: Sendable where Sample: Sendable {}

extension Signal.Pan {

    @inlinable
    public init<Other: BinaryFloatingPoint & Trigonometry.Circular>(_ other: Signal<Other>.Pan) {
        self.init(Sample(other.position))
    }

    @inlinable
    public static var left: Self { Self(-1) }

    @inlinable
    public static var middle: Self { Self(0) }

    @inlinable
    public static var right: Self { Self(1) }

    @inlinable
    public static prefix func - (pan: Self) -> Self {
        Self(-pan.position)
    }

    @inlinable
    public var gains: (left: Signal<Sample>.Gain, right: Signal<Sample>.Gain) {
        let whole: Sample = 1
        let turn = (position + whole) * Sample.pi / 4
        let root: Sample = 2
        return (Signal<Sample>.Gain(root.squareRoot() * Sample.cos(turn)), Signal<Sample>.Gain(root.squareRoot() * Sample.sin(turn)))
    }
}

extension Signal.Pan: ExpressibleByFloatLiteral {

    @inlinable
    public init(floatLiteral value: Double) {
        self.init(Sample(value))
    }
}

extension Signal.Pan: ExpressibleByIntegerLiteral {

    @inlinable
    public init(integerLiteral value: Int) {
        self.init(Sample(value))
    }
}
