extension Signal where Sample: BinaryFloatingPoint {
    /// The stretches where the signal is quieter than `level` for longer than `least`, in order, as instants in the
    /// unit the rate is per.
    ///
    /// The signal is measured in windows of a hundredth of that unit, rounded to the nearest tick and at least one,
    /// the last window what is left: a window is quiet when the mean square of all its samples over every channel
    /// lies under `level`, full scale at 1 being 0 dB. A silence runs from the start of its first quiet window to
    /// the end of its last, so it is a whole number of windows, and may begin at the start of the signal or end at
    /// its end.
    public func silences(below level: Decibel = -40, longerThan least: Rational) -> [Range<Rational>] {
        let width = Swift.max(1, rate.nearest(to: 0.01).exactly(Int.self) ?? 1)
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

    /// The signal's level every `hop` ticks: one channel, at the rate over `hop`, each tick the root mean square of
    /// a stretch of `hop` ticks over every channel, from the start, the last stretch what is left. A hop of no ticks
    /// is one tick.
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

    /// The instant, within `reach` of `instant`, of the tick where the signal rises most from the tick before, the
    /// channels averaged; the first of equal rises. It is nil where the signal does not rise there. The ticks
    /// looked at run from the one that holds `instant − reach`, but never the first, to the first that starts at or
    /// after `instant + reach`, but never past the last.
    public func onset(near instant: Rational, within reach: Rational) -> Rational? {
        guard long > 1 else { return nil }
        let mean = (0..<long).map { tick in
            storage[(tick * wide)..<((tick + 1) * wide)].reduce(0.0) { $0 + Double($1) } / Double(wide)
        }
        let low = rate.index(at: instant - reach)
        let high = rate.started(before: instant + reach)
        let first = low < Integer(1) ? 1 : (low.exactly(Int.self) ?? long)
        let last = high > Integer(long - 1) ? long - 1 : (high.exactly(Int.self) ?? 0)
        guard first <= last else { return nil }
        let rising = (first...last).max { mean[$0] - mean[$0 - 1] < mean[$1] - mean[$1 - 1] }
        guard let rising, mean[rising] > mean[rising - 1] else { return nil }
        return rate.start(of: Integer(rising))
    }
}
