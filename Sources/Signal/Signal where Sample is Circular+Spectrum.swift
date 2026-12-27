public import Fourier
internal import Numeric
public import Pitch
public import Trigonometry

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular & Sendable {
    @inlinable
    public func spectrum(at centre: Ordinal, count: Cardinal, window: Window) throws(Error) -> Spectrum {
        try frames(centres: [Int(bitPattern: centre)], count: count, window: window)[0]
    }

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

    @usableFromInline
    internal static func decibels(_ amplitude: Double) -> Double {
        20 * Double.math.log10(amplitude + 1e-9)
    }
}

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular {
    @inlinable
    public func chroma(
        octaves: ClosedRange<Int>,
        tuning: Pitch.Tuning = .standard,
        window: Cardinal,
        hop: Cardinal
    ) -> Chroma {
        var powers: [Pitch.Class: Sample] = [:]
        for `class` in Pitch.Class.allCases {
            powers[`class`] = octaves.reduce(Sample.zero) { sum, octave in
                sum + power(at: Sample(Pitch(`class`, octave: Integer(octave)).frequency(in: tuning).underlying), window: window, hop: hop)
            }
        }
        return Chroma(powers: powers)
    }
}
