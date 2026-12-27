internal import Numeric
public import Rational
public import Trigonometry

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular & Sendable {
    public func intonation(of asked: Sample, from start: Rational, to end: Rational, every hop: Rational) throws(Error) -> Intonation {
        let step = ticks(in: hop)
        guard step > 0 else { throw .count }
        return try intonation(of: Double(asked), from: tick(at: start), to: tick(at: end), every: step)
    }

    public func unrest(of asked: Sample, from start: Rational, to end: Rational) throws(Error) -> Unrest? {
        let hertz = rate.frequency.approximation(as: Double.self)
        let first = tick(at: start)
        let last = tick(at: end)
        let fifth = stretch(hertz / 200)
        let track = try intonation(of: Double(asked), from: first, to: last, every: fifth)
        let period = hertz / Double(asked)
        let width = stretch(period * (hertz / 100 / period).rounded(.up))
        let levels = loudness(from: first, to: last, width: width, every: fifth).filter { $0 > 0 }.map { Self.decibels($0) }
        guard let spread = track.spread, let drift = track.drift,
            let level = Self.spread(levels)
        else { return nil }
        return Unrest(level: Decibel(Sample(level)), pitch: spread, drift: drift)
    }

    public func ending(at end: Rational, after delay: Rational, held: Range<Rational>) -> Decibel? {
        let hertz = rate.frequency.approximation(as: Double.self)
        let width = stretch(hertz / 100)
        let at = tick(at: end + delay)
        let steady = loudness(from: tick(at: held.lowerBound), to: tick(at: held.upperBound), width: width, every: Swift.max(1, width / 2))
        guard let level = Self.percentile(steady, 50), level > 0,
            let after = loudness(from: at, to: at, width: width, every: 1).first, after > 0
        else { return nil }
        return Decibel(Sample(Self.decibels(after) - Self.decibels(level)))
    }

    public func speaking(
        of asked: Sample,
        from onset: Rational,
        within limit: Rational,
        periods: Cardinal = 10,
        likeness: Sample = 0.9
    ) -> Rational? {
        let hertz = rate.frequency.approximation(as: Double.self)
        let period = hertz / Double(asked)
        let shortest = Swift.max(2, ticks((period * 0.97).rounded(.down)))
        let longest = Swift.max(shortest, ticks((period * 1.03).rounded(.up)))
        let needed = Self.whole(periods)
        let mono = averaged()
        let first = tick(at: onset)
        let latest = tick(at: onset + limit)
        var start = first
        var run = 0
        var runStart = first
        while start + 2 * longest <= long, start <= latest || run > 0 {
            var best = shortest
            var most = -Double.infinity
            for lag in shortest...longest {
                let alike = Self.likeness(mono, start, lag)
                if alike > most {
                    most = alike
                    best = lag
                }
            }
            if most >= Double(likeness) {
                if run == 0 { runStart = start }
                run += 1
                if run >= needed { return rate.start(of: Integer(runStart)) - onset }
            } else {
                run = 0
            }
            start += best
        }
        return nil
    }

    public func slips(of asked: Sample, from start: Rational, to end: Rational) throws(Error) -> Slips {
        let hertz = rate.frequency.approximation(as: Double.self)
        guard Double(asked) > 0, 2 * Double(asked) <= hertz, hertz > 20_000 else { throw .rate }
        let period = hertz / Double(asked)
        let first = tick(at: start)
        let last = tick(at: end)
        let high = Self.highpassed(averaged(), cutoff: 8000, rate: hertz)
        let energy = high.map { $0 * $0 }
        let reach = stretch(hertz / 8000)
        let sums = Self.running(high)
        let smooth = energy.indices.map { index in
            let low = Swift.max(0, index - reach / 2)
            let top = Swift.min(energy.count, low + reach)
            return Self.sum(sums, from: low, to: top) / Double(top - low)
        }
        let ceiling = smooth.prefix(last).dropFirst(first).max() ?? 0
        var shares: [Sample] = []
        var split = 0
        var periods = 0
        var from = first
        while true {
            let to = first + ticks(Double(periods + 1) * period)
            guard to <= last else { break }
            let share = from..<to
            from = to
            periods += 1
            let whole = Self.sum(sums, from: share.lowerBound, to: share.upperBound)
            guard whole > 0 else { continue }
            var largest = 0.0
            var running = 0.0
            var bursts = 0
            for (level, part) in Swift.zip(smooth[share], energy[share]) {
                if level > Swift.max(0.01 * ceiling, 1e-6) {
                    if running == 0 { bursts += 1 }
                    running += part
                    largest = Swift.max(largest, running)
                } else {
                    running = 0
                }
            }
            guard bursts > 0 else { continue }
            shares.append(Sample(largest / whole))
            if bursts > 1 { split += 1 }
        }
        return Slips(periods: Cardinal(UInt(bitPattern: periods)), shares: shares, split: Cardinal(UInt(bitPattern: split)))
    }

    public func octaves(from low: Sample, count: Cardinal) throws(Error) -> [Decibel] {
        var length = 8192
        while length > long, length > 2 { length /= 2 }
        guard Double(low) > 0, let bands = Int(exactly: count), bands >= 0 else { throw .count }
        let half = length / 2
        let centres = Array(Swift.stride(from: half, through: Swift.max(half, long - half), by: half))
        let spectra = try frames(centres: centres, count: Cardinal(UInt(bitPattern: length)), window: .hann)
        var power = [Double](repeating: 0, count: half + 1)
        for spectrum in spectra {
            for (bin, level) in spectrum.levels.enumerated() where bin < power.count { power[bin] += Double.math.pow(10, Double(level.value) / 10) }
        }
        let whole = power.reduce(0, +)
        let width = rate.frequency.approximation(as: Double.self) / Double(length)
        var shares = [Double](repeating: 0, count: bands)
        for (bin, part) in power.enumerated() {
            let frequency = Double(bin) * width
            let octave = (Double.math.log10(frequency / Double(low)) / Double.math.log10(2)).rounded(.down)
            if let band = Int(exactly: octave), band >= 0, band < shares.count { shares[band] += part }
        }
        return shares.map { Decibel(Sample(10 * Double.math.log10(($0 + 1e-30) / (whole + 1e-30)))) }
    }

    public func dip(at join: Rational, within reach: Rational) -> Decibel? {
        let hertz = rate.frequency.approximation(as: Double.self)
        let width = stretch(hertz / 200)
        let step = stretch(hertz / 1000)
        let span = stretch(reach.approximation(as: Double.self) * hertz)
        let at = tick(at: join)
        let (left, right) = (at - span, at + span)
        let (first, last) = (left - span, right + span)
        guard first - width / 2 >= 0, last + width / 2 <= long else { return nil }
        let before = loudness(from: first, to: left, width: width, every: step)
        let after = loudness(from: right, to: last, width: width, every: step)
        let near = loudness(from: left, to: right, width: width, every: step)
        guard let earlier = Self.percentile(before, 50), let later = Self.percentile(after, 50),
            let lowest = near.min(), lowest > 0, earlier + later > 0
        else { return nil }
        return Decibel(Sample(Self.decibels(lowest) - Self.decibels((earlier + later) / 2)))
    }
}

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular & Sendable {
    internal func intonation(of pitch: Double, from start: Int, to end: Int, every step: Int) throws(Error) -> Intonation {
        let hertz = rate.frequency.approximation(as: Double.self)
        guard pitch > 0, hertz > 0 else { throw .rate }
        guard let highest = Int(exactly: Swift.min(10, (hertz / 2 - 500) / pitch).rounded(.down)), highest >= 1 else { throw .rate }
        var length = 1024
        while length <= long, Double(length) < 8 * hertz / pitch { length *= 2 }
        let first = Swift.max(start, length / 2)
        let last = Swift.min(end, long - length / 2)
        guard first <= last else { return Intonation(instants: [], cents: []) }
        let centres = Array(Swift.stride(from: first, through: last, by: step))
        let spectra = try frames(centres: centres, count: Cardinal(UInt(bitPattern: length)), window: .hann)
        let width = hertz / Double(length)
        let reach = Double.math.pow(2, 70.0 / 1200)
        var instants: [Rational] = []
        var cents: [Sample] = []
        for (centre, spectrum) in Swift.zip(centres, spectra) {
            var sum = 0.0
            var weight = 0.0
            let levels = spectrum.levels
            for number in 1...highest {
                let target = Double(number) * pitch
                let low = Swift.max(1, ticks((target / reach / width).rounded(.up)))
                let high = Swift.min(levels.count - 2, ticks((target * reach / width).rounded(.down)))
                guard low <= high else { continue }
                var loudest = low
                for bin in low...high where levels[bin] > levels[loudest] { loudest = bin }
                let before = Double(levels[loudest - 1].value)
                let peak = Double(levels[loudest].value)
                let after = Double(levels[loudest + 1].value)
                let bend = before - 2 * peak + after
                let shift = bend < 0 ? 0.5 * (before - after) / bend : 0
                let power = Double.math.pow(10, peak / 10)
                sum += (Double(loudest) + shift) * width / Double(number) * power
                weight += power
            }
            guard weight > 0 else { continue }
            instants.append(rate.start(of: Integer(centre)))
            cents.append(Sample(1200 * Double.math.log10(sum / weight / pitch) / Double.math.log10(2)))
        }
        return Intonation(instants: instants, cents: cents)
    }

    internal func loudness(from start: Int, to end: Int, width: Int, every step: Int) -> [Double] {
        let squares = Self.running(averaged())
        return Swift.stride(from: start, through: end, by: step).compactMap { centre in
            let low = centre - width / 2
            let high = low + width
            guard low >= 0, high < squares.count else { return nil }
            return (Swift.max(Self.sum(squares, from: low, to: high), 0) / Double(width)).squareRoot()
        }
    }

    internal static func highpassed(_ mono: [Double], cutoff: Double, rate: Double) -> [Double] {
        let omega = 2 * Double.pi * cutoff / rate
        let alpha = Double.math.sin(omega) / (2 * 0.5.squareRoot())
        let cosine = Double.math.cos(omega)
        let scale = 1 + alpha
        let b0 = (1 + cosine) / 2 / scale
        let b1 = -(1 + cosine) / scale
        let a1 = -2 * cosine / scale
        let a2 = (1 - alpha) / scale
        var x1 = 0.0
        var x2 = 0.0
        var y1 = 0.0
        var y2 = 0.0
        return mono.map { x in
            let y = b0 * x + b1 * x1 + b0 * x2 - a1 * y1 - a2 * y2
            x2 = x1
            x1 = x
            y2 = y1
            y1 = y
            return y
        }
    }

    internal static func running(_ values: [Double]) -> [Double] {
        var sums: [Double] = []
        sums.reserveCapacity(values.count + 1)
        var total = 0.0
        sums.append(total)
        for value in values {
            total += value * value
            sums.append(total)
        }
        return sums
    }

    internal static func sum(_ sums: [Double], from low: Int, to high: Int) -> Double { sums[high] - sums[low] }

    internal func tick(at instant: Rational) -> Int {
        let nearest = ticks(in: instant)
        return nearest < long ? nearest : long
    }

    internal static func likeness(_ mono: [Double], _ start: Int, _ lag: Int) -> Double {
        var cross = 0.0
        var one = 0.0
        var other = 0.0
        for (a, b) in Swift.zip(mono.dropFirst(start).prefix(lag), mono.dropFirst(start).dropFirst(lag)) {
            cross += a * b
            one += a * a
            other += b * b
        }
        let scale = (one * other).squareRoot()
        return scale > 0 ? cross / scale : 0
    }
}

extension Signal {
    internal static func percentile(_ values: [Double], _ share: Double) -> Double? {
        let sorted = values.sorted()
        let position = share / 100 * Double(sorted.endIndex - 1)
        guard let below = Int(exactly: position.rounded(.down)), below >= 0, below < sorted.count else { return nil }
        let above = Swift.min(below + 1, sorted.endIndex - 1)
        let part = position - Double(below)
        return sorted[below] + (sorted[above] - sorted[below]) * part
    }

    internal static func spread(_ values: [Double]) -> Double? {
        guard let low = percentile(values, 5), let high = percentile(values, 95) else { return nil }
        return high - low
    }
}
