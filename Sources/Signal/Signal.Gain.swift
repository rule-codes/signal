internal import Numeric

extension Signal where Sample: BinaryFloatingPoint {

    public struct Gain: Hashable, Comparable {
        public let value: Sample

        @inlinable
        public init(_ value: Sample) {
            self.value = value
        }
    }
}

extension Signal.Gain: Sendable where Sample: Sendable {}

extension Signal.Gain {

    @inlinable
    public init<Other: BinaryFloatingPoint>(_ other: Signal<Other>.Gain) {
        self.init(Sample(other.value))
    }

    public init(decibel: Signal<Sample>.Decibel) {
        self.init(decibel.amplitude)
    }

    public var decibel: Signal<Sample>.Decibel {
        Signal<Sample>.Decibel(Sample(20 * Double.math.log10(Swift.abs(Double(value)))))
    }

    @inlinable
    public static var unity: Self { Self(1) }

    @inlinable
    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.value < rhs.value
    }

    @inlinable
    public static func * (lhs: Self, rhs: Self) -> Self {
        Self(lhs.value * rhs.value)
    }

    @inlinable
    public static func *= (lhs: inout Self, rhs: Self) {
        lhs = lhs * rhs
    }
}

extension Signal.Gain: ExpressibleByFloatLiteral {

    @inlinable
    public init(floatLiteral value: Double) {
        self.init(Sample(value))
    }
}

extension Signal.Gain: ExpressibleByIntegerLiteral {

    @inlinable
    public init(integerLiteral value: Int) {
        self.init(Sample(value))
    }
}
