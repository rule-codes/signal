extension Signal where Sample: BinaryFloatingPoint {
    public func silences(below level: Decibel = -40, longerThan least: Rational) -> [Range<Rational>] {
        let width = if let hundredth = rate.nearest(to: 0.01)?.exactly(Int.self) { Swift.max(1, hundredth) } else { 1 }
        let floor = Double(level.power)
        let quiet = Swift.stride(from: 0, to: long, by: width).map { start in
            let window = storage[(start * wide)..<(Swift.min(long, start + width) * wide)]
            let power = window.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(window.count)
            return (start, power < floor)
        }
        var silences: [Range<Rational>] = []
        var first: Int?
        for (start, isQuiet) in quiet + [(long, false)] {
            if isQuiet {
                first = first ?? start
            } else if let from = first {
                let span = rate.start(of: Integer(from))..<rate.start(of: Integer(start))
                if span.upperBound - span.lowerBound > least { silences.append(span) }
                first = nil
            }
        }
        return silences
    }

    public func levels(every hop: Cardinal) -> Self {
        let length = Swift.max(1, Int(bitPattern: hop))
        let levels = Swift.stride(from: 0, to: long, by: length).map { start in
            let stretch = storage[(start * wide)..<(Swift.min(long, start + length) * wide)]
            return Sample((stretch.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(stretch.count)).squareRoot())
        }
        let slower: Rate
        do {
            let frequency = rate.frequency
            slower = try Rate(Rational(numerator: frequency.numerator, denominator: frequency.denominator * Integer(length)))
        } catch {
            preconditionFailure("a positive rate over a positive number of ticks is a rate")
        }
        return Self(rate: slower, wide: 1, storage: levels)
    }

    public func onset(near instant: Rational, within reach: Rational) -> Rational? {
        guard long > 1 else { return nil }
        let mean = (0..<long).map { tick in
            storage[(tick * wide)..<((tick + 1) * wide)].reduce(0.0) { $0 + Double($1) } / Double(wide)
        }
        let low = rate.index(at: instant - reach)
        let high = rate.started(before: instant + reach)
        guard let first = Swift.max(low, Integer(1)).exactly(Int.self),
            let last = Swift.min(high, Integer(long - 1)).exactly(Int.self),
            first <= last
        else { return nil }
        let rising = (first...last).max { mean[$0] - mean[$0 - 1] < mean[$1] - mean[$1 - 1] }
        guard let rising, mean[rising] > mean[rising - 1] else { return nil }
        return rate.start(of: Integer(rising))
    }
}
