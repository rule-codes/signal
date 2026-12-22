extension Signal {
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
    @inlinable
    public func strongest(_ count: Cardinal) -> [Pitch.Class] {
        var ranked = Pitch.Class.allCases.sorted { first, second in
            switch (powers[first], powers[second]) {
            case (.some(let one), .some(let other)): one != other ? one > other : first < second
            case (.some, .none): true
            case (.none, .some): false
            case (.none, .none): first < second
            }
        }
        ranked.removeSubrange(Swift.min(Swift.max(Int(bitPattern: count), 0), ranked.count)...)
        return ranked
    }
}

extension Signal.Chroma: Swift.Hashable where Sample: Swift.Hashable {}
