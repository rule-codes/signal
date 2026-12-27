extension Signal where Sample: BinaryFloatingPoint {
    public func fundamental(near guess: Sample, within: Sample = 0.06) -> Sample? {
        let hertz = rate.frequency.approximation(as: Double.self)
        let share = Double(within)
        guard share > 0 else { return nil }
        let ratio = hertz / Double(guess)
        let period = ticks(ratio.rounded(.towardZero))
        let span = long - 2 * period
        let low = ticks((Double(period) * (1 - share)).rounded(.towardZero))
        let high = ticks((Double(period) * (1 + share)).rounded(.towardZero))
        guard span > 0, low >= 2 else { return nil }
        let mono = averaged()
        let mean = mono.reduce(0, +) / Double(mono.count)
        let centred = mono.map { $0 - mean }
        func likeness(_ lag: Int) -> Double {
            Swift.zip(centred.prefix(span), centred.dropFirst(lag)).reduce(0.0) { $0 + $1.0 * $1.1 }
        }
        var best = low
        var most = likeness(low)
        for lag in low...high {
            let alike = likeness(lag)
            if alike > most {
                most = alike
                best = lag
            }
        }
        let before = likeness(best - 1)
        let after = likeness(best + 1)
        let bend = before - 2 * most + after
        guard bend < 0 else { return nil }
        return Sample(hertz / (Double(best) + 0.5 * (before - after) / bend))
    }
}
