import Numeric
import Pitch
import Rational
import Signal
import Testing

extension `Signal Tests` {
    struct Seeded: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9e37_79b9_7f4a_7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
            z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
            return z ^ (z >> 31)
        }
    }

    static func constant(_ value: Double, count: Int, rate: Int = 1_000) throws(Signal<Double>.Error) -> Signal<Double> {
        let hertz: Rate
        do throws(Rate.Error) {
            hertz = try Rate(Integer(rate))
        } catch {
            preconditionFailure("a positive number of ticks a second is a rate")
        }
        return try Signal(rate: hertz, channels: [[Double](repeating: value, count: count)])
    }

    @Suite
    struct `Noise and tones` {
        @Test
        func `Noise from the same seed is the same noise, and lies from -1 up to but not at 1`() throws {
            let rate = try Rate(Integer(48_000))
            var first = Seeded(state: 7)
            var second = Seeded(state: 7)
            let one = try Signal<Float>.noise(rate: rate, channels: 2, count: 4_800, using: &first)
            let other = try Signal<Float>.noise(rate: rate, channels: 2, count: 4_800, using: &second)
            #expect(one == other)
            #expect(one.samples.allSatisfy { $0 >= -1 && $0 < 1 })
            #expect(one.channels == 2 && one.count == 4_800)
            #expect(try one.channel(0) != one.channel(1))
            var third = Seeded(state: 8)
            #expect(try Signal<Float>.noise(rate: rate, channels: 2, count: 4_800, using: &third) != one)
            #expect(throws: Signal<Float>.Error.channels) { try Signal<Float>.noise(rate: rate, channels: 0, count: 1, using: &first) }
        }

        @Test
        func `Noise is centred: its mean is near zero and its root mean square near one over root three`() throws {
            var generator = Seeded(state: 1)
            let noise = try Signal<Double>.noise(rate: try Rate(Integer(48_000)), channels: 1, count: 48_000, using: &generator)
            #expect(abs(noise.samples.reduce(0, +) / 48_000) < 0.01)
            #expect(abs(noise.rootMeanSquare - 1 / 3.0.squareRoot()) < 0.01)
        }

        @Test
        func `A tone of one partial that never decays, struck whole, is the sine`() throws {
            let rate = try Rate(Integer(8_000))
            let tone = try Signal<Double>.tone([.init(frequency: 440, amplitude: 0.5, decay: .infinity)], attack: 0, rate: rate, count: 800)
            #expect(tone.channels == 1 && tone.count == 800)
            let sine = (0..<800).map { 0.5 * Double.sin(2 * Double.pi * 440 * Double($0) / 8_000) }
            #expect(try zip(tone.channel(0), sine).allSatisfy { abs($0 - $1) < 1e-12 })
        }

        @Test
        func `A partial falls to 1 over e of its amplitude in its decay and rises over the attack`() throws {
            let rate = try Rate(Integer(1_000))
            let partial = Signal<Double>.Partial(frequency: 250, amplitude: 1, decay: 0.1)
            let tone = try Signal<Double>.tone([partial], attack: 0.004, rate: rate, count: 400)
            let samples = try tone.channel(0)
            #expect(abs(samples[1] - 0.25 * Double.exp(-0.001 / 0.1)) < 1e-12)
            #expect(abs(samples[101] - Double.exp(-0.101 / 0.1)) < 1e-12)
        }

        @Test
        func `A partial is silent before its onset and starts there as from its own start`() throws {
            let rate = try Rate(Integer(1_000))
            let late = try Signal<Double>.tone([.init(frequency: 50, amplitude: 1, decay: 0.2, onset: 0.1)], attack: 0.002, rate: rate, count: 300)
            let early = try Signal<Double>.tone([.init(frequency: 50, amplitude: 1, decay: 0.2)], attack: 0.002, rate: rate, count: 200)
            #expect(try late.channel(0).prefix(100).allSatisfy { $0 == 0 })
            #expect(try zip(late.channel(0).dropFirst(100), early.channel(0)).allSatisfy { abs($0 - $1) < 1e-9 })
        }

        @Test
        func `A glide from the partial's own frequency is no glide, and one from above crosses zero more often early on`() throws {
            let rate = try Rate(Integer(48_000))
            let plain = Signal<Double>.Partial(frequency: 100, amplitude: 1, decay: .infinity)
            var still = plain
            still.glide = .init(from: 100, within: 0.02)
            var falling = plain
            falling.glide = .init(from: 300, within: 0.02)
            let a = try Signal<Double>.tone([plain], attack: 0, rate: rate, count: 4_800)
            let b = try Signal<Double>.tone([still], attack: 0, rate: rate, count: 4_800)
            #expect(try zip(a.channel(0), b.channel(0)).allSatisfy { abs($0 - $1) < 1e-12 })
            let glide = try Signal<Double>.tone([falling], attack: 0, rate: rate, count: 48_000).channel(0)
            func crossings(_ samples: ArraySlice<Double>) -> Int {
                zip(samples, samples.dropFirst()).filter { ($0 < 0) != ($1 < 0) }.count
            }
            #expect(try crossings(glide[0..<2_400]) > crossings(a.channel(0)[0..<2_400]))
            #expect(abs(crossings(glide[24_000..<48_000]) - 100) <= 1)
        }
    }

    @Suite
    struct `Shaping and measuring` {
        @Test
        func `An envelope multiplies by the rise over the attack and the fall over the decay`() throws {
            let shaped = try `Signal Tests`.constant(2, count: 200).enveloped(
                attack: try Rational(numerator: 1, denominator: 100),
                decay: try Rational(numerator: 1, denominator: 20)
            ).channel(0)
            #expect(shaped[0] == 0)
            #expect(abs(shaped[5] - 2 * 0.5 * Double.exp(-0.005 / 0.05)) < 1e-12)
            #expect(abs(shaped[50] - 2 * Double.exp(-1)) < 1e-12)
            #expect(try `Signal Tests`.constant(2, count: 10).enveloped(attack: .zero, decay: .zero).samples.allSatisfy { $0 == 0 })
        }

        @Test
        func `An envelope with no decay rises over the attack and then holds`() throws {
            let shaped = try `Signal Tests`.constant(2, count: 200).enveloped(attack: try Rational(numerator: 1, denominator: 100)).channel(0)
            #expect(shaped[0] == 0)
            #expect(abs(shaped[5] - 1) < 1e-12)
            #expect(shaped[199] == 2)
        }

        @Test
        func `A first difference keeps a step's edge only, and summing it up gives the signal back`() throws {
            let step = try Signal<Double>(rate: try Rate(Integer(1_000)), channels: [[0, 0, 1, 1, 1, 3], [1, 1, 1, 1, 1, 1]])
            let difference = step.differenced()
            #expect(try difference.channel(0) == [0, 0, 1, 0, 0, 2])
            #expect(try difference.channel(1) == [1, 0, 0, 0, 0, 0])
            #expect(try difference.channel(0).reduce(into: [Double]()) { $0.append(($0.last ?? 0) + $1) } == step.channel(0))
        }

        @Test
        func `A fade in starts silent, a fade out ends at one step, and the middle is untouched`() throws {
            let faded = try `Signal Tests`.constant(1, count: 100).faded(in: 10, out: 20).channel(0)
            #expect(faded[0] == 0 && faded[5] == 0.5 && faded[10] == 1)
            #expect(faded[50] == 1)
            #expect(faded[99] == 1.0 / 20 && faded[90] == 0.5)
            let signal = try `Signal Tests`.constant(0.3, count: 10)
            #expect(signal.faded(in: 0, out: 0) == signal)
        }

        @Test
        func `The root mean square of a constant is its magnitude, of a full sine one over root two, of nothing zero`() throws {
            #expect(try `Signal Tests`.constant(-0.5, count: 10).rootMeanSquare == 0.5)
            let sine = try Signal<Double>.tone([.init(frequency: 10, amplitude: 1, decay: .infinity)], attack: 0, rate: try Rate(Integer(1_000)), count: 1_000)
            #expect(abs(sine.rootMeanSquare - 1 / 2.0.squareRoot()) < 1e-9)
            #expect(try `Signal Tests`.constant(1, count: 0).rootMeanSquare == 0)
        }

        @Test
        func `A signal ducked under silence is unchanged, and under a key held at full is the depth down`() throws {
            let music = try `Signal Tests`.constant(0.8, count: 2_000)
            let attack = try Rational(numerator: 3, denominator: 1_000)
            let release = try Rational(numerator: 1, denominator: 10)
            #expect(try music.ducked(under: try `Signal Tests`.constant(0, count: 2_000), depth: 6, full: 0.5, attack: attack, release: release) == music)
            let ducked = try music.ducked(under: try `Signal Tests`.constant(0.5, count: 2_000), depth: 6, full: 0.5, attack: attack, release: release)
            #expect(try abs(ducked.channel(0)[1_999] - 0.8 * Double.math.pow(10, -6.0 / 20)) < 1e-9)
            let half = try music.ducked(under: try `Signal Tests`.constant(0.25, count: 2_000), depth: 6, full: 0.5, attack: attack, release: release)
            #expect(try abs(half.channel(0)[1_999] - 0.8 * Double.math.pow(10, -3.0 / 20)) < 1e-6)
            #expect(throws: Signal<Double>.Error.count) {
                try music.ducked(under: try `Signal Tests`.constant(0.5, count: 10), depth: 6, full: 0.5, attack: attack, release: release)
            }
            #expect(throws: Signal<Double>.Error.rate) {
                try music.ducked(under: try `Signal Tests`.constant(0.5, count: 2_000, rate: 2_000), depth: 6, full: 0.5, attack: attack, release: release)
            }
        }
    }

    @Suite
    struct `Laying and looping` {
        @Test
        func `A loop repeats the signal from its start and is cut at its length`() throws {
            let signal = try Signal<Double>(rate: try Rate(Integer(1_000)), channels: [[1, 2, 3], [4, 5, 6]])
            let looped = try signal.looped(to: 7)
            #expect(try looped.channel(0) == [1, 2, 3, 1, 2, 3, 1])
            #expect(try looped.channel(1) == [4, 5, 6, 4, 5, 6, 4])
            #expect(try signal.looped(to: 2).channel(0) == [1, 2])
            #expect(try signal.looped(to: 0).isEmpty)
            #expect(throws: Signal<Double>.Error.count) { try signal.cropped(from: 0, count: 0).looped(to: 1) }
        }

        @Test
        func `Mixing starting at an instant is mixing at the tick that holds it`() throws {
            let rate = try Rate(Integer(1_000))
            let bed = try `Signal Tests`.constant(0, count: 10)
            let cue = try `Signal Tests`.constant(1, count: 3)
            let instant = try Rational(numerator: 37, denominator: 10_000)
            #expect(try bed.mixed(with: cue, starting: instant) == bed.mixed(with: cue, at: Ordinal(UInt(3))))
            #expect(rate.index(at: instant) == 3)
        }

        @Test
        func `Mixing starting at an instant before zero leaves out the part of the signal before zero`() throws {
            let bed = try `Signal Tests`.constant(0, count: 10)
            let cue = try Signal<Double>(rate: try Rate(Integer(1_000)), channels: [[1, 2, 3, 4]])
            let early = try bed.mixed(with: cue, starting: try Rational(numerator: -2, denominator: 1_000))
            #expect(try early.channel(0) == [3, 4, 0, 0, 0, 0, 0, 0, 0, 0])
            let gone = try bed.mixed(with: cue, starting: try Rational(numerator: -1, denominator: 1))
            #expect(gone == bed)
        }
    }

    @Suite
    struct `Pitch classes` {
        @Test
        func `A chord's classes are the strongest of its chroma`() throws {
            let rate = try Rate(Integer(8_000))
            let chord: [Pitch.Class] = [.c, .e, .g]
            let partials = chord.map { Signal<Double>.Partial(frequency: Pitch($0, octave: 4).frequency().underlying, amplitude: 0.3, decay: .infinity) }
            let tone = try Signal<Double>.tone(partials, attack: 0, rate: rate, count: 16_000)
            let chroma = tone.chroma(octaves: 3...5, window: 4_096, hop: 2_048)
            #expect(Set(chroma.strongest(3)) == Set(chord))
            #expect(chroma.powers.count == 12)
            #expect(chroma.strongest(12).count == 12)
        }

        @Test
        func `Of two classes with the same power the lower from C comes first`() {
            let chroma = Signal<Double>.Chroma(powers: [.g: 1, .d: 1, .a: 2])
            #expect(chroma.strongest(4) == [.a, .d, .g, .c])
        }
    }
}
