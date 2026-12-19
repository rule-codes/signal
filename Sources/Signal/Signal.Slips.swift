extension Signal where Sample: BinaryFloatingPoint {
    public struct Slips {
        public let periods: Int
        public let shares: [Sample]
        public let split: Int

        @inlinable
        public init(periods: Int, shares: [Sample], split: Int) {
            self.periods = periods
            self.shares = shares
            self.split = split
        }
    }
}

extension Signal.Slips: Equatable {}
extension Signal.Slips: Sendable where Sample: Sendable {}
