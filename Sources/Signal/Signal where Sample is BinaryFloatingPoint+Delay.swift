extension Signal where Sample: BinaryFloatingPoint {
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
