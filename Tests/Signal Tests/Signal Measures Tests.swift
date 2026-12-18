import Numeric
import Rational
import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct Measures {
        static let hertz = 48_000.0

        static func tone(
            _ pitch: Double,
            seconds: Double,
            cents: (Double) -> Double = { _ in 0 },
            gain: (Double) -> Double = { _ in 1 }
        ) throws -> Signal<Double> {
            var phase = 0.0
            let count = Int(seconds * hertz)
            var samples: [Double] = []
            samples.reserveCapacity(count)
            for tick in 0..<count {
                let time = Double(tick) / hertz
                let frequency = pitch * Double.math.pow(2, cents(time) / 1200)
                let sound = (1...5).reduce(0.0) { sum, number in
                    sum + Double.math.pow(0.5, Double(number - 1)) * Double.math.sin(2 * Double.pi * Double(number) * phase)
                }
                samples.append(0.25 * gain(time) * sound)
                phase += frequency / hertz
            }
            return try Signal(rate: Rate(Integer(48_000)), channels: 1, samples: samples)
        }

        static func seconds(_ thousandths: Int) throws -> Rational {
            try Rational(numerator: Integer(thousandths), denominator: 1000)
        }

        @Test
        func `A steady tone sounds at the pitch asked, within a cent`() throws {
            let track = try Self.tone(220, seconds: 1).intonation(of: 220, from: Self.seconds(100), to: Self.seconds(900), every: Self.seconds(5))
            #expect(track.cents.count > 100)
            #expect(Swift.abs(try #require(track.median)) < 1)
            #expect(try #require(track.spread) < 1)
        }

        @Test
        func `A tone ten cents sharp reads ten cents`() throws {
            let sharp = 220 * Double.math.pow(2, 10.0 / 1200)
            let track = try Self.tone(sharp, seconds: 1).intonation(of: 220, from: Self.seconds(100), to: Self.seconds(900), every: Self.seconds(5))
            #expect(Swift.abs(try #require(track.median) - 10) < 1)
        }

        @Test
        func `Vibrato of 20 cents either way spreads the pitch by nearly 40 cents`() throws {
            let tone = try Self.tone(220, seconds: 1.2, cents: { 20 * Double.math.sin(2 * Double.pi * 5 * $0) })
            let track = try tone.intonation(of: 220, from: Self.seconds(100), to: Self.seconds(1100), every: Self.seconds(10))
            let spread = try #require(track.spread)
            #expect(spread > 34 && spread < 41)
        }

        @Test
        func `A pitch that glides up by twelve cents a second drifts by about eight over a second`() throws {
            let tone = try Self.tone(220, seconds: 1.2, cents: { 12 * $0 })
            let track = try tone.intonation(of: 220, from: Self.seconds(100), to: Self.seconds(1100), every: Self.seconds(10))
            let drift = try #require(track.drift)
            #expect(Swift.abs(drift - 12 * 1.0 * 2 / 3) < 1)
        }

        @Test
        func `A steady note is at rest, and a level that falls 6 dB moves about 5.4 dB`() throws {
            let steady = try #require(try Self.tone(220, seconds: 1).unrest(of: 220, from: Self.seconds(100), to: Self.seconds(900)))
            #expect(steady.level.value < 0.1)
            #expect(steady.pitch < 1)
            let falling = try Self.tone(220, seconds: 1.5, gain: { Double.math.pow(10, -6 * $0 / 20) })
            let unrest = try #require(try falling.unrest(of: 220, from: Self.seconds(250), to: Self.seconds(1250)))
            #expect(Swift.abs(unrest.level.value - 5.4) < 0.4)
        }

        @Test
        func `A note that falls 20 dB in 100 ms after it stops ends 20 dB down`() throws {
            let tone = try Self.tone(220, seconds: 1.5, gain: { $0 < 1 ? 1 : Double.math.pow(10, -200 * ($0 - 1) / 20) })
            let held = try Self.seconds(400)..<Self.seconds(900)
            let ending = try #require(tone.ending(at: Self.seconds(1000), after: Self.seconds(100), held: held))
            #expect(Swift.abs(ending.value + 20) < 1)
        }

        @Test
        func `A note that is noise for 200 ms speaks after about 200 ms`() throws {
            var seed: UInt64 = 1
            let noise = (0..<9600).map { _ -> Double in
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Double(seed >> 11) / Double(1 << 53) - 0.5
            }
            let note = try Self.tone(220, seconds: 0.8).samples
            let signal = try Signal(rate: Rate(Integer(48_000)), channels: 1, samples: noise + note)
            let spoken = try #require(signal.speaking(of: 220, from: .zero, within: Self.seconds(600)))
            #expect(Swift.abs(spoken.approximation(as: Double.self) - 0.2) < 0.01)
        }

        @Test
        func `A note that never settles does not speak`() throws {
            var seed: UInt64 = 7
            let noise = (0..<24_000).map { _ -> Double in
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Double(seed >> 11) / Double(1 << 53) - 0.5
            }
            let signal = try Signal(rate: Rate(Integer(48_000)), channels: 1, samples: noise)
            #expect(try signal.speaking(of: 220, from: .zero, within: Self.seconds(300)) == nil)
        }

        @Test
        func `A sine holds all its power in its own octave band`() throws {
            let samples = (0..<48_000).map { Double.math.sin(2 * Double.pi * 707 * Double($0) / Self.hertz) }
            let signal = try Signal(rate: Rate(Integer(48_000)), channels: 1, samples: samples)
            let bands = try signal.octaves(from: 125, count: 5)
            #expect(bands.count == 5)
            #expect(Swift.abs(bands[2].value) < 0.1)
            #expect(bands.enumerated().allSatisfy { $0.offset == 2 || $0.element.value < -40 })
        }

        @Test
        func `A join held at half the level for 10 ms dips about 6 dB`() throws {
            let tone = try Self.tone(220, seconds: 1, gain: { $0 >= 0.495 && $0 < 0.505 ? 0.5 : 1 })
            let dip = try #require(tone.dip(at: Self.seconds(500), within: Self.seconds(50)))
            #expect(Swift.abs(dip.value + 6) < 0.7)
            let smooth = try #require(try Self.tone(220, seconds: 1).dip(at: Self.seconds(500), within: Self.seconds(50)))
            #expect(smooth.value > -1)
        }
    }
}
