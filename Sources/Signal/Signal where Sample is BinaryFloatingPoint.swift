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
        let result = rows { row in
            let highest = row.reduce(0) { Swift.max($0, $1.magnitude) }
            level += (highest - level) * (highest > level ? rise : fall)
            return level
        }
        return Self(rate: rate, wide: 1, storage: result)
    }

    @inlinable
    public func limited(below ceiling: Sample, peaks: [Sample], ahead: Cardinal, release: Rational) throws(Error) -> Self {
        guard peaks.count == long else { throw .count }
        let span = Swift.min(Self.whole(ahead), long)
        let back = step(over: release)
        var after = peaks.map { Swift.min(1, ceiling / Swift.max($0, Sample.leastNormalMagnitude)) }
        let window = span + 1
        var least = after
        var lowest: Sample = 1
        for tick in least.indices {
            lowest = tick % window == 0 ? least[tick] : Swift.min(lowest, least[tick])
            least[tick] = lowest
        }
        lowest = 1
        var next = after.count
        while next > 0 {
            next -= 1
            lowest = next % window == span ? after[next] : Swift.min(lowest, after[next])
            after[next] = lowest
        }
        for (tick, ahead) in after.enumerated() where tick < least.count {
            let last = Swift.min(least.endIndex - 1, tick + span)
            least[tick] = last / window == tick / window ? ahead : Swift.min(ahead, least[last])
        }
        let whole: Sample = 1
        var gain = whole
        var sum: Sample = 0
        var gains: [Sample] = []
        gains.reserveCapacity(least.count)
        for tick in least.indices {
            sum += least[tick]
            if tick >= window { sum -= least[tick - window] }
            gain = Swift.min(sum / Sample(Swift.min(tick, span) + 1), gain + (whole - gain) * back)
            gains.append(gain)
        }
        return amplified(gains)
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
        let shape = try Self.shape(channels: channels, count: count)
        var storage: [Sample] = []
        storage.reserveCapacity(shape.total)
        let whole: Sample = 1
        while storage.count < shape.total {
            let unit = generator.unit(as: Sample.self)
            storage.append(unit + unit - whole)
        }
        return Self(rate: rate, wide: shape.wide, storage: storage)
    }

    @inlinable
    internal func amplified(_ gains: [Sample]) -> Self {
        let wide = wide
        var result = storage
        var index = 0
        for gain in gains {
            for _ in 0..<wide {
                result[index] *= gain
                index += 1
            }
        }
        return Self(rate: rate, wide: wide, storage: result)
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
        return amplified(gains)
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
        let wide = wide
        var result: [Sample] = []
        result.reserveCapacity(storage.count)
        for index in storage.indices { result.append(index >= wide ? storage[index] - storage[index - wide] : storage[index]) }
        return Self(rate: rate, wide: wide, storage: result)
    }

    @inlinable
    public func faded(in rise: Cardinal, out fall: Cardinal) -> Self {
        let up = Self.whole(rise)
        let down = Self.whole(fall)
        let long = long
        let gains = (0..<long).map { tick -> Sample in
            let fadeIn: Sample = up > 0 ? Swift.min(1, Sample(tick) / Sample(up)) : 1
            let fadeOut: Sample = down > 0 ? Swift.min(1, Sample(long - tick) / Sample(down)) : 1
            return fadeIn * fadeOut
        }
        return amplified(gains)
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
        return amplified(gains)
    }

    @inlinable
    internal func ticks(in seconds: Rational) -> Int {
        ticks(seconds.approximation(as: Double.self) * rate.frequency.approximation(as: Double.self))
    }

    @usableFromInline
    internal func averaged() -> [Double] {
        let share = 1 / Double(wide)
        return places(of: 0).map { start in storage[start..<start + wide].reduce(0.0) { $0 + Double($1) } * share }
    }

    @inlinable
    internal func loudest(back: Int, ahead: Int) -> [Sample] {
        let magnitudes = rows { $0.reduce(0) { Swift.max($0, $1.magnitude) } }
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
            return magnitudes[window[first]]
        }
    }
}

extension Signal {
    @usableFromInline
    internal func ticks(_ count: Double) -> Int {
        guard let nearest = Int(exactly: count.rounded()), nearest <= long else { return count > 0 ? long + 1 : 0 }
        return nearest > 0 ? nearest : 0
    }

    @usableFromInline
    internal func stretch(_ count: Double) -> Int {
        let nearest = ticks(count)
        return nearest > 1 ? nearest : 1
    }
}
