internal import Numeric
public import Random
public import Rational

extension Signal where Sample: BinaryFloatingPoint {
    /// How far a one-pole smoother moves toward its target in one tick, to come within 1/e of it in `seconds`:
    /// 1 − e^(−1 / (seconds × rate)); a time of zero or less moves all the way.
    public func step(over seconds: Rational) -> Sample {
        let span = seconds.approximation(as: Double.self)
        let rate = self.rate.frequency.approximation(as: Double.self)
        guard span > 0, rate > 0 else { return 1 }
        return Sample(1 - Double.math.exp(-1 / (span * rate)))
    }

    /// The signal's envelope, one channel: at each tick the largest magnitude over the channels, followed from
    /// zero by a smoother that rises toward it within `attack` seconds and falls within `release` seconds.
    @inlinable
    public func followed(attack: Rational, release: Rational) -> Self {
        let rise = step(over: attack)
        let fall = step(over: release)
        var level: Sample = 0
        let result = stride(from: 0, to: storage.count, by: wide).map { start in
            let highest = storage[start..<start + wide].reduce(0) { Swift.max($0, Swift.abs($1)) }
            level += (highest - level) * (highest > level ? rise : fall)
            return level
        }
        return Self(rate: rate, wide: 1, storage: result)
    }

    /// The signal brought under `ceiling` wherever `peaks`, one level per tick, would pass it, by a gain that looks
    /// `ahead` ticks forward: each tick needs ceiling ÷ peak, at most 1; the least need over the tick and the
    /// `ahead` after it is averaged over the last `ahead` + 1 ticks, so the gain is down before the peak arrives;
    /// and the gain follows that at once going down and recovers toward 1 within `release` seconds. Every channel
    /// takes the same gain. Fails with `.count` unless there is one peak per tick.
    @inlinable
    public func limited(below ceiling: Sample, peaks: [Sample], ahead: Cardinal, release: Rational) throws(Error) -> Self {
        guard peaks.count == long else { throw .count }
        let span = Int(bitPattern: ahead)
        let back = step(over: release)
        let need = peaks.map { Swift.min(1, ceiling / Swift.max($0, Sample.leastNormalMagnitude)) }
        let least = need.indices.map { tick in
            need[tick..<Swift.min(long, tick + span + 1)].reduce(1) { Swift.min($0, $1) }
        }
        var gain: Sample = 1
        var sum: Sample = 0
        let gains = least.indices.map { tick in
            sum += least[tick]
            if tick > span { sum -= least[tick - span - 1] }
            let target = sum / Sample(Swift.min(tick + 1, span + 1))
            gain = Swift.min(target, gain + (1 - gain) * back)
            return gain
        }
        return Self(rate: rate, wide: wide, storage: storage.indices.map { storage[$0] * gains[$0 / wide] })
    }
}

extension Signal where Sample: BinaryFloatingPoint {
    /// White noise: `count` ticks on every channel, each sample 2u − 1 of the next draw u from [0, 1) of
    /// `generator` (`unit(as:)`), so from −1 up to but not at 1, drawn tick by tick, each tick's channels in order.
    /// A seeded generator gives the same noise on every platform. Fails with `.channels` for no channels.
    @inlinable
    public static func noise(
        rate: Rate,
        channels: Cardinal,
        count: Cardinal,
        using generator: inout some Swift.RandomNumberGenerator
    ) throws(Error) -> Self {
        let wide = Int(bitPattern: channels)
        let long = Int(bitPattern: count)
        guard wide > 0 else { throw .channels }
        guard long >= 0, !wide.multipliedReportingOverflow(by: long).overflow else { throw .count }
        var storage: [Sample] = []
        storage.reserveCapacity(wide * long)
        while storage.count < wide * long {
            storage.append(2 * generator.unit(as: Sample.self) - 1)
        }
        return Self(rate: rate, wide: wide, storage: storage)
    }

    /// The time of a tick from the start, in the unit the rate is per.
    @usableFromInline
    internal func time(of tick: Int) -> Double {
        Double(tick) / rate.frequency.approximation(as: Double.self)
    }

    /// The signal shaped by an envelope from its start: at time t every sample is multiplied by min(1, t / attack),
    /// a straight rise over the attack, times e^(−t / decay). An attack of zero or less starts whole; a `nil` decay
    /// keeps it so, and a decay of zero or less is silence.
    @inlinable
    public func enveloped(attack: Rational, decay: Rational? = nil) -> Self {
        let attackSeconds = attack.approximation(as: Double.self)
        let decaySeconds = decay?.approximation(as: Double.self) ?? .infinity
        let gains = (0..<long).map { tick in Sample(Self.envelope(time(of: tick), attack: attackSeconds, decay: decaySeconds)) }
        return Self(rate: rate, wide: wide, storage: storage.indices.map { storage[$0] * gains[$0 / wide] })
    }

    @usableFromInline
    internal static func exponential(_ x: Double) -> Double { Double.math.exp(x) }

    @usableFromInline
    internal static func power(_ base: Double, _ exponent: Double) -> Double { Double.math.pow(base, exponent) }

    @usableFromInline
    internal static func envelope(_ time: Double, attack: Double, decay: Double) -> Double {
        guard decay > 0 else { return 0 }
        let rise = attack > 0 ? Swift.min(1, time / attack) : 1
        return rise * exponential(-time / decay)
    }

    /// Each channel's first difference from rest: every sample less the one before it on its channel, the first
    /// less zero. It keeps the highest frequencies and takes away the lowest.
    @inlinable
    public func differenced() -> Self {
        Self(rate: rate, wide: wide, storage: storage.indices.map { storage[$0] - ($0 >= wide ? storage[$0 - wide] : 0) })
    }

    /// The signal faded in over its first `in` ticks and out over its last `out` ticks, by straight ramps: tick i of
    /// n is multiplied by min(1, i / in) × min(1, (n − i) / out), so the first tick of a fade-in is silent and the
    /// last tick of a fade-out is 1 / out of its sample. A fade of no ticks changes nothing.
    @inlinable
    public func faded(in rise: Cardinal, out fall: Cardinal) -> Self {
        let up = Int(bitPattern: rise)
        let down = Int(bitPattern: fall)
        let gains = (0..<long).map { tick -> Sample in
            let fadeIn: Sample = up > 0 ? Swift.min(1, Sample(tick) / Sample(up)) : 1
            let fadeOut: Sample = down > 0 ? Swift.min(1, Sample(long - tick) / Sample(down)) : 1
            return fadeIn * fadeOut
        }
        return Self(rate: rate, wide: wide, storage: storage.indices.map { storage[$0] * gains[$0 / wide] })
    }

    /// The square root of the mean of the squares of all samples, every channel's, each square taken in the sample
    /// type and summed in `Double`; zero for a signal of no ticks.
    @inlinable
    public var rootMeanSquare: Sample {
        guard !storage.isEmpty else { return 0 }
        let sum = storage.reduce(0.0) { $0 + Double($1 * $1) }
        return Sample((sum / Double(storage.count)).squareRoot())
    }

    /// The signal giving way under `key`: at each tick the share of `full` the key's level reaches, at most all of
    /// it, min(1, level / full), followed from none by a smoother that rises toward it within `attack` seconds and
    /// falls within `release` seconds, and every channel turned down by `depth` decibels times that share: gain
    /// 10^(−depth × share / 20). Where the key is silent nothing changes; where it stays at `full` or over, the
    /// signal comes to `depth` dB down over the attack. A `full` of zero or less ducks by the whole depth
    /// throughout. Fails with `.rate` or `.count` unless the key has the signal's rate and length; its channels may
    /// differ.
    ///
    /// The key's level at a tick is the loudest it is, over its channels, from `hold` seconds before the tick to
    /// `ahead` seconds after it: with `ahead` the signal starts to give way before the key sounds, and with `hold`
    /// it stays down through a pause in the key shorter than that. With neither it is the key's own at the tick.
    @inlinable
    public func ducked(
        under key: Self,
        depth: Decibel,
        full: Sample,
        attack: Rational,
        release: Rational,
        ahead: Rational = .zero,
        hold: Rational = .zero
    ) throws(Error) -> Self {
        guard key.rate == rate else { throw .rate }
        guard key.long == long else { throw .count }
        let rise = step(over: attack)
        let fall = step(over: release)
        var share: Sample = 0
        let gains = key.loudest(back: ticks(in: hold), ahead: ticks(in: ahead)).map { highest -> Sample in
            guard full > 0 else { return Sample(Self.power(10, -Double(depth.value) / 20)) }
            let target = Swift.min(1, highest / full)
            share += (target - share) * (target > share ? rise : fall)
            return Sample(Self.power(10, -Double(depth.value) * Double(share) / 20))
        }
        return Self(rate: rate, wide: wide, storage: storage.indices.map { storage[$0] * gains[$0 / wide] })
    }

    /// The ticks of the signal's rate in `seconds`, the nearest whole number; none for no time or less.
    @inlinable
    internal func ticks(in seconds: Rational) -> Int {
        let ticks = seconds.approximation(as: Double.self) * rate.frequency.approximation(as: Double.self)
        return ticks > 0 ? Int(ticks.rounded()) : 0
    }

    /// At each tick the largest magnitude over the channels and over the ticks from `back` before it to `ahead`
    /// after it, those inside the signal: one pass, each tick taken in and let go once. The window holds the
    /// ticks that may yet be the loudest, their magnitudes falling from `first` on.
    @inlinable
    internal func loudest(back: Int, ahead: Int) -> [Sample] {
        let magnitudes = stride(from: 0, to: storage.count, by: wide).map { start -> Sample in
            storage[start..<start + wide].reduce(0) { Swift.max($0, Swift.abs($1)) }
        }
        var window: [Int] = []
        var first = 0
        var next = 0
        return magnitudes.indices.map { tick in
            while next < magnitudes.count, next <= tick + ahead {
                while window.count > first, let last = window.last, magnitudes[last] <= magnitudes[next] {
                    window.removeLast()
                }
                window.append(next)
                next += 1
            }
            while window[first] < tick - back {
                first += 1
            }
            if first > 4_096, first * 2 > window.count {
                window.removeFirst(first)
                first = 0
            }
            return magnitudes[window[first]]
        }
    }
}
