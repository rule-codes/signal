extension Signal where Sample: BinaryFloatingPoint {
    public func silences(below level: Decibel = -40, longerThan least: Rational) -> [Range<Rational>] {
        let width = stretch(rate.frequency.approximation(as: Double.self) / 100)
        let floor = Double(level.power)
        var silences: [Range<Rational>] = []
        var first: Int?
        var start = 0
        for isQuiet in powers(every: width, { $0 < floor }) + [false] {
            if isQuiet {
                first = first ?? start
            } else if let from = first {
                let (begin, end) = (rate.start(of: Integer(from)), rate.start(of: Integer(start)))
                if end - begin > least { silences.append(begin..<Swift.max(begin, end)) }
                first = nil
            }
            start = Swift.min(long, start + width)
        }
        return silences
    }

    public func levels(every hop: Cardinal) throws(Error) -> Self {
        let frequency = rate.frequency
        let slower: Rate
        do throws(Rate.Error) {
            slower = try Rate(frequency.numerator, per: frequency.denominator * Integer(UInt(bitPattern: Int(bitPattern: hop))))
        } catch {
            throw .count
        }
        let levels = powers(every: Self.whole(hop)) { Sample($0.squareRoot()) }
        return Self(rate: slower, wide: 1, storage: levels)
    }

    internal func powers<Result>(every ticks: Int, _ result: (Double) -> Result) -> [Result] {
        let size = (ticks < long ? Swift.max(ticks, 1) : Swift.max(long, 1)) * wide
        return Swift.stride(from: 0, to: storage.count, by: size).map { start in
            let stretch = storage[start..<Swift.min(start + size, storage.count)]
            return result(stretch.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(stretch.count))
        }
    }

    public func onset(near instant: Rational, within reach: Rational) -> Rational? {
        let mean = rows { $0.reduce(0.0) { $0 + Double($1) } / Double(wide) }
        let first = Swift.max(1, rate.index(at: instant - reach).clamped(Int.self))
        let last = Swift.min(mean.endIndex - 1, rate.started(before: instant + reach).clamped(Int.self))
        guard first <= last else { return nil }
        var most = 0.0
        var rising: Int?
        for tick in first...last {
            let rise = mean[tick] - mean[tick - 1]
            if rise > most {
                most = rise
                rising = tick
            }
        }
        guard let rising else { return nil }
        return rate.start(of: Integer(rising))
    }
}
