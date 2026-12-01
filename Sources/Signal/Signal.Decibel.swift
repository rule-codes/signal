internal import Numeric

extension Signal where Sample: BinaryFloatingPoint {

    /// A logarithmic level or gain ratio in decibels.
    public struct Decibel: Hashable, Comparable {
        public let value: Sample

        @inlinable
        public init(_ value: Sample) {
            self.value = value
        }
    }
}

extension Signal.Decibel: Sendable where Sample: Sendable {}

extension Signal.Decibel {

    /// Linear amplitude ratio `10^(value / 20)`.
    public var amplitude: Sample {
        Sample(Double.math.pow(10, Double(value) / 20))
    }

    /// Linear power ratio `10^(value / 10)`.
    public var power: Sample {
        Sample(Double.math.pow(10, Double(value) / 10))
    }

    @inlinable
    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.value < rhs.value
    }

    @inlinable
    public static prefix func - (decibel: Self) -> Self {
        Self(-decibel.value)
    }

    @inlinable
    public static func + (lhs: Self, rhs: Self) -> Self {
        Self(lhs.value + rhs.value)
    }

    @inlinable
    public static func - (lhs: Self, rhs: Self) -> Self {
        Self(lhs.value - rhs.value)
    }
}

extension Signal.Decibel: ExpressibleByFloatLiteral {

    @inlinable
    public init(floatLiteral value: Double) {
        self.init(Sample(value))
    }
}

extension Signal.Decibel: ExpressibleByIntegerLiteral {

    @inlinable
    public init(integerLiteral value: Int) {
        self.init(Sample(value))
    }
}
