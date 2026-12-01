public import Fourier
internal import Numeric
internal import Waveform

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    /// The signal through a Chamberlin state-variable filter, each channel on its own from rest: per tick, with
    /// f = 2 sin(π × cutoff / rate), low += f × band, high = sample − low − damping × band, band += f × high,
    /// and the tick's sample is the `pass` output. The cutoff, in cycles a second, may change from tick to tick;
    /// the filter is stable while it stays below about a sixth of the rate. Less damping rings more.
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

    /// The power of the signal at one frequency, by swift-fourier's Goertzel at frequency / rate: the channels summed
    /// at each tick, windows of `window` ticks taken every `hop` ticks from the first, and each whole window's power,
    /// |Σ x[t] e^(−2πi t × frequency / rate)|², added up. A window that would run past the end is not taken.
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

    /// A one-channel signal placed between two channels by constant power, each side the sample times its gain by
    /// the pan law `Pan.gains`: in the middle each side keeps the sample whole. Fails with `.channels` unless the
    /// signal has one channel.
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
    /// A tone of one channel, `count` ticks long: at time t, in the unit the rate is per, the sum over the partials
    /// that have begun of amplitude × min(1, (t − onset) / attack) × e^(−(t − onset) / decay) × the sine
    /// (`Waveform.sine`) of the partial's phase, computed in `Double`. The phase at time s after the onset is
    /// frequency × s, or with a glide frequency × s + (from − frequency) × within × (1 − e^(−s / within)), the
    /// integral of a frequency starting at `from` and settling on `frequency`. Each partial rises over the attack
    /// from its own onset; an attack of zero or less starts it whole, a decay of zero or less is silence.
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
