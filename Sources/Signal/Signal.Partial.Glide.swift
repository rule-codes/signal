extension Signal.Partial {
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
