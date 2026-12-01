extension Signal {
    /// A signal's power per pitch class: for each of the twelve classes, the power at that class's pitch summed
    /// over a range of octaves.
    public struct Chroma {
        public let powers: [Pitch.Class: Sample]

        @inlinable
        public init(powers: [Pitch.Class: Sample]) {
            self.powers = powers
        }
    }
}

extension Signal.Chroma: Equatable where Sample: Equatable {}
extension Signal.Chroma: Sendable where Sample: Sendable {}

extension Signal.Chroma where Sample: Comparable {
    /// The `count` classes of most power, the strongest first; of two with the same power, the lower from C first.
    /// A class with no power given counts as having less than any that has one.
    @inlinable
    public func strongest(_ count: Cardinal) -> [Pitch.Class] {
        let ranked = Pitch.Class.allCases.sorted { first, second in
            switch (powers[first], powers[second]) {
            case (.some(let one), .some(let other)): one != other ? one > other : first < second
            case (.some, .none): true
            case (.none, .some): false
            case (.none, .none): first < second
            }
        }
        return Array(ranked.prefix(Int(bitPattern: count)))
    }
}
