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
        Signal.percentile(values(ArraySlice(cents)), 50).map { Sample($0) }
    }

    public var spread: Sample? {
        Signal.spread(values(ArraySlice(cents))).map { Sample($0) }
    }

    public var drift: Sample? {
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
