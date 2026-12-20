public import Cardinal

extension Signal where Sample: BinaryFloatingPoint {
    public struct Slips {
        public let periods: Cardinal
        public let shares: [Sample]
        public let split: Cardinal

        @inlinable
        public init(periods: Cardinal, shares: [Sample], split: Cardinal) {
            self.periods = periods
            self.shares = shares
            self.split = split
        }
    }
}

extension Signal.Slips: Equatable {}
extension Signal.Slips: Sendable where Sample: Sendable {}
