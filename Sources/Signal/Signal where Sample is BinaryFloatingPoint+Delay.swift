extension Signal where Sample: BinaryFloatingPoint {
    /// The signal through a feedback comb with a damped loop, each channel on its own from rest: with the loop's
    /// state s, per tick the output is y[n] = x[n − delay] + feedback × s[n − delay], and
    /// s[n] = (1 − damping) × y[n] + damping × s[n − 1], a one-pole low-pass that takes the high frequencies out of
    /// each pass round the loop. The result is as long as the signal, so what would still ring is cut off; pad the
    /// signal first to keep it. A delay of no ticks changes nothing. The loop dies away while the feedback's
    /// magnitude is under 1 and the damping is from 0 up to but not at 1.
    @inlinable
    public func combed(delay: Cardinal, feedback: Sample, damping: Sample) -> Self {
        let span = Int(bitPattern: delay)
        guard span > 0 else { return self }
        var result = storage
        for channel in storage.indices.prefix(wide) {
            var line = [Sample](repeating: 0, count: span)
            var state: Sample = 0
            var place = 0
            for index in stride(from: channel, to: storage.count, by: wide) {
                let out = line[place]
                state = (1 - damping) * out + damping * state
                line[place] = storage[index] + feedback * state
                result[index] = out
                place = place + 1 == span ? 0 : place + 1
            }
        }
        return Self(rate: rate, wide: wide, storage: result)
    }

    /// The signal through a Schroeder all-pass, each channel on its own from rest: with v[n] = x[n] + gain × v[n − delay],
    /// the output is y[n] = v[n − delay] − gain × v[n]. Every frequency passes at its own level and only its timing
    /// changes, so a click becomes a train of echoes `delay` ticks apart whose squares add up to the click's. The
    /// result is as long as the signal. A delay of no ticks changes nothing.
    @inlinable
    public func dispersed(delay: Cardinal, gain: Sample) -> Self {
        let span = Int(bitPattern: delay)
        guard span > 0 else { return self }
        var result = storage
        for channel in storage.indices.prefix(wide) {
            var line = [Sample](repeating: 0, count: span)
            var place = 0
            for index in stride(from: channel, to: storage.count, by: wide) {
                let old = line[place]
                let new = storage[index] + gain * old
                line[place] = new
                result[index] = old - gain * new
                place = place + 1 == span ? 0 : place + 1
            }
        }
        return Self(rate: rate, wide: wide, storage: result)
    }
}
