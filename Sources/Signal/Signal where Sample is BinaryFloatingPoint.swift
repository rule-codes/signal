internal import Numeric
public import Rational
public import Standard_Library_Extensions

extension Signal where Sample: BinaryFloatingPoint {
    public func step(over seconds: Rational) -> Sample {
        let span = seconds.approximation(as: Double.self)
        let rate = self.rate.frequency.approximation(as: Double.self)
        guard span > 0, rate > 0 else { return 1 }
        return Sample(1 - Double.math.exp(-1 / (span * rate)))
    }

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

    @inlinable
    public func limited(below ceiling: Sample, peaks: [Sample], ahead: Cardinal, release: Rational) throws(Error) -> Self {
        guard peaks.count == long else { throw .count }
        let span = Int(bitPattern: ahead)
        let back = step(over: release)
        var after = peaks.map { Swift.min(1, ceiling / Swift.max($0, Sample.leastNormalMagnitude)) }
        let window = span + 1
        var least = after
        for tick in least.indices where tick % window != 0 { least[tick] = Swift.min(least[tick - 1], least[tick]) }
        for tick in after.indices.reversed() where (tick + 1) % window != 0 && tick + 1 < long {
            after[tick] = Swift.min(after[tick + 1], after[tick])
        }
        for tick in least.indices {
            let last = Swift.min(long - 1, tick + span)
            least[tick] = last / window == tick / window ? after[tick] : Swift.min(after[tick], least[last])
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

    @usableFromInline
    internal func time(of tick: Int) -> Double {
        Double(tick) / rate.frequency.approximation(as: Double.self)
    }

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

    @inlinable
    public func differenced() -> Self {
        Self(rate: rate, wide: wide, storage: storage.indices.map { storage[$0] - ($0 >= wide ? storage[$0 - wide] : 0) })
    }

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

    @inlinable
    public var rootMeanSquare: Sample {
        guard !storage.isEmpty else { return 0 }
        let sum = storage.reduce(0.0) { $0 + Double($1 * $1) }
        return Sample((sum / Double(storage.count)).squareRoot())
    }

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

    @inlinable
    internal func ticks(in seconds: Rational) -> Int {
        let ticks = seconds.approximation(as: Double.self) * rate.frequency.approximation(as: Double.self)
        return ticks > 0 ? Int(ticks.rounded()) : 0
    }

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
