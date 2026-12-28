import Numeric
import Random
import Rational
import Signal
import Standard_Library_Extensions_Test_Support
import Testing

extension `Signal Tests` {
    @Suite
    struct Limits {
        static let beyond = Cardinal(UInt(Int.max) + 1)

        static func ramp(_ count: Int = 100, rate: Integer = 1000) throws -> Signal<Double> {
            try Signal(rate: Rate(rate), channels: 1, samples: (0..<count).map { Double($0 % 10) / 10 })
        }

        static func far() throws -> Rational { try Rational(exactly: 1e300) }

        @Test
        func `A channel or a tick outside the signal is refused, to read and to write`() throws {
            var signal = try Signal(rate: Rate(1000), channels: 2, samples: [1, 2, 3, 4])
            #expect(try signal.channel(1) == [2, 4])
            #expect(throws: Signal<Int>.Error.bounds) { try signal.channel(2) }
            #expect(throws: Signal<Int>.Error.bounds) { try signal[tick: 2, channel: 0] }
            #expect(throws: Signal<Int>.Error.bounds) { try signal[tick: 0, channel: 2] }
            #expect(throws: Signal<Int>.Error.bounds) { try signal.set(9, tick: 2, channel: 0) }
            #expect(throws: Signal<Int>.Error.bounds) { try signal.set(9, tick: 0, channel: 2) }
            #expect(signal.samples == [1, 2, 3, 4])
        }

        @Test
        func `A count no array can hold is refused`() throws {
            let rate = try Rate(1000)
            var generator = Random.Splitmix64(seed: 1)
            #expect(throws: Signal<Int>.Error.count) { try Signal(rate: rate, channels: 1, count: Self.beyond, repeating: 0) }
            #expect(throws: Signal<Int>.Error.count) { try Signal(rate: rate, channels: 3, count: Cardinal(UInt(Int.max) / 2), repeating: 0) }
            #expect(throws: Signal<Int>.Error.count) { try Signal(rate: rate, channels: 1, count: Self.beyond) { _, _ in 0 } }
            #expect(throws: Signal<Int>.Error.channels) { try Signal(rate: rate, channels: Self.beyond, count: 1, repeating: 0) }
            #expect(throws: Signal<Double>.Error.count) { try Signal<Double>.tone([], attack: 0, rate: rate, count: Self.beyond) }
            #expect(throws: Signal<Double>.Error.count) {
                try Signal<Double>.noise(rate: rate, channels: 1, count: Self.beyond, using: &generator)
            }
            #expect(throws: Signal<Double>.Error.count) { try Self.ramp().octaves(from: 100, count: Self.beyond) }
        }

        @Test
        func `Growing a signal past what an array can hold is refused`() throws {
            let stereo = try Signal(rate: Rate(1000), channels: 2, samples: [1, 2])
            let most = Cardinal(UInt(Int.max))
            #expect(throws: Signal<Int>.Error.count) { try stereo.padded(before: Self.beyond, with: 0) }
            #expect(throws: Signal<Int>.Error.count) { try stereo.padded(after: Self.beyond, with: 0) }
            #expect(throws: Signal<Int>.Error.count) { try stereo.padded(before: most, after: most, with: 0) }
            #expect(throws: Signal<Int>.Error.count) { try stereo.padded(after: most, with: 0) }
            #expect(throws: Signal<Int>.Error.count) { try stereo.padded(after: Cardinal(UInt(Int.max) / 2), with: 0) }
            #expect(throws: Signal<Int>.Error.count) { try stereo.mixed(with: stereo, at: Ordinal(UInt(Int.max) + 1)) }
            #expect(throws: Signal<Int>.Error.count) { try stereo.mixed(with: stereo, at: Ordinal(UInt(Int.max))) }
            #expect(throws: Signal<Int>.Error.count) { try stereo.mixed(with: stereo, at: Ordinal(UInt(Int.max) / 2)) }
            #expect(throws: Signal<Int>.Error.count) { try stereo.looped(to: most) }
            #expect(throws: Signal<Int>.Error.bounds) { try stereo.fitted(to: Self.beyond) }
            #expect(throws: Signal<Int>.Error.bounds) { try stereo.cropped(from: Ordinal(UInt(Int.max) + 1), count: 0) }
        }

        @Test
        func `A signal mixed in from the farthest instant before the start is over before it`() throws {
            let signal = try Self.ramp(rate: 1)
            #expect(try signal.mixed(with: signal, starting: Rational(Integer(Int.min))) == signal)
            #expect(try signal.mixed(with: signal, starting: Rational(-100)) == signal)
            #expect(try signal.mixed(with: signal, starting: Rational(-99)).samples.first == 0.9)
            #expect(throws: Signal<Double>.Error.count) { try signal.mixed(with: signal, starting: Self.far()) }
        }

        @Test
        func `A delay as long as the signal or longer gives back none of it`() throws {
            let signal = try Self.ramp()
            let silence = [Double](repeating: 0, count: 100)
            #expect(signal.combed(delay: 99, feedback: 0.5, damping: 0).samples == silence.dropLast() + [signal.samples[0]])
            for delay in [100, 101, Self.beyond, .max] as [Cardinal] {
                #expect(signal.combed(delay: delay, feedback: 0.5, damping: 0).samples == silence)
                #expect(signal.dispersed(delay: delay, gain: 0.5).samples == signal.samples.map { -0.5 * $0 })
            }
        }

        @Test
        func `A limiter that looks ahead past the end holds the lowest gain throughout`() throws {
            let signal = try Self.ramp()
            let peaks = signal.samples
            let whole = try signal.limited(below: 0.45, peaks: peaks, ahead: 100, release: .half)
            #expect(try signal.limited(below: 0.45, peaks: peaks, ahead: Cardinal(UInt(Int.max)), release: .half) == whole)
            #expect(try signal.limited(below: 0.45, peaks: peaks, ahead: .max, release: .half) == whole)
            #expect(whole.samples.allSatisfy { $0 <= 0.45 + 1e-12 })
        }

        @Test
        func `Ducking that looks ahead or holds without end follows the loudest of the whole key`() throws {
            let key = try Signal<Double>(rate: Rate(1000), channels: 1, samples: (0..<100).map { $0 == 50 ? 1 : 0 })
            let bed = try Signal<Double>(rate: Rate(1000), channels: 1, count: 100, repeating: 1)
            func ducked(ahead: Rational, hold: Rational) throws -> Signal<Double> {
                try bed.ducked(under: key, depth: 20, full: 1, attack: 0, release: 0, ahead: ahead, hold: hold)
            }
            let all = try ducked(ahead: Self.far(), hold: Self.far())
            #expect(all.samples.allSatisfy { abs($0 - 0.1) < 1e-12 })
            #expect(try ducked(ahead: 1, hold: 1) == all)
            let only = try ducked(ahead: 0, hold: 0)
            #expect(only.samples.indices.allSatisfy { abs(only.samples[$0] - ($0 == 50 ? 0.1 : 1)) < 1e-12 })
        }

        @Test
        func `A fade longer than can be counted has hardly begun`() throws {
            let signal = try Signal<Double>(rate: Rate(1000), channels: 1, count: 10, repeating: 1)
            #expect(signal.faded(in: .max, out: 0).samples.allSatisfy { $0 < 1e-17 })
            #expect(signal.faded(in: 0, out: .max).samples.allSatisfy { $0 < 1e-17 })
        }

        @Test
        func `Levels over stretches longer than the signal are one level`() throws {
            let signal = try Self.ramp()
            let level = signal.rootMeanSquare
            for hop in [100, 101, Self.beyond, .max] as [Cardinal] {
                #expect(try signal.levels(every: hop).samples.map { abs($0 - level) < 1e-12 } == [true])
            }
            #expect(throws: Signal<Double>.Error.count) { try signal.levels(every: 0) }
        }

        @Test
        func `Two signals at two rates have no level over each other`() throws {
            let (one, other) = (try Self.ramp(), try Self.ramp(rate: 2000))
            #expect(throws: Signal<Double>.Error.rate) { try one.level(over: other, from: 10, to: 100, every: 10) }
            #expect(throws: Signal<Double>.Error.count) { try one.level(over: one, from: 10, to: 100, every: 0) }
        }

        @Test
        func `Power over a hop past the end is that of the first window alone`() throws {
            let signal = try Self.ramp()
            let first = try signal.cropped(from: 0, count: 20).power(at: 100, window: 20, hop: 20)
            #expect(first > 0)
            #expect(signal.power(at: 100, window: 20, hop: Cardinal(UInt(Int.max))) == first)
            #expect(signal.power(at: 100, window: 20, hop: .max) == first)
            #expect(signal.power(at: 100, window: 101, hop: 1) == 0)
            #expect(signal.power(at: 100, window: .max, hop: 1) == 0)
            #expect(signal.power(at: 100, window: 0, hop: 1) == 0)
            #expect(signal.power(at: 100, window: 100, hop: 1) == signal.power(at: 100, window: 100, hop: 9))
            #expect(signal.power(at: 100, window: 100, hop: 1) > 0)
        }

        @Test
        func `A spectrum past the end is silent, and one at an instant no array holds is refused`() throws {
            let signal = try Self.ramp()
            #expect(try signal.spectrum(at: 0, count: 16, window: .hann).levels.count == 9)
            let past = try signal.spectrum(at: Ordinal(UInt(Int.max)), count: 16, window: .hann)
            #expect(past.levels.count == 9 && past.levels.allSatisfy { $0.value < -179 })
            #expect(throws: Signal<Double>.Error.bounds) { try signal.spectrum(at: Ordinal(UInt.max), count: 16, window: .hann) }
            #expect(throws: Signal<Double>.Error.bounds) {
                try signal.spectrogram(from: Ordinal(UInt.max), to: 5, hop: 1, count: 16, window: .hann)
            }
            #expect(throws: Signal<Double>.Error.bounds) {
                try signal.spectrogram(from: 0, to: Ordinal(UInt.max), hop: 1, count: 16, window: .hann)
            }
            #expect(throws: Signal<Double>.Error.count) { try signal.spectrogram(from: 0, to: 5, hop: 0, count: 16, window: .hann) }
            #expect(throws: Signal<Double>.Error.count) { try signal.spectrogram(from: 0, to: 5, hop: 1, count: 0, window: .hann) }
            #expect(try signal.spectrogram(from: 0, to: 5, hop: .max, count: 16, window: .hann).centres == [0])
        }

        @Test
        func `Octaves no number holds add nothing to a chroma`() throws {
            let signal = try Self.ramp()
            let highest = signal.chroma(octaves: Int.max...Int.max, window: 50, hop: 50)
            #expect(highest.powers.count == 12)
            #expect(signal.chroma(octaves: 1...2, window: 50, hop: 50).powers[.a]?.isFinite == true)
        }

        @Test
        func `Measures at instants and pitches without bound have an answer or are refused`() throws {
            let tone = try Measures.tone(220, seconds: 0.5)
            let far = try Self.far()
            let hop = try Measures.seconds(5)
            #expect(try tone.intonation(of: 220, from: 0, to: far, every: hop) == tone.intonation(of: 220, from: 0, to: 1, every: hop))
            #expect(try tone.intonation(of: 220, from: 0, to: far, every: far).cents.count == 1)
            #expect(try tone.intonation(of: 1e-300, from: 0, to: 1, every: hop).cents.isEmpty)
            #expect(throws: Signal<Double>.Error.count) { try tone.intonation(of: 220, from: 0, to: 1, every: 0) }
            #expect(throws: Signal<Double>.Error.rate) { try tone.intonation(of: 0, from: 0, to: 1, every: hop) }
            #expect(throws: Signal<Double>.Error.rate) { try tone.intonation(of: 23_501, from: 0, to: 1, every: hop) }
            #expect(tone.ending(at: far, after: 0, held: 0..<1) == nil)
            #expect(tone.speaking(of: 0, from: 0, within: 1) == nil)
            #expect(tone.speaking(of: 220, from: 0, within: far, periods: .max) == nil)
            #expect(tone.dip(at: .half, within: far) == nil)
            #expect(try tone.octaves(from: .leastNonzeroMagnitude, count: 3).count == 3)
        }

        @Test
        func `Slips are counted for a pitch the rate can hold, and none fit in a period past the end`() throws {
            let tone = try Measures.tone(220, seconds: 0.1)
            #expect(try tone.slips(of: 1e-300, from: 0, to: 1).periods == 0)
            #expect(throws: Signal<Double>.Error.rate) { try tone.slips(of: 0, from: 0, to: 1) }
            #expect(throws: Signal<Double>.Error.rate) { try tone.slips(of: .infinity, from: 0, to: 1) }
            #expect(throws: Signal<Double>.Error.rate) { try tone.slips(of: 24_001, from: 0, to: 1) }
            #expect(try tone.slips(of: 24_000, from: 0, to: 1).periods == 2_400)
            #expect(throws: Signal<Double>.Error.rate) { try Self.ramp(rate: 20_000).slips(of: 220, from: 0, to: 1) }
        }

        @Test
        func `A rate too high for a window of ten milliseconds still measures`() throws {
            let signal = try Self.ramp(rate: 1_000_000_000_000_000_000_000_000_000_000)
            #expect(signal.ending(at: 0, after: 0, held: 0..<1) == nil)
            #expect(signal.dip(at: 0, within: 1) == nil)
            #expect(signal.silences(below: 0, longerThan: 0) == [0..<signal.duration])
        }

        @Test
        func `The mean of frames of different lengths does not exist`() throws {
            let rate = try Rate(1000)
            let long = Signal<Double>.Spectrum(rate: rate, count: 4, levels: [-10, -20, -30])
            let short = Signal<Double>.Spectrum(rate: rate, count: 2, levels: [-20, -40])
            #expect(Signal<Double>.Spectrogram(rate: rate, centres: [0, 1], frames: [long, short]).mean == nil)
            #expect(Signal<Double>.Spectrogram(rate: rate, centres: [], frames: []).mean == nil)
            #expect(Signal<Double>.Spectrogram(rate: rate, centres: [0, 1], frames: [short, short]).mean == short)
        }

        @Test
        func `Vibrato is read where an instant has its cents`() throws {
            let instants = (0..<200).map { Rational(Integer($0)) * 0.01 }
            let cents = (0..<200).map { 20 * Double.math.sin(2 * Double.pi * 5 * Double($0) / 100) }
            let whole = Signal<Double>.Intonation(instants: Array(instants.prefix(100)), cents: Array(cents.prefix(100)))
            let uneven = Signal<Double>.Intonation(instants: instants, cents: Array(cents.prefix(100)))
            #expect(!whole.vibrato(window: .half, every: .half).isEmpty)
            #expect(uneven.vibrato(window: .half, every: .half) == whole.vibrato(window: .half, every: .half))
        }

        @Test
        func `Asking for more than there is gives all there is`() throws {
            let powers = Dictionary(uniqueKeysWithValues: Pitch.Class.allCases.map { ($0, 1.0) })
            #expect(Signal<Double>.Chroma(powers: powers).strongest(.max) == Pitch.Class.allCases)
            #expect(Signal<Double>.Chroma(powers: powers).strongest(0).isEmpty)
            let spectrum = Signal<Double>.Spectrum(rate: try Rate(1000), count: 8, levels: [-60, -20, -60, -30, -60])
            #expect(spectrum.peaks(strongest: .max).map(\.level) == [-20, -30])
        }

        @Test
        func `At a rate with one tick in ten milliseconds a held level still has an ending`() throws {
            let held = try Signal<Double>(rate: Rate(100), channels: 1, count: 100, repeating: 0.5)
            #expect(held.ending(at: 0.5, after: 0, held: 0..<0.4)?.value == 0)
        }

        @Test
        func `A spectrum that counts no ticks has no series`() throws {
            let empty = Signal<Double>.Spectrum(rate: try Rate(1000), count: 0, levels: [])
            #expect(empty.series(fundamental: 100, through: .infinity).frequencies.isEmpty)
        }

        @Test
        func `A partial above more bins than a Float counts one by one has no power`() throws {
            let levels = [Signal<Float>.Decibel](repeating: 0, count: 16_777_219)
            let frame = Signal<Float>.Spectrum(rate: try Rate(1000), count: 33_554_436, levels: levels)
            let track = Signal<Float>.Spectrogram(rate: frame.rate, centres: [0], frames: [frame]).track(of: [1_000_000])
            #expect(track.count == 1 && track[0].value < -179)
        }

        @Test(.hang)
        func `The sum and the product of whole samples stop the program one past the largest`() async throws {
            let most = try Signal(rate: Rate(1000), channels: 1, samples: [Int.max])
            let nothing = try Signal(rate: Rate(1000), channels: 1, samples: [0])
            #expect(try most.mixed(with: nothing) == most && most.scaled(by: 1) == most)
            await #expect(processExitsWith: .failure) {
                let most = try Signal(rate: Rate(1000), channels: 1, samples: [Int.max])
                let one = try Signal(rate: Rate(1000), channels: 1, samples: [1])
                _ = try most.mixed(with: one)
            }
            await #expect(processExitsWith: .failure) {
                let half = try Signal(rate: Rate(1000), channels: 1, samples: [Int.max / 2 + 1])
                _ = half.scaled(by: 2)
            }
        }
    }
}
