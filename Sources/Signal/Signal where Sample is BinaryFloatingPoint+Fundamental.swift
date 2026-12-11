extension Signal where Sample: BinaryFloatingPoint {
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
