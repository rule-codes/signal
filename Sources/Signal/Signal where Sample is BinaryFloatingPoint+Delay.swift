extension Signal where Sample: BinaryFloatingPoint {
    @inlinable
    public func combed(delay: Cardinal, feedback: Sample, damping: Sample) -> Self {
        let whole: Sample = 1
        let fresh = whole - damping
        return delayed(by: delay) { old, sample, state in
            state = fresh * old + damping * state
            return (sample + feedback * state, old)
        }
    }

    @inlinable
    public func dispersed(delay: Cardinal, gain: Sample) -> Self {
        delayed(by: delay) { old, sample, _ in
            let new = sample + gain * old
            return (new, old - gain * new)
        }
    }

    @inlinable
    internal func delayed(
        by delay: Cardinal,
        _ pass: (_ old: Sample, _ sample: Sample, _ state: inout Sample) -> (kept: Sample, heard: Sample)
    ) -> Self {
        let span = Swift.min(Self.whole(delay), long)
        guard span > 0 else { return self }
        var result = storage
        for channel in 0..<wide {
            var line = [Sample](repeating: 0, count: span)
            var state: Sample = 0
            var place = 0
            for index in places(of: channel) {
                let (kept, heard) = pass(line[place], result[index], &state)
                line[place] = kept
                result[index] = heard
                place = place + 1 == span ? 0 : place + 1
            }
        }
        return Self(rate: rate, wide: wide, storage: result)
    }
}
