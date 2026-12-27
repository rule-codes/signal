import Numeric
import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct `Spectra` {
        static func sine(_ hertz: Double, amplitude: Double, count: Int) throws -> Signal<Double> {
            let rate = try Rate(Integer(48_000))
            return try Signal(rate: rate, channels: 1, count: Cardinal(UInt(count))) { tick, _ in
                amplitude * Double.sin(2 * Double.pi * hertz * Double(Int(bitPattern: tick)) / 48_000)
            }
        }

        @Test
        func `A window is symmetric, and one tick weighs one`() {
            let hann = Signal<Double>.Window.hann.weights(count: 5, as: Double.self)
            #expect(zip(hann, [0, 0.5, 1, 0.5, 0]).allSatisfy { Swift.abs($0 - $1) < 1e-15 })
            #expect(Signal<Double>.Window.blackman.weights(count: 1, as: Double.self) == [1])
            #expect(Signal<Double>.Window.rectangular.weights(count: 3, as: Double.self) == [1, 1, 1])
            let hamming = Signal<Double>.Window.hamming.weights(count: 8, as: Double.self)
            #expect(hamming == hamming.reversed())
        }

        @Test
        func `A sine on a bin reads its amplitude in decibels there, whatever the window`() throws {
            let tone = try Self.sine(1_000, amplitude: 0.5, count: 9_600)
            for window in [Signal<Double>.Window.rectangular, .hann, .hamming, .blackman] {
                let spectrum = try tone.spectrum(at: 4_800, count: 4_800, window: window)
                #expect(spectrum.levels.count == 2_401)
                #expect(spectrum.frequency(of: 100) == 1_000)
                #expect(Swift.abs(spectrum.levels[100].value - 20 * Double.math.log10(0.5)) < 0.01, "\(window)")
            }
        }

        @Test
        func `The strongest peaks of two sines are the two, the louder first, each at its frequency and level`() throws {
            let rate = try Rate(Integer(48_000))
            let pair = try Signal<Double>(rate: rate, channels: 1, count: 19_200) { tick, _ in
                let seconds = Double(Int(bitPattern: tick)) / 48_000
                return 0.25 * Double.sin(2 * Double.pi * 1_003 * seconds) + 0.5 * Double.sin(2 * Double.pi * 2_517 * seconds)
            }
            let spectrum = try pair.spectrum(at: 9_600, count: 9_600, window: .hann)
            let peaks = spectrum.peaks(strongest: 2)
            #expect(peaks.count == 2)
            #expect(Swift.abs(peaks[0].frequency - 2_517) < 1 && Swift.abs(peaks[0].level.value - 20 * Double.math.log10(0.5)) < 0.5)
            #expect(Swift.abs(peaks[1].frequency - 1_003) < 1 && Swift.abs(peaks[1].level.value - 20 * Double.math.log10(0.25)) < 0.5)
            #expect(spectrum.peaks(strongest: 5, above: Signal<Double>.Decibel(-9)).count == 1, "the floor leaves the louder alone")
            #expect(spectrum.peaks(strongest: 0).isEmpty)
        }

        @Test
        func `Silence reads minus 180 decibels`() throws {
            let silence = try Signal<Double>(rate: Rate(Integer(48_000)), channels: 2, count: 1_024, repeating: 0)
            let spectrum = try silence.spectrum(at: 512, count: 1_024, window: .hann)
            #expect(spectrum.levels.allSatisfy { Swift.abs($0.value + 180) < 1e-9 })
        }

        @Test
        func `A frame past the edges is the signal padded with silence`() throws {
            let tone = try Self.sine(440, amplitude: 1, count: 3_000)
            let padded = try tone.padded(before: 1_024, after: 1_024, with: 0)
            let edge = try tone.spectrum(at: 0, count: 2_048, window: .hann)
            let inside = try padded.spectrum(at: 1_024, count: 2_048, window: .hann)
            #expect(edge.levels == inside.levels)
        }

        @Test
        func `A spectrogram takes a frame every hop up to but not at the end`() throws {
            let tone = try Self.sine(440, amplitude: 1, count: 4_800)
            let gram = try tone.spectrogram(from: 100, to: 1_060, hop: 480, count: 1_024, window: .hann)
            #expect(gram.centres == [100, 580])
            #expect(gram.frames[1] == (try tone.spectrum(at: 580, count: 1_024, window: .hann)))
        }

        @Test
        func `No ticks and no hop fail`() throws {
            let tone = try Self.sine(440, amplitude: 1, count: 100)
            #expect(throws: Signal<Double>.Error.count) { try tone.spectrum(at: 0, count: 0, window: .hann) }
            #expect(throws: Signal<Double>.Error.count) {
                try tone.spectrogram(from: 0, to: 50, hop: 0, count: 16, window: .hann)
            }
        }

        @Test
        func `Chroma reads every pitch at its own frequency, closer together than the bins`() throws {
            let rate = try Rate(Integer(48_000))
            let pitch = Pitch(.d, octave: 3)
            let tone = try Signal<Double>.tone(
                [Signal<Double>.Partial(frequency: pitch.frequency().underlying, amplitude: 0.5, decay: .infinity)],
                attack: 0,
                rate: rate,
                count: 48_000
            )
            #expect(tone.chroma(octaves: 3...5, window: 4_096, hop: 4_096).strongest(1) == [.d])
        }
    }
}

extension `Signal Tests` {
    @Suite
    struct `Partials and decay` {

        static func tick(_ seconds: Double) -> Ordinal { Ordinal(UInt((seconds * 48_000).rounded(.down))) }

        static let fundamental = 65.4
        static let stiffness = 2e-4
        static let wanted: [(frequency: Double, slope: Double)] = (1...60).map { n in
            let frequency = Double(n) * fundamental * (1 + stiffness * Double(n * n)).squareRoot()
            return (frequency, -3 - 0.02 * frequency)
        }.filter { $0.frequency <= 2_500 }

        static func note() throws -> Signal<Double> {
            let partials = wanted.enumerated().map { index, partial in
                Signal<Double>.Partial(
                    frequency: partial.frequency,
                    amplitude: Double.math.pow(10, -1.5 * Double(index + 1) / 20),
                    decay: -20 / (partial.slope * Double.math.log(10)),
                    onset: 0.1
                )
            }
            return try Signal<Double>.tone(partials, attack: 0, rate: try Rate(Integer(48_000)), count: 72_000)
        }

        static func early(_ signal: Signal<Double>) throws -> Signal<Double>.Spectrum {
            try signal.spectrogram(from: tick(0.13), to: tick(0.30), hop: 480, count: 4_096, window: .hann).mean!
        }

        static func late(_ signal: Signal<Double>) throws -> Signal<Double>.Spectrogram {
            try signal.spectrogram(from: tick(0.18), to: tick(1.0), hop: 480, count: 4_096, window: .hann)
        }

        @Test
        func `The partials of a stiff string are found on its stretched series, with their decay`() throws {
            let series = try Self.early(try Self.note()).series(fundamental: Self.fundamental, through: 2_500)
            #expect(series.frequencies.count >= Self.wanted.dropLast().count)
            let found = zip(series.frequencies, Self.wanted)
            let frequencyError = found.map { Swift.abs($0 - $1.frequency) }.max()!
            #expect(frequencyError < 6)
            #expect(Swift.abs(series.inharmonicity - Self.stiffness) < 0.1 * Self.stiffness)
            #expect(Swift.abs(series.fundamental - Self.fundamental) < 0.5)
            let late = try Self.late(try Self.note())
            let slopeErrors = found.map { Swift.abs(late.slope(of: [$0])! - $1.slope) }.sorted()
            #expect(slopeErrors[slopeErrors.count / 2] < 0.5)
            #expect(slopeErrors.last! < 2)
        }

        @Test
        func `A band's partials together die away at their own pace`() throws {
            let series = try Self.early(try Self.note()).series(fundamental: Self.fundamental, through: 2_500)
            let late = try Self.late(try Self.note())
            let fundamental = late.slope(of: [series.frequencies[0]])!
            #expect(Swift.abs(fundamental - Self.wanted[0].slope) < 0.3)
            let high = series.frequencies.dropFirst().filter { $0 >= 1_000 && $0 < 2_500 }
            let slope = late.slope(of: Array(high))!
            #expect(slope > -3 - 0.02 * 2_500 - 1 && slope < -3 - 0.02 * 1_000 + 1)
            #expect(late.level(of: Array(high))! < late.level(of: [series.frequencies[0]])!)
        }

        @Test
        func `A note with no fundamental and a missing third partial still finds its partials near their places`() throws {
            let weak = try Signal<Double>.tone(
                [2, 4, 5, 6].map { Signal<Double>.Partial(frequency: Double($0) * 41.2, amplitude: 1, decay: .infinity) },
                attack: 0,
                rate: try Rate(Integer(48_000)),
                count: 72_000
            )
            let series = try Self.early(weak).series(fundamental: 41.2, through: 2_500)
            #expect(Swift.abs(series.frequencies[1] - 82.4) < 6)
            #expect(Swift.abs(series.frequencies[2] - 123.6) < 6)
            #expect(Swift.abs(series.frequencies[5] - 247.2) < 6)
        }

        @Test
        func `A fitted series puts partial n at n f0 √(1 + B n²)`() {
            let series = Signal<Double>.Spectrum.Series(frequencies: [], clear: [], fundamental: 100, inharmonicity: 0.01)
            #expect(Swift.abs(series.frequency(of: 3) - 300 * (1.09 as Double).squareRoot()) < 1e-12)
        }
    }
}
