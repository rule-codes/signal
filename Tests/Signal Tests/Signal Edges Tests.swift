import Numeric
import Random
import Rational
import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct Edges {
        static func flat(_ level: Double, _ count: Cardinal = 48_000, rate: Integer = 48_000) throws -> Signal<Double> {
            try Signal(rate: Rate(rate), channels: 1, count: count, repeating: level)
        }

        static func spectrum(_ levels: [Double]) throws -> Signal<Double>.Spectrum {
            try Signal<Double>.Spectrum(rate: Rate(1000), count: 100, levels: levels.map { Signal<Double>.Decibel($0) })
        }

        @Test
        func `Silence has no fundamental, no speech, no ending and no dip`() throws {
            let silence = try Self.flat(0)
            #expect(silence.fundamental(near: 100) == nil)
            #expect(silence.speaking(of: 220, from: 0, within: 1) == nil)
            #expect(silence.ending(at: .half, after: 0, held: 0..<1) == nil)
            #expect(try silence.dip(at: .half, within: Measures.seconds(50)) == nil)
        }

        @Test
        func `A level that does not rise has no onset`() throws {
            #expect(try Self.flat(0.5, 100, rate: 100).onset(near: .half, within: 1) == nil)
            #expect(try Self.flat(0.5, 1, rate: 100).onset(near: 0, within: 1) == nil)
        }

        @Test
        func `An onset is found at the first tick and at the last`() throws {
            let rate = try Rate(10)
            let first = try Signal<Double>(rate: rate, channels: 1, samples: [0, 1, 1, 1])
            let last = try Signal<Double>(rate: rate, channels: 1, samples: [0, 0, 0, 1])
            #expect(first.onset(near: 0, within: 1) == 0.1)
            #expect(last.onset(near: 0, within: 1) == 0.3)
        }

        @Test
        func `Below a loudness of nothing the bed is ducked all the way`() throws {
            let bed = try Self.flat(1, 10)
            let ducked = try bed.ducked(under: Self.flat(0, 10), depth: 20, full: 0, attack: 1, release: 1)
            #expect(ducked.samples.allSatisfy { abs($0 - 0.1) < 1e-12 })
        }

        @Test
        func `Ducking under a key that only falls follows it tick by tick over a long time`() throws {
            let samples = (0..<10_000).map { 1 - Double($0) / 10_000 }
            let key = try Signal<Double>(rate: Rate(1000), channels: 1, samples: samples)
            let ducked = try Self.flat(1, 10_000, rate: 1000).ducked(under: key, depth: 20, full: 1, attack: 0, release: 0)
            for tick in stride(from: 0, to: 10_000, by: 97) {
                #expect(abs(ducked.samples[tick] - Double.math.pow(10, -samples[tick])) < 1e-9)
            }
        }

        @Test
        func `A pitch between two bins of the shortest frame is still read, and one that no partial shows is not`() throws {
            let tone = try Measures.tone(199.2, seconds: 0.5)
            let track = try tone.intonation(of: 199.2, from: 0, to: 1, every: Measures.seconds(50))
            #expect(try abs(#require(track.median)) < 1)
            let slow = try Self.flat(0.5, 2048, rate: 1034)
            #expect(try slow.intonation(of: 8.7, from: 0, to: 2, every: 1).cents.isEmpty)
        }

        @Test
        func `A track of nothing has no median, no spread and no drift`() throws {
            let empty = Signal<Double>.Intonation(instants: [], cents: [])
            #expect(empty.median == nil && empty.spread == nil && empty.drift == nil)
            let two = Signal<Double>.Intonation(instants: [0, 1], cents: [1, 3])
            #expect(two.median == 2 && two.drift == nil)
            #expect(try abs(#require(two.spread) - 1.8) < 1e-12)
            let three = Signal<Double>.Intonation(instants: [0, 1, 2], cents: [1, 3, 7])
            #expect(three.drift == 6 && three.median == 3)
            let tone = try Measures.tone(220, seconds: 0.01)
            #expect(try tone.unrest(of: 220, from: 0, to: 1) == nil)
        }

        @Test
        func `A note that speaks after the limit does not count as spoken`() throws {
            let silence = [Double](repeating: 0, count: 9_600)
            let signal = try Signal<Double>(rate: Rate(48_000), channels: 1, samples: silence + Measures.tone(220, seconds: 0.5).samples)
            #expect(try signal.speaking(of: 220, from: 0, within: Measures.seconds(150)) == nil)
            #expect(try signal.speaking(of: 220, from: 0, within: Measures.seconds(400)) != nil)
        }

        @Test
        func `Two channels are compared by their first`() throws {
            let tone = try Measures.tone(1000, seconds: 0.5)
            let silence = try Self.flat(0, tone.count)
            let stereo = try Signal<Double>(rate: tone.rate, channels: [tone.samples, silence.samples])
            #expect(try stereo.level(over: tone, from: 300, to: 3400, every: 4800) == tone.level(over: tone, from: 300, to: 3400, every: 4800))
        }

        @Test
        func `A signal laid outside the bus, or of nothing, changes nothing`() throws {
            let rate = try Rate(10)
            let signal = try Signal<Double>(rate: rate, channels: 1, samples: [1, 2, 3])
            let nothing = try Signal<Double>(rate: rate, channels: 1, samples: [])
            func laid(_ signal: Signal<Double>, at instant: Rational, on count: Cardinal) -> [Double] {
                var bus = Signal<Double>.Bus(rate: rate, count: count)
                bus.lay(signal, at: instant, pan: .left)
                return stride(from: 0, to: bus.signal().samples.count, by: 2).map { (bus.signal().samples[$0] / Double(2).squareRoot()).rounded() }
            }
            #expect(laid(signal, at: -0.1, on: 0) == [])
            #expect(laid(nothing, at: 0.2, on: 4) == [0, 0, 0, 0])
            #expect(laid(signal, at: 0.4, on: 4) == [0, 0, 0, 0])
            #expect(laid(signal, at: -0.3, on: 4) == [0, 0, 0, 0])
            #expect(laid(signal, at: 0.3, on: 4) == [0, 0, 0, 1])
            #expect(laid(signal, at: -0.2, on: 4) == [3, 0, 0, 0])
            #expect(laid(signal, at: 0.1, on: 4) == [0, 1, 2, 3])
        }

        @Test
        func `A pitch class without power comes after each one with it`() {
            let chroma = Signal<Double>.Chroma(powers: [.b: 1, .d: 2, .g: 1])
            #expect(chroma.strongest(4) == [.d, .g, .b, .c])
            #expect(Signal<Double>.Chroma(powers: [.c: 1]).strongest(.max) == Pitch.Class.allCases)
        }

        @Test
        func `A room of no ticks is silent`() throws {
            var generator = Random.Splitmix64(seed: 1)
            #expect(try Signal<Double>.Room().tone(rate: Rate(1000), channels: 2, count: 0, using: &generator).isEmpty)
        }

        @Test
        func `Partials outside the spectrum have no power`() throws {
            let rate = try Rate(1000)
            let frame = try Self.spectrum([-10, -20, -30, -40])
            let one = Signal<Double>.Spectrogram(rate: rate, centres: [0], frames: [frame])
            #expect(one.track(of: [400]).map { $0.value.rounded() } == [-180])
            #expect(one.track(of: [-400]).map { $0.value.rounded() } == [-10])
            #expect(abs(one.track(of: [30], spread: 0, margin: 0)[0].value - -40) < 1e-9)
            #expect(abs(one.track(of: [20], spread: 0, margin: 10)[0].value - -20) < 1e-9)
            #expect(one.slope(of: [10]) == nil)
            let none = Signal<Double>.Spectrogram(rate: rate, centres: [], frames: [])
            #expect(none.level(of: [10]) == nil && none.slope(of: [10]) == nil)
        }

        @Test
        func `A peak as high as the bin after it stands on its own bin`() throws {
            let peaks = try Self.spectrum([0, 1.0.nextDown, 1, 1, 0]).peaks(strongest: 5)
            #expect(peaks.map(\.frequency) == [20])
            #expect(try Self.spectrum([5, 1, 0, 1, 5]).peaks(strongest: 5).isEmpty)
            #expect(try Self.spectrum([0, 1, 0, 2, 0]).peaks(strongest: 5, above: 2).map(\.level) == [2])
        }

        @Test
        func `Vibrato needs a window, a step, and instants apart`() throws {
            let cents = (0..<200).map { 20 * Double.math.sin(2 * Double.pi * 5 * Double($0) / 100) }
            let track = Signal<Double>.Intonation(instants: (0..<200).map { Rational(Integer($0)) * 0.01 }, cents: cents)
            #expect(track.vibrato(window: 0, every: 1).isEmpty && track.vibrato(window: 1, every: 0).isEmpty)
            let still = [Rational](repeating: 0, count: 8)
            #expect(Signal<Double>.Intonation(instants: still + [10], cents: Array(cents.prefix(9))).vibrato(window: 1, every: 5).isEmpty)
            let near = [Rational](repeating: 0, count: 4) + [Rational](repeating: try Rational(exactly: 1e-9), count: 4)
            #expect(Signal<Double>.Intonation(instants: near + [10], cents: Array(cents.prefix(9))).vibrato(window: 1, every: 5).isEmpty)
        }

        @Test
        func `Appending needs one rate`() throws {
            let signal = try Self.flat(1, 2)
            #expect(throws: Signal<Double>.Error.rate) { try signal.appending(Self.flat(1, 2, rate: 1000)) }
        }

        @Test
        func `An instant far before the start is the start`() throws {
            let tone = try Measures.tone(220, seconds: 0.2)
            let hop = try Measures.seconds(5)
            let far = try Rational(exactly: -1e300)
            #expect(try tone.intonation(of: 220, from: far, to: 1, every: hop) == tone.intonation(of: 220, from: 0, to: 1, every: hop))
        }

        @Test
        func `At a rate below a hundred a level is read tick by tick`() throws {
            let signal = try Signal<Double>(rate: Rate(10), channels: 1, samples: [1, 0, 0, 1])
            #expect(signal.silences(longerThan: 0) == [0.1..<0.3])
        }

        @Test
        func `A tone of three ticks a period still has its pitch`() throws {
            let tone = try Signal<Double>(rate: Rate(48_000), channels: 1, samples: (0..<4_800).map { Double.math.sin(2 * Double.pi * Double($0) / 3) })
            #expect(try abs(#require(tone.fundamental(near: 16_000)) - 16_000) < 800)
            #expect(tone.fundamental(near: -16_000) == nil && tone.fundamental(near: .nan) == nil)
        }

        @Test
        func `The only rise there is, is the onset`() throws {
            #expect(try Signal<Double>(rate: Rate(10), channels: 1, samples: [0, 1]).onset(near: 0, within: 1) == 0.1)
        }

        @Test
        func `A level and a dip are read as long as their windows end with the signal`() throws {
            let tone = try Self.flat(0.5, 400, rate: 400)
            func ending(at tick: Integer) throws -> Double? {
                tone.ending(at: try Rational(numerator: tick, denominator: 400), after: 0, held: 0..<0.5)?.value
            }
            #expect(try ending(at: 398) == 0 && ending(at: 399) == nil)
            #expect(try ending(at: 2) == 0 && ending(at: 1) == nil)
            let short = try Self.flat(0.5, 44, rate: 1000)
            #expect(short.dip(at: 0.022, within: 0.01)?.value == 0)
            #expect(short.dip(at: 0.021, within: 0.01) == nil && short.dip(at: 0.023, within: 0.01) == nil)
        }

        @Test
        func `A pitch is read from its first partial alone, from a low note and from one frame`() throws {
            func median(_ pitch: Double, heard: Double, ticks: Cardinal = 24_000) throws -> Double? {
                let tone = try Signal<Double>.tone([.init(frequency: heard, amplitude: 0.5, decay: .infinity)], attack: 0, rate: Rate(48_000), count: ticks)
                let track = try tone.intonation(of: pitch, from: 0, to: 1, every: 0.05)
                #expect(ticks > 1_024 || track.cents.count == (ticks < 1_024 ? 0 : 1))
                return track.median
            }
            #expect(try abs(#require(try median(20_000, heard: 20_000))) < 1)
            #expect(try abs(#require(try median(5_000, heard: 5_000 * Double.math.pow(2, 20.0 / 1200))) - 20) < 1)
            #expect(try abs(#require(try Measures.tone(55, seconds: 0.5).intonation(of: 55, from: 0, to: 1, every: 0.05).median)) < 1)
            #expect(try median(1_000, heard: 1_000, ticks: 1_024) != nil)
            #expect(try median(1_000, heard: 1_000, ticks: 1_023) == nil)
            #expect(try !Self.flat(0.5, 2048, rate: 1034).intonation(of: 9.088, from: 0, to: 2, every: 1).cents.isEmpty)
        }

        @Test
        func `Only a level above the middle one less the range is given`() throws {
            let tone = try Measures.tone(1000, seconds: 0.5)
            let levels = try tone.level(over: tone, from: 300, to: 3400, every: 4800, within: 0)
            let given = levels.compactMap(\.self)
            #expect(levels.count == 5 && given.count == 2 && given.allSatisfy { $0.value == 0 })
        }

        @Test
        func `A series runs through its top, and says which partials stand clear`() throws {
            func series(_ peaks: [Int], through top: Double) throws -> Signal<Double>.Spectrum.Series {
                try Signal<Double>.Spectrum(
                    rate: Rate(1000),
                    count: 1000,
                    levels: (0..<500).map { peaks.contains($0) ? 0 : peaks.contains($0 - 1) || peaks.contains($0 + 1) ? -20 : -60 }
                ).series(fundamental: 100, through: top)
            }
            let flat = try series([], through: 300)
            #expect(flat.frequencies == [100, 200, 300] && flat.clear == [false, false, false])
            #expect(flat.fundamental == 100 && flat.inharmonicity == 0)
            let two = try series([100, 201], through: 310)
            #expect(two.clear == [true, true, false] && two.frequencies.prefix(2) == [100, 201])
            #expect(two.inharmonicity > 0)
            let one = try series([100], through: 300)
            #expect(one.clear == [true, false, false] && one.inharmonicity == 0)
        }

        @Test
        func `Each window of vibrato is read from its own instants`() throws {
            let cents = (0..<200).map { ($0 < 100 ? 30 : 10) * Double.math.sin(2 * Double.pi * 5 * Double($0) / 100) }
            let track = Signal<Double>.Intonation(instants: (0..<200).map { Rational(Integer($0)) * 0.01 }, cents: cents)
            let depths = track.vibrato(window: 0.9, every: 1).map(\.depth)
            #expect(depths.count == 2 && abs(depths[0] - 30) < 1 && abs(depths[1] - 10) < 1)
        }

        @Test
        func `A window is the same read from either end`() {
            #expect(zip(Signal<Double>.Window.hann.weights(count: 5) as [Double], [0, 0.5, 1, 0.5, 0]).allSatisfy { abs($0 - $1) < 1e-12 })
            for count in 0..<9 as Range<UInt> {
                let weights: [Double] = Signal<Double>.Window.blackman.weights(count: Cardinal(count))
                #expect(weights.count == Int(count) && weights == weights.reversed())
            }
        }

        @Test
        func `A period of silence before the first slip has no share`() throws {
            let samples = (0..<2_000).map { tick in tick < 600 || tick % 200 >= 16 ? 0.0 : tick.isMultiple(of: 2) ? 0.5 : -0.5 }
            let slips = try Signal<Double>(rate: Rate(48_000), channels: 1, samples: samples).slips(of: 240, from: 0, to: 1)
            #expect(slips.periods == 10 && slips.shares.count == 7)
            #expect(slips.shares.allSatisfy { $0 > 0.9 && $0 <= 1 })
        }
    }
}
