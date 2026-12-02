extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    /// A bed that gives way under a key, a voice over music: how far the bed goes down where the key sounds, and
    /// what is laid beside the two.
    public struct Mix {
        /// How far the bed gives way under the key.
        public var depth: Decibel
        public var full: Sample
        public var attack: Rational
        public var release: Rational
        /// How long before the key sounds the bed starts to give way.
        public var ahead: Rational
        /// How long a pause in the key the bed stays down through.
        public var hold: Rational
        /// How far what is laid beside gives way under the key: less than the bed.
        public var aside: Decibel
        /// The tone of a room laid under a finished mix by `roomed(_:using:)`; none when nil.
        public var room: Room?

        /// A mix whose bed starts to give way a fifth of a second before the key, comes down over a fifth of a
        /// second and back over three fifths, and holds through a pause of two fifths of a second, as a line's words
        /// leave between them. What is beside gives way by half the depth unless `aside` says otherwise.
        @inlinable
        public init(
            depth: Decibel = 9,
            full: Sample = 0.05,
            attack: Rational = 0.2,
            release: Rational = 0.6,
            ahead: Rational = 0.2,
            hold: Rational = 0.4,
            aside: Decibel? = nil,
            room: Room? = nil
        ) {
            self.depth = depth
            self.full = full
            self.attack = attack
            self.release = release
            self.ahead = ahead
            self.hold = hold
            self.aside = aside ?? Decibel(depth.value / 2)
            self.room = room
        }
    }
}

extension Signal.Mix: Sendable where Sample: Sendable {}

extension Signal.Mix {
    @inlinable
    public func ducked(_ bed: Signal<Sample>, under key: Signal<Sample>) throws(Signal<Sample>.Error) -> Signal<Sample> {
        try bed.ducked(under: key, depth: depth, full: full, attack: attack, release: release, ahead: ahead, hold: hold)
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

    /// What lies under `key` in `mixed(_:with:under:)`: `bed` giving way under the key by `depth`, and `beside`
    /// added to it giving way by `aside`, both padded or cut to the key's length.
    @inlinable
    public func under(
        _ bed: Signal<Sample>,
        with beside: Signal<Sample>,
        key: Signal<Sample>
    ) throws(Signal<Sample>.Error) -> Signal<Sample> {
        let count = key.count
        let lesser = try beside.fitted(to: count)
            .ducked(under: key, depth: aside, full: full, attack: attack, release: release, ahead: ahead, hold: hold)
        return try ducking(bed, under: key).ducked
            .mixed(with: lesser, at: 0)
            .cropped(from: 0, count: count)
    }

    /// `bed` giving way under `key`, `beside` added to it giving way less, as `under(_:with:key:)` lays them, and
    /// the key, one channel, set in the middle by `panned(0)`: as long as the key, the bed and what is beside padded
    /// or cut to it. Fails with `.channels` unless the key has one channel and the bed and what is beside two, and
    /// with `.rate` unless all three share a rate.
    @inlinable
    public func mixed(
        _ bed: Signal<Sample>,
        with beside: Signal<Sample>,
        under key: Signal<Sample>
    ) throws(Signal<Sample>.Error) -> Signal<Sample> {
        let count = key.count
        return try under(bed, with: beside, key: key)
            .mixed(with: try key.panned(0), at: 0)
            .cropped(from: 0, count: count)
    }

    /// `whole` with the mix's room tone added under it, on as many channels and as long; as it is where the mix
    /// has no room. The tone's noise is drawn from `generator`.
    @inlinable
    public func roomed(
        _ whole: Signal<Sample>,
        using generator: inout some Swift.RandomNumberGenerator
    ) throws(Signal<Sample>.Error) -> Signal<Sample> {
        guard let room else { return whole }
        return try whole.mixed(with: try room.tone(rate: whole.rate, channels: whole.channels, count: whole.count, using: &generator), at: 0)
    }
}
