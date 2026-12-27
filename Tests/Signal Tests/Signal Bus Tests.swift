import Rational
import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct Bus {
        @Test
        func `A bus lays a signal at its instant, in the middle at its own level on both sides`() throws {
            let rate = try Rate(Integer(1000))
            var bus = Signal<Float>.Bus(rate: rate, count: 10)
            bus.lay(try Signal(rate: rate, channels: [[1, 1]]), at: try Rational(numerator: 4, denominator: 1000))
            let laid = bus.signal()
            #expect(try laid.channel(0).map { ($0 * 1000).rounded() / 1000 } == [0, 0, 0, 0, 1, 1, 0, 0, 0, 0])
            #expect(try laid.channel(0).map { ($0 * 1000).rounded() } == laid.channel(1).map { ($0 * 1000).rounded() })
        }

        @Test
        func `A bus lays a signal on the tick nearest its instant and on its side, and leaves out what falls outside`() throws {
            let rate = try Rate(Integer(1000))
            var bus = Signal<Float>.Bus(rate: rate, count: 1000)
            let click = try Signal<Float>(rate: rate, channels: [[1, 1]])
            bus.lay(click, at: .half, gain: 0.5, pan: .left)
            bus.lay(click, at: try Rational(numerator: 1999, denominator: 2000), pan: .right)
            bus.lay(click, at: -1)
            bus.lay(click, at: 5)
            let signal = bus.signal()
            let left = try signal.channel(0)
            let right = try signal.channel(1)
            #expect(left.count == 1000)
            #expect(abs(left[500] - 0.5 * Float(2).squareRoot()) < 1e-5)
            #expect(abs(right[500]) < 1e-5)
            #expect(left.filter { abs($0) > 1e-5 }.count == 2)
            #expect(right.filter { abs($0) > 1e-5 }.count == 0)
        }
    }
}
