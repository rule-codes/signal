public import Fourier
internal import Numeric
public import Pitch
public import Trigonometry

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular & Sendable {
    /// The spectrum of the frame of `count` ticks centred on `centre`: the ticks from centre − ⌊count / 2⌋ on, the
    /// channels' mean at each, zero before the start and past the end, weighted by the window. A bin's level is
    /// 20 log₁₀(|X[k]| × 2 / Σw + 10⁻⁹), X the frame's transform and Σw the window's weights summed, so a sine of
    /// amplitude A on a bin reads 20 log₁₀ A and silence reads −180. Fails with `.count` for a frame of no ticks.
    @inlinable
    public func spectrum(at centre: Ordinal, count: Cardinal, window: Window) throws(Error) -> Spectrum {
        try frames(centres: [Int(bitPattern: centre)], count: count, window: window)[0]
    }

    /// Spectra of frames centred every `hop` ticks from `start` up to but not at `end`, each as
    /// `spectrum(at:count:window:)` takes it. Fails with `.count` for a frame of no ticks or a hop of none.
    @inlinable
    public func spectrogram(
        from start: Ordinal,
        to end: Ordinal,
        hop: Cardinal,
        count: Cardinal,
        window: Window
    ) throws(Error) -> Spectrogram {
        let step = Int(bitPattern: hop)
        guard step > 0 else { throw .count }
        let centres = Array(Swift.stride(from: Int(bitPattern: start), to: Int(bitPattern: end), by: step))
        return Spectrogram(
            rate: rate,
            centres: centres.map { Ordinal(UInt($0)) },
            frames: try frames(centres: centres, count: count, window: window)
        )
    }

    @inlinable
    internal func frames(centres: [Int], count: Cardinal, window: Window) throws(Error) -> [Spectrum] {
        let length = Int(bitPattern: count)
        let weights = window.weights(count: count, as: Sample.self)
        let total: Sample = weights.reduce(0, +)
        let scale: Sample = 2 / total
        let share: Sample = 1 / Sample(wide)
        let mono = Swift.stride(from: 0, to: storage.count, by: wide).map { storage[$0..<$0 + wide].reduce(0, +) * share }
        do throws(Fourier.Error) {
            let transform = try Fourier.Transform<Sample>(count: count)
            return try centres.map { (centre: Int) throws(Fourier.Error) -> Spectrum in
                let first = centre - length / 2
                let frame = weights.indices.map { offset in
                    let tick = first + offset
                    return tick >= 0 && tick < long ? mono[tick] * weights[offset] : 0
                }
                let levels = try transform.forward(real: frame).map { bin in
                    Decibel(Sample(Self.decibels(Double(bin.magnitude().value * scale))))
                }
                return Spectrum(rate: rate, count: count, levels: levels)
            }
        } catch {
            throw .count
        }
    }

    /// 20 log₁₀(amplitude + 10⁻⁹).
    @usableFromInline
    internal static func decibels(_ amplitude: Double) -> Double {
        20 * Double.math.log10(amplitude + 1e-9)
    }
}

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    /// The signal's power per pitch class: for each class, `power(at:window:hop:)` at its pitch in each octave of
    /// `octaves`, by `tuning`, added up from the lowest octave. Each pitch is read at its own frequency, so a pitch
    /// closer to its neighbours than the transform's bins are still weighs once.
    @inlinable
    public func chroma(
        octaves: ClosedRange<Int>,
        tuning: Pitch.Tuning = .standard,
        window: Cardinal,
        hop: Cardinal
    ) -> Chroma {
        var powers: [Pitch.Class: Sample] = [:]
        Pitch.Class.allCases.forEach { `class` in
            powers[`class`] = octaves.reduce(Sample.zero) { sum, octave in
                sum + power(at: Sample(Pitch(`class`, octave: octave).frequency(in: tuning).underlying), window: window, hop: hop)
            }
        }
        return Chroma(powers: powers)
    }
}
