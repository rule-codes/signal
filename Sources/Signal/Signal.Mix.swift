extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    /// A bed that gives way under a key, a voice over music: how far the bed goes down where the key sounds, and
    /// what is laid beside the two.
    public struct Mix {
        /// How far the bed gives way under the key.
        public var depth: Decibel
        public var full: Sample
        public var attack: Rational
        public var release: Rational

        @inlinable
        public init(depth: Decibel = 9, full: Sample = 0.05, attack: Rational = Self.twentyFifth, release: Rational = .half) {
            self.depth = depth
            self.full = full
            self.attack = attack
            self.release = release
        }
    }
}

extension Signal.Mix: Sendable where Sample: Sendable {}

extension Signal.Mix {
    @inlinable
    public func ducked(_ bed: Signal<Sample>, under key: Signal<Sample>) throws(Signal<Sample>.Error) -> Signal<Sample> {
        try bed.ducked(under: key, depth: depth, full: full, attack: attack, release: release)
    }

    @inlinable
    public func mixed(_ bed: Signal<Sample>, under key: Signal<Sample>) throws(Signal<Sample>.Error) -> Signal<Sample> {
        try ducked(bed, under: key).mixed(with: key)
    }

    /// `bed` made as long as `key` by `fitted(to:)`, before and after it gives way under the key.
    @inlinable
    public func ducking(
        _ bed: Signal<Sample>,
        under key: Signal<Sample>
    ) throws(Signal<Sample>.Error) -> (open: Signal<Sample>, ducked: Signal<Sample>) {
        let open = try bed.fitted(to: key.count)
        return (open, try ducked(open, under: key))
    }

    /// `bed` giving way under `key`, `beside` added to it, and the key, one channel, set in the middle by
    /// `panned(0)`: as long as the key, the bed and what is beside padded or cut to it. Fails with `.channels` unless
    /// the key has one channel and the bed and what is beside two, and with `.rate` unless all three share a rate.
    @inlinable
    public func mixed(
        _ bed: Signal<Sample>,
        with beside: Signal<Sample>,
        under key: Signal<Sample>
    ) throws(Signal<Sample>.Error) -> Signal<Sample> {
        let count = key.count
        return try ducking(bed, under: key).ducked
            .mixed(with: try beside.fitted(to: count), at: 0)
            .mixed(with: try key.panned(0), at: 0)
            .cropped(from: 0, count: count)
    }

    @usableFromInline
    internal static var twentyFifth: Rational {
        do throws(Rational.Error) {
            return try Rational(numerator: 1, denominator: 25)
        } catch {
            preconditionFailure("one over twenty-five is a fraction")
        }
    }
}
