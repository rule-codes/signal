import Numeric
import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct `Fundamental` {
        static func tone(_ partials: [Signal<Double>.Partial], seconds: Double = 0.5) throws -> Signal<Double> {
            try Signal<Double>.tone(partials, attack: 0, rate: try Rate(Integer(48_000)), count: Cardinal(UInt(seconds * 48_000)))
        }

        static func cents(_ measured: Double?, from wanted: Double) -> Double {
            guard let measured else { return .infinity }
            return 1_200 * Double.math.log(measured / wanted) / Double.math.log(2)
        }

        @Test
        func `A sine repeats at its own frequency, found from a guess three percent off`() throws {
            let sine = try Self.tone([.init(frequency: 123.4, amplitude: 0.5, decay: .infinity)])
            #expect(Swift.abs(Self.cents(sine.fundamental(near: 123.4 * 1.03), from: 123.4)) < 1)
        }

        @Test
        func `A tone without its fundamental still repeats at it`() throws {
            let partials = (2...5).map { n in
                Signal<Double>.Partial(frequency: 55 * Double(n), amplitude: 1 / Double(n), decay: .infinity)
            }
            let tone = try Self.tone(partials)
            #expect(Swift.abs(Self.cents(tone.fundamental(near: 55 * 0.97), from: 55)) < 0.1)
        }

        @Test
        func `A dying tone keeps its frequency`() throws {
            let dying = try Self.tone([.init(frequency: 100, amplitude: 1, decay: 0.1)])
            #expect(Swift.abs(Self.cents(dying.fundamental(near: 102), from: 100)) < 0.1)
        }

        @Test
        func `Two channels are heard together`() throws {
            let rate = try Rate(Integer(48_000))
            let both = try Signal<Double>(rate: rate, channels: 2, count: 24_000) { tick, channel in
                let time = Double(Int(bitPattern: tick)) / 48_000
                return Int(bitPattern: channel) == 0 ? Double.sin(2 * Double.pi * 110 * time) : 0
            }
            #expect(Swift.abs(Self.cents(both.fundamental(near: 110), from: 110)) < 1)
        }

        @Test
        func `Too short a signal, or a guess or a range that cannot be searched, gives nothing`() throws {
            let short = try Self.tone([.init(frequency: 55, amplitude: 1, decay: .infinity)], seconds: 0.01)
            #expect(short.fundamental(near: 55) == nil)
            let sine = try Self.tone([.init(frequency: 123.4, amplitude: 0.5, decay: .infinity)])
            #expect(sine.fundamental(near: 0) == nil)
            #expect(sine.fundamental(near: 123.4, within: 0) == nil)
            #expect(sine.fundamental(near: 123.4, within: 1) == nil)
            #expect(sine.fundamental(near: 30_000) == nil)
        }
    }
}
