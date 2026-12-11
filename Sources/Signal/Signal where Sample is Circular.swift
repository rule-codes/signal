public import Fourier
internal import Numeric
internal import Waveform

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    @inlinable
    public func filtered(_ pass: Filter, damping: Sample, cutoff: (_ tick: Ordinal) -> Sample) -> Self {
        let rate = self.rate.frequency.approximation(as: Sample.self)
        var low = [Sample](repeating: 0, count: wide)
        var band = [Sample](repeating: 0, count: wide)
        var result = storage
        for start in stride(from: 0, to: storage.count, by: wide) {
            let f = 2 * Sample.sin(Sample.pi * cutoff(Ordinal(UInt(start / wide))) / rate)
            for channel in low.indices {
                let index = start + channel
                low[channel] += f * band[channel]
                let high = storage[index] - low[channel] - damping * band[channel]
                band[channel] += f * high
                switch pass {
                case .low: result[index] = low[channel]
                case .band: result[index] = band[channel]
                case .high: result[index] = high
                }
            }
        }
        return Self(rate: self.rate, wide: wide, storage: result)
    }

    @inlinable
    public func power(at frequency: Sample, window: Cardinal, hop: Cardinal) -> Sample {
        let rate = self.rate.frequency.approximation(as: Sample.self)
        let length = Int(bitPattern: window)
        let step = Swift.max(Int(bitPattern: hop), 1)
        let goertzel = Fourier.Goertzel(frequency: frequency / rate)
        let mono = stride(from: 0, to: storage.count, by: wide).map { storage[$0..<$0 + wide].reduce(0, +) }
        var total: Sample = 0
        var start = 0
        while length > 0, start + length <= long {
            total += goertzel.power(of: mono[start..<start + length])
            start += step
        }
        return total
    }

    @inlinable
    public func panned(_ pan: Pan) throws(Error) -> Self {
        guard wide == 1 else { throw .channels }
        let left = pan.gains.left.value
        let right = pan.gains.right.value
        var result: [Sample] = []
        result.reserveCapacity(long * 2)
        for sample in storage {
            result.append(sample * left)
            result.append(sample * right)
        }
        return Self(rate: rate, wide: 2, storage: result)
    }
}

extension Signal where Sample: BinaryFloatingPoint {
    @inlinable
    public static func tone(_ partials: [Partial], attack: Double, rate: Rate, count: Cardinal) -> Self {
        let hertz = rate.frequency.approximation(as: Double.self)
        let storage = (0..<Int(bitPattern: count)).map { tick -> Sample in
            let time = Double(tick) / hertz
            let sum = partials.reduce(0.0) { sum, partial in
                let local = time - partial.onset
                guard local >= 0 else { return sum }
                var phase = partial.frequency * local
                if let glide = partial.glide, glide.within > 0 {
                    phase += (glide.from - partial.frequency) * glide.within * (1 - Self.exponential(-local / glide.within))
                }
                let level = Self.envelope(local, attack: attack, decay: partial.decay)
                return sum + partial.amplitude * level * Self.sine(phase)
            }
            return Sample(sum)
        }
        return Self(rate: rate, wide: 1, storage: storage)
    }
}

extension Signal {
    @usableFromInline
    internal static func sine(_ phase: Double) -> Double { Waveform.sine.value(at: phase) }
}

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    public func band(from low: Sample, to high: Sample) -> Self {
        let damping = Sample(2).squareRoot()
        return filtered(.high, damping: damping, cutoff: { _ in low }).filtered(.low, damping: damping, cutoff: { _ in high })
    }

    public func level(
        over other: Self,
        from low: Sample,
        to high: Sample,
        every hop: Cardinal,
        floor: Decibel = -70,
        within: Decibel? = nil
    ) -> [Decibel?] {
        precondition(rate == other.rate, "two signals are compared at one rate")
        func first(_ signal: Self) -> Self {
            guard signal.channels > 1 else { return signal }
            return Self(rate: signal.rate, wide: 1, storage: signal.channel(0))
        }
        let mine = first(self).band(from: low, to: high).levels(every: hop)
        let theirs = first(other).band(from: low, to: high).levels(every: hop)
        var least = floor.amplitude
        let own = least
        if let within {
            let sounding = mine.channel(0).filter { $0 > own }.sorted()
            if !sounding.isEmpty { least = Swift.max(least, sounding[sounding.count / 2] / within.amplitude) }
        }
        let quiet = least
        return Swift.zip(mine.channel(0), theirs.channel(0)).map { a, b in
            guard a > quiet, b > own else { return nil }
            return Decibel(Sample(20 * Double.math.log10(Double(a / b))))
        }
    }
}
