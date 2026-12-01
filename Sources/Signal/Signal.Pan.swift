extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {

    /// A place between two channels: −1 is all left, 0 the middle, 1 all right. A position outside −1...1 is held
    /// to it.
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

    /// The constant-power pan law: the gains of the left and the right channel, √2 cos((position + 1)π/4) and
    /// √2 sin((position + 1)π/4). In the middle each is 1, all left the right is 0 and all right the left is 0, and
    /// their squares always add up to 2.
    @inlinable
    public var gains: (left: Signal<Sample>.Gain, right: Signal<Sample>.Gain) {
        let turn = (position + 1) * Sample.pi / 4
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
