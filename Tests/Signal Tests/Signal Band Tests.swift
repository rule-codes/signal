import Foundation
import Rational
import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct Band {
        /// A second of a sine of `frequency` cycles a second at `amplitude`, at 48000 ticks a second.
        static func tone(_ frequency: Double, _ amplitude: Double) throws -> Signal<Double> {
            let ticks = (0..<48000).map { amplitude * sin(2 * Double.pi * frequency * Double($0) / 48000) }
            return try Signal(rate: Rate(Integer(48000)), channels: [ticks])
        }

        @Test
        func `A tone ten times as strong in the band lies twenty decibels over the other`() throws {
            let levels = try Self.tone(1000, 0.5).level(over: Self.tone(1000, 0.05), from: 300, to: 3400, every: 4800)
            #expect(levels.count == 10)
            let last = try #require(levels[9])
            #expect(abs(last.value - 20) < 0.01)
        }

        @Test
        func `What the other holds outside the band counts for less`() throws {
            let voice = try Self.tone(1000, 0.5)
            let inside = try #require(voice.level(over: Self.tone(1000, 0.5), from: 300, to: 3400, every: 4800)[9])
            let below = try #require(voice.level(over: Self.tone(50, 0.5), from: 300, to: 3400, every: 4800)[9])
            #expect(abs(inside.value) < 0.01)
            #expect(below.value > 20)
        }

        @Test
        func `A stretch where one of the two is silent has no level`() throws {
            let silence = try Signal<Double>(rate: Rate(Integer(48000)), channels: [[Double](repeating: 0, count: 48000)])
            let levels = try Self.tone(1000, 0.5).level(over: silence, from: 300, to: 3400, every: 4800)
            #expect(levels.allSatisfy { $0 == nil })
        }
    }
}
