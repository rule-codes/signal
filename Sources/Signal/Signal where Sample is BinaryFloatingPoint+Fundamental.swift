extension Signal where Sample: BinaryFloatingPoint {
    /// The frequency the signal repeats at, found near `guess`, in cycles per the unit the rate is per; `nil` when
    /// the signal is too short to tell.
    ///
    /// The channels are averaged at each tick and the mean over all ticks is taken away. With g = ⌊rate / guess⌋
    /// ticks, the likeness at a lag is the sum over the first n − 2g ticks of x[i] × x[i + lag]. The lag of most
    /// likeness from ⌊g(1 − within)⌋ to ⌊g(1 + within)⌋, the first of equals, moved by a parabola through its
    /// neighbours when they bend down, is the period. A sound without its fundamental still repeats at it. `nil` for
    /// a guess of zero or less, a `within` not strictly between zero and one, lags that would start below two, or a
    /// signal of 2g ticks or fewer.
    public func fundamental(near guess: Sample, within: Sample = 0.06) -> Sample? {
        let hertz = rate.frequency.approximation(as: Double.self)
        let share = Double(within)
        guard guess > 0, hertz > 0, share > 0, share < 1 else { return nil }
        let ratio = hertz / Double(guess)
        guard ratio.isFinite, ratio < Double(long) / 2 else { return nil }
        let period = Int(ratio)
        let span = long - 2 * period
        let low = Int(Double(period) * (1 - share))
        let high = Int(Double(period) * (1 + share))
        guard span > 0, low >= 2, high + 1 <= 2 * period else { return nil }
        let scale = 1 / Double(wide)
        let mono = Swift.stride(from: 0, to: storage.count, by: wide).map { start in
            storage[start..<start + wide].reduce(0.0) { $0 + Double($1) } * scale
        }
        let mean = mono.reduce(0, +) / Double(mono.count)
        let centred = mono.map { $0 - mean }
        func likeness(_ lag: Int) -> Double {
            (0..<span).reduce(0.0) { $0 + centred[$1] * centred[$1 + lag] }
        }
        var best = low
        var most = likeness(low)
        for lag in Swift.stride(from: low + 1, through: high, by: 1) {
            let alike = likeness(lag)
            if alike > most {
                most = alike
                best = lag
            }
        }
        let before = likeness(best - 1)
        let after = likeness(best + 1)
        let bend = before - 2 * most + after
        let fine = bend < 0 ? Double(best) + 0.5 * (before - after) / bend : Double(best)
        return Sample(hertz / fine)
    }
}
