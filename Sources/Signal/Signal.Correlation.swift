public import Rational

extension Signal where Sample: BinaryFloatingPoint {
    public struct Correlation {
        public let rate: Rate
        public let lead: Cardinal
        public let values: [Sample]

        @inlinable
        public init(rate: Rate, lead: Cardinal, values: [Sample]) {
            self.rate = rate
            self.lead = lead
            self.values = values
        }
    }
}

extension Signal.Correlation: Equatable {}
extension Signal.Correlation: Sendable where Sample: Sendable {}

extension Signal.Correlation {
    @inlinable
    public func delay(of place: Ordinal) -> Rational {
        rate.start(of: Integer(Int(bitPattern: place)) - Integer(Int(bitPattern: lead)))
    }

    @inlinable
    public var delay: Rational? {
        var most: Sample = 0
        var best: Int?
        for index in values.indices where values[index] > most {
            most = values[index]
            best = index
        }
        return best.map { delay(of: Ordinal(UInt(bitPattern: $0))) }
    }
}
