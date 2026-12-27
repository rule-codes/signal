import Rational
import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct `Envelopes and limiting` {
        static func steps(_ values: [Double]) throws -> Signal<Double> {
            try Signal(rate: try Rate(Integer(1_000)), channels: [values, values.map { -$0 / 2 }])
        }

        @Test
        func `An envelope rises to a held level within its attack and falls within its release`() throws {
            let signal = try Self.steps([Double](repeating: 1, count: 100) + [Double](repeating: 0, count: 1_000))
            let envelope = signal.followed(attack: try Rational(numerator: 5, denominator: 1_000), release: try Rational(numerator: 1, denominator: 5))
            #expect(envelope.channels == 1)
            let level = try envelope.channel(0)
            #expect(level[4] > 0.6 && level[4] < 0.7)
            #expect(level[99] > 0.999)
            #expect(abs(level[299] - 1 / 2.718281828) < 0.01)
            #expect(level.allSatisfy { $0 >= 0 && $0 <= 1 })
        }

        @Test
        func `A limiter is down before a peak arrives, keeps it under the ceiling, and recovers`() throws {
            var values = [Double](repeating: 0.5, count: 400)
            values[200] = 2
            let signal = try Self.steps(values)
            let release = try Rational(numerator: 1, denominator: 20)
            let limited = try signal.limited(below: 1, peaks: values, ahead: 5, release: release)
            let left = try limited.channel(0)
            #expect(left[200] <= 1 + 1e-12)
            #expect(left[197] < 0.5)
            #expect(left[0] == 0.5)
            #expect(abs(left[399] - 0.5) < 0.01)
            #expect(try abs(limited.channel(1)[200] / left[200] + 0.5) < 1e-12)
            #expect(throws: Signal<Double>.Error.count) { try signal.limited(below: 1, peaks: [1], ahead: 5, release: release) }
        }

        @Test
        func `A smoothing step of no time moves all the way`() throws {
            let signal = try Self.steps([0])
            #expect(signal.step(over: .zero) == 1)
            #expect(abs(signal.step(over: try Rational(numerator: 1, denominator: 1_000)) - (1 - 1 / 2.718281828459045)) < 1e-9)
        }
    }
}
