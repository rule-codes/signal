import Rational
import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct Levels {
        /// A second of a full-scale square, a second and a half of silence, then half a second of the square, at 1000
        /// ticks a second on two channels.
        static func sound() throws -> Signal<Float> {
            let ticks = [Float](repeating: 0.5, count: 1000) + [Float](repeating: 0, count: 1500) + [Float](repeating: -0.5, count: 500)
            return try Signal(rate: Rate(Integer(1000)), channels: [ticks, ticks])
        }

        @Test
        func `A quiet stretch longer than the least is a silence, in whole windows`() throws {
            let silences = try Self.sound().silences(longerThan: .half)
            #expect(silences == [Rational(1)..<(try Rational(numerator: 5, denominator: 2))])
        }

        @Test
        func `A silence no longer than the least is not one`() throws {
            #expect(try Self.sound().silences(longerThan: Rational(2)).isEmpty)
        }

        @Test
        func `A level above the signal makes all of it one silence`() throws {
            #expect(try Self.sound().silences(below: 0, longerThan: .half) == [Rational.zero..<Rational(3)])
        }

        @Test
        func `Levels every hop are the root mean square of each stretch, at the rate over the hop`() throws {
            let levels = try Self.sound().levels(every: 10)
            #expect(levels.channels == 1 && levels.count == 300)
            #expect(levels.rate == (try Rate(Integer(100))))
            #expect(abs(levels.channel(0)[0] - 0.5) < 1e-6 && levels.channel(0)[150] == 0)
        }

        @Test
        func `An onset is the instant where the level rises most near the instant asked`() throws {
            let rate = try Rate(Integer(48_000))
            let step = try Signal<Double>(rate: rate, channels: [(0..<48_000).map { $0 < 24_480 ? 0.0 : 0.5 }])
            let levels = step.levels(every: 480)
            let reach = try Rational(numerator: 1, denominator: 10)
            #expect(levels.onset(near: .half, within: reach) == (try Rational(numerator: 51, denominator: 100)))
            #expect(levels.onset(near: try Rational(numerator: 9, denominator: 10), within: reach) == nil)
        }

        @Test
        func `A gain of a level in decibels is ten to the twentieth of it, and gives that level back`() {
            #expect(Signal<Double>.Gain(decibel: 0) == .unity)
            #expect(abs(Signal<Double>.Gain(decibel: -6).value - 0.501187) < 1e-6)
            #expect(abs(Signal<Double>.Gain(0.25).decibel.value - -12.0412) < 1e-4)
            #expect(Signal<Double>.Gain(0.5) * 0.5 == 0.25)
        }
    }
}
