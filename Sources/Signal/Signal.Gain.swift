internal import Numeric

extension Signal where Sample: BinaryFloatingPoint {

    /// A linear gain: the factor every sample is multiplied by. 1 leaves a signal as it is, 0 silences it, and a
    /// negative gain turns it over as well.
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

    /// The gain a level in decibels stands for: 10^(decibel / 20).
    public init(decibel: Signal<Sample>.Decibel) {
        self.init(decibel.amplitude)
    }

    /// The gain in decibels, 20 log₁₀ of its magnitude: minus infinity for a gain of 0.
    public var decibel: Signal<Sample>.Decibel {
        Signal<Sample>.Decibel(Sample(20 * Double.math.log10(Swift.abs(Double(value)))))
    }

    /// The gain that leaves a signal as it is.
    @inlinable
    public static var unity: Self { Self(1) }

    @inlinable
    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.value < rhs.value
    }

    /// One gain after the other.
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
