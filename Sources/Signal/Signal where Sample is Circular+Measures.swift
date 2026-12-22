internal import Numeric
public import Rational
public import Trigonometry

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular & Sendable {
    public func intonation(of asked: Sample, from start: Rational, to end: Rational, every hop: Rational) throws(Error) -> Intonation {
        let hertz = rate.frequency.approximation(as: Double.self)
        let step = Int((hop.approximation(as: Double.self) * hertz).rounded())
        guard step > 0 else { throw .count }
        return try intonation(of: Double(asked), from: tick(at: start), to: tick(at: end), every: step)
    }

    public func unrest(of asked: Sample, from start: Rational, to end: Rational) throws(Error) -> Unrest? {
        let hertz = rate.frequency.approximation(as: Double.self)
        let first = tick(at: start)
        let last = tick(at: end)
        let fifth = Swift.max(1, Int((hertz / 200).rounded()))
        let track = try intonation(of: Double(asked), from: first, to: last, every: fifth)
        let period = hertz / Double(asked)
        let width = Swift.max(1, Int((period * (hertz / 100 / period).rounded(.up)).rounded()))
        let levels = loudness(from: first, to: last, width: width, every: fifth).filter { $0 > 0 }.map { Self.decibels($0) }
        guard let spread = track.spread, let drift = track.drift,
            let low = Self.percentile(levels, 5), let high = Self.percentile(levels, 95)
        else { return nil }
        return Unrest(level: Decibel(Sample(high - low)), pitch: spread, drift: drift)
    }

    public func ending(at end: Rational, after delay: Rational, held: Range<Rational>) -> Decibel? {
        let hertz = rate.frequency.approximation(as: Double.self)
        let width = Swift.max(1, Int((hertz / 100).rounded()))
        let at = tick(at: end + delay)
        guard at - width / 2 >= 0, at + width / 2 <= long else { return nil }
        let steady = loudness(from: tick(at: held.lowerBound), to: tick(at: held.upperBound), width: width, every: width / 2)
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
        let shortest = Swift.max(2, Int((period * 0.97).rounded(.down)))
        let longest = Swift.max(shortest, Int((period * 1.03).rounded(.up)))
        let needed = Int(bitPattern: periods)
        let mono = averaged()
        let first = tick(at: onset)
        let latest = tick(at: onset + limit)
        var start = first
        var run = 0
        var runStart = first
        while start + 2 * longest <= long, start <= latest + needed * longest {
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
                if run >= needed { return runStart <= latest ? rate.start(of: Integer(runStart)) - onset : nil }
            } else {
                run = 0
            }
            start += best
        }
        return nil
    }

    public func slips(of asked: Sample, from start: Rational, to end: Rational) throws(Error) -> Slips {
        let hertz = rate.frequency.approximation(as: Double.self)
        guard Double(asked) > 0, hertz > 20_000 else { throw .rate }
        let period = hertz / Double(asked)
        let first = tick(at: start)
        let last = tick(at: end)
        let high = Self.highpassed(averaged(), cutoff: 8000, rate: hertz)
        let reach = Swift.max(1, Int((hertz / 8000).rounded()))
        var energy = [Double](repeating: 0, count: high.count)
        for index in high.indices { energy[index] = high[index] * high[index] }
        var sums = [0.0]
        sums.reserveCapacity(energy.count + 1)
        var total = 0.0
        for value in energy {
            total += value
            sums.append(total)
        }
        var smooth = [Double](repeating: 0, count: energy.count)
        for index in energy.indices {
            let low = Swift.max(0, index - reach / 2)
            let top = Swift.min(energy.count, low + reach)
            smooth[index] = (sums[top] - sums[low]) / Double(top - low)
        }
        let ceiling = smooth[Swift.min(first, smooth.count)..<Swift.min(Swift.max(last, first), smooth.count)].max() ?? 0
        var shares: [Sample] = []
        var split = 0
        var periods = 0
        var index = 0
        while first + Int((Double(index + 1) * period).rounded()) <= Swift.min(last, high.count) {
            let from = first + Int((Double(index) * period).rounded())
            let to = first + Int((Double(index + 1) * period).rounded())
            index += 1
            periods += 1
            let whole = sums[to] - sums[from]
            guard ceiling > 1e-6, whole > 0 else { continue }
            var largest = 0.0
            var running = 0.0
            var bursts = 0
            for tick in from..<to {
                if smooth[tick] > Swift.max(0.01 * ceiling, 1e-6) {
                    if running == 0 { bursts += 1 }
                    running += energy[tick]
                    largest = Swift.max(largest, running)
                } else {
                    running = 0
                }
            }
            guard bursts > 0 else { continue }
            shares.append(Sample(largest / whole))
            if bursts > 1 { split += 1 }
        }
        return Slips(periods: Cardinal(UInt(periods)), shares: shares, split: Cardinal(UInt(split)))
    }

    public func octaves(from low: Sample, count: Cardinal) throws(Error) -> [Decibel] {
        var length = 8192
        while length > long, length > 2 { length /= 2 }
        guard length >= 2, Double(low) > 0 else { throw .count }
        let centres = Array(Swift.stride(from: length / 2, through: Swift.max(length / 2, long - length / 2), by: length / 2))
        let spectra = try frames(centres: centres, count: Cardinal(UInt(length)), window: .hann)
        guard let bins = spectra.first?.levels.count else { throw .count }
        let power = (0..<bins).map { bin in
            spectra.reduce(0.0) { $0 + Double.math.pow(10, Double($1.levels[bin].value) / 10) }
        }
        let whole = power.reduce(0, +)
        let width = rate.frequency.approximation(as: Double.self) / Double(length)
        let bands = Int(bitPattern: count)
        var shares = [Double](repeating: 0, count: bands)
        for (bin, part) in power.enumerated() {
            let frequency = Double(bin) * width
            guard frequency >= Double(low) else { continue }
            let band = Int((Double.math.log10(frequency / Double(low)) / Double.math.log10(2)).rounded(.down))
            if band < bands { shares[band] += part }
        }
        return shares.map { Decibel(Sample(10 * Double.math.log10(($0 + 1e-30) / (whole + 1e-30)))) }
    }

    public func dip(at join: Rational, within reach: Rational) -> Decibel? {
        let hertz = rate.frequency.approximation(as: Double.self)
        let width = Swift.max(1, Int((hertz / 200).rounded()))
        let step = Swift.max(1, Int((hertz / 1000).rounded()))
        let span = Swift.max(1, Int((reach.approximation(as: Double.self) * hertz).rounded()))
        let at = tick(at: join)
        guard at - 2 * span - width / 2 >= 0, at + 2 * span + width / 2 <= long else { return nil }
        let before = loudness(from: at - 2 * span, to: at - span, width: width, every: step)
        let after = loudness(from: at + span, to: at + 2 * span, width: width, every: step)
        let near = loudness(from: at - span, to: at + span, width: width, every: step)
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
        let highest = Swift.min(10, Int((hertz / 2 - 500) / pitch))
        guard highest >= 1 else { throw .rate }
        var length = 1024
        while Double(length) < 8 * hertz / pitch { length *= 2 }
        let first = Swift.max(start, length / 2)
        let last = Swift.min(end, long - length / 2)
        guard first <= last else { return Intonation(instants: [], cents: []) }
        let centres = Array(Swift.stride(from: first, through: last, by: step))
        let spectra = try frames(centres: centres, count: Cardinal(UInt(length)), window: .hann)
        let width = hertz / Double(length)
        let reach = Double.math.pow(2, 70.0 / 1200)
        var instants: [Rational] = []
        var cents: [Sample] = []
        for (centre, spectrum) in Swift.zip(centres, spectra) {
            var sum = 0.0
            var weight = 0.0
            for number in 1...highest {
                let target = Double(number) * pitch
                let low = Swift.max(1, Int((target / reach / width).rounded(.up)))
                let high = Swift.min(spectrum.levels.count - 2, Int((target * reach / width).rounded(.down)))
                guard low <= high else { continue }
                var loudest = low
                for bin in low...high where spectrum.levels[bin] > spectrum.levels[loudest] { loudest = bin }
                let before = Double(spectrum.levels[loudest - 1].value)
                let peak = Double(spectrum.levels[loudest].value)
                let after = Double(spectrum.levels[loudest + 1].value)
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
        let mono = averaged()
        var squares = [0.0]
        squares.reserveCapacity(mono.count + 1)
        var total = 0.0
        for sample in mono {
            total += sample * sample
            squares.append(total)
        }
        return Swift.stride(from: start, through: end, by: Swift.max(step, 1)).compactMap { centre in
            let low = centre - width / 2
            let high = low + width
            guard low >= 0, high <= mono.count, width > 0 else { return nil }
            return (Swift.max(squares[high] - squares[low], 0) / Double(width)).squareRoot()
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
        var out = [Double](repeating: 0, count: mono.count)
        for index in mono.indices {
            let x = mono[index]
            let y = b0 * x + b1 * x1 + b0 * x2 - a1 * y1 - a2 * y2
            out[index] = y
            x2 = x1
            x1 = x
            y2 = y1
            y1 = y
        }
        return out
    }

    internal func averaged() -> [Double] {
        let share = 1 / Double(wide)
        return Swift.stride(from: 0, to: storage.count, by: wide).map { start in
            storage[start..<start + wide].reduce(0.0) { $0 + Double($1) } * share
        }
    }

    internal func tick(at instant: Rational) -> Int {
        let hertz = rate.frequency.approximation(as: Double.self)
        let tick = Int((instant.approximation(as: Double.self) * hertz).rounded())
        return Swift.min(Swift.max(tick, 0), long)
    }

    internal static func likeness(_ mono: [Double], _ start: Int, _ lag: Int) -> Double {
        var cross = 0.0
        var one = 0.0
        var other = 0.0
        for tick in start..<(start + lag) {
            cross += mono[tick] * mono[tick + lag]
            one += mono[tick] * mono[tick]
            other += mono[tick + lag] * mono[tick + lag]
        }
        let scale = (one * other).squareRoot()
        return scale > 0 ? cross / scale : 0
    }
}

extension Signal {
    internal static func percentile(_ values: [Double], _ share: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let position = share / 100 * Double(sorted.endIndex - 1)
        let below = Int(position.rounded(.down))
        let above = Swift.min(below + 1, sorted.endIndex - 1)
        let part = position - Double(below)
        return sorted[below] + (sorted[above] - sorted[below]) * part
    }
}
