extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    public struct Mix {
        public var depth: Decibel
        public var full: Sample
        public var attack: Rational
        public var release: Rational
        public var ahead: Rational
        public var hold: Rational
        public var aside: Decibel
        public var room: Room?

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

    @inlinable
    public func ducking(
        _ bed: Signal<Sample>,
        under key: Signal<Sample>
    ) throws(Signal<Sample>.Error) -> (open: Signal<Sample>, ducked: Signal<Sample>) {
        let open = try bed.fitted(to: key.count)
        return (open, try ducked(open, under: key))
    }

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

    @inlinable
    public func roomed(
        _ whole: Signal<Sample>,
        using generator: inout some Swift.RandomNumberGenerator
    ) throws(Signal<Sample>.Error) -> Signal<Sample> {
        guard let room else { return whole }
        return try whole.mixed(with: try room.tone(rate: whole.rate, channels: whole.channels, count: whole.count, using: &generator), at: 0)
    }
}
