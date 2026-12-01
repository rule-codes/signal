extension Signal.Partial {
    /// A partial's frequency starting at `from` and settling exponentially on the partial's frequency, coming within
    /// 1/e of the way there in `within`.
    public struct Glide: Hashable, Sendable {
        public var from: Double
        public var within: Double

        @inlinable
        public init(from: Double, within: Double) {
            self.from = from
            self.within = within
        }
    }
}
