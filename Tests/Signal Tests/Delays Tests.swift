import Signal
import Testing

extension `Signal Tests` {
    @Suite struct Delays {
        static func click(_ count: Int) throws -> Signal<Double> {
            try Signal(rate: try Rate(Integer(48_000)), channels: [[1] + [Double](repeating: 0, count: count - 1)])
        }

        @Test func `A comb answers a click with echoes a delay apart, each the feedback times the last`() throws {
            let echo = try Self.click(40).combed(delay: Cardinal(UInt(10)), feedback: 0.5, damping: 0).channel(0)
            #expect(echo[10] == 1 && echo[20] == 0.5 && echo[30] == 0.25)
            #expect(echo.enumerated().allSatisfy { $0.offset % 10 == 0 || $0.element == 0 })
            #expect(echo[0] == 0)
        }

        @Test func `A damped comb's echoes are smeared and smaller`() throws {
            let plain = try Self.click(40).combed(delay: Cardinal(UInt(10)), feedback: 0.5, damping: 0).channel(0)
            let damped = try Self.click(40).combed(delay: Cardinal(UInt(10)), feedback: 0.5, damping: 0.5).channel(0)
            #expect(damped[10] == 1 && damped[20] < plain[20] && damped[21] > 0)
        }

        @Test func `An all-pass keeps a click's energy and spreads it a delay apart`() throws {
            let spread = try Self.click(4_000).dispersed(delay: Cardinal(UInt(7)), gain: 0.5).channel(0)
            #expect(spread[0] == -0.5 && spread[7] == 0.75)
            let energy = spread.reduce(0) { $0 + $1 * $1 }
            #expect(Swift.abs(energy - 1) < 1e-9)
        }

        @Test func `A delay of no ticks changes nothing, and each channel is on its own`() throws {
            let signal = try Signal<Double>(rate: try Rate(Integer(48_000)), channels: [[1, 0, 0, 0], [0, 0, 0, 0]])
            #expect(signal.combed(delay: .zero, feedback: 0.5, damping: 0) == signal)
            #expect(signal.dispersed(delay: .zero, gain: 0.5) == signal)
            #expect(try signal.combed(delay: Cardinal(UInt(1)), feedback: 0.5, damping: 0).channel(1).allSatisfy { $0 == 0 })
        }
    }
}
