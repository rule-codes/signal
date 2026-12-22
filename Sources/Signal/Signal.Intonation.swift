public import Rational

extension Signal where Sample: BinaryFloatingPoint {
    public struct Intonation {
        public let instants: [Rational]
        public let cents: [Sample]

        @inlinable
        public init(instants: [Rational], cents: [Sample]) {
            self.instants = instants
            self.cents = cents
        }
    }
}

extension Signal.Intonation: Equatable {}
extension Signal.Intonation: Sendable where Sample: Sendable {}

extension Signal.Intonation {
    public var median: Sample? {
        guard let median = Signal.percentile(values(ArraySlice(cents)), 50) else { return nil }
        return Sample(median)
    }

    public var spread: Sample? {
        let all = values(ArraySlice(cents))
        guard let low = Signal.percentile(all, 5), let high = Signal.percentile(all, 95) else { return nil }
        return Sample(high - low)
    }

    public var drift: Sample? {
        guard cents.count >= 3 else { return nil }
        let third = cents.count / 3
        guard let early = Signal.percentile(values(cents.prefix(third)), 50),
            let late = Signal.percentile(values(cents.suffix(third)), 50)
        else { return nil }
        return Sample(late - early)
    }

    internal func values(_ cents: ArraySlice<Sample>) -> [Double] {
        var values: [Double] = []
        values.reserveCapacity(cents.count)
        for cent in cents { values.append(Double(cent)) }
        return values
    }
}
