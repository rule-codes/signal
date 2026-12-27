import Numeric
import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct `Filters, power and panning` {
        static func sine(_ hertz: Double, seconds: Double = 1) throws -> Signal<Double> {
            let rate = try Rate(Integer(48_000))
            return try Signal(rate: rate, channels: 1, count: Cardinal(UInt(seconds * 48_000))) { tick, _ in
                Double.sin(2 * Double.pi * hertz * Double(Int(bitPattern: tick)) / 48_000)
            }
        }

        static func level(_ signal: Signal<Double>) -> Double {
            let tail = signal.samples.suffix(4_800)
            return (tail.reduce(0) { $0 + $1 * $1 } / Double(tail.count)).squareRoot()
        }

        @Test
        func `A low pass keeps a tone far under its cutoff and drops one far over it, a high pass the reverse`() throws {
            let deep = try Self.sine(50)
            let bright = try Self.sine(5_000)
            let low = { (signal: Signal<Double>) in signal.filtered(.low, damping: 1.2) { _ in 500 } }
            let high = { (signal: Signal<Double>) in signal.filtered(.high, damping: 1.2) { _ in 500 } }
            #expect(Self.level(low(deep)) > 0.6)
            #expect(Self.level(low(bright)) < 0.05)
            #expect(Self.level(high(bright)) > 0.6)
            #expect(Self.level(high(deep)) < 0.05)
        }

        @Test
        func `A band pass is strongest at its cutoff`() throws {
            let at = Self.level(try Self.sine(1_000).filtered(.band, damping: 0.35) { _ in 1_000 })
            let off = Self.level(try Self.sine(4_000).filtered(.band, damping: 0.35) { _ in 1_000 })
            #expect(at > 4 * off)
        }

        @Test
        func `A tone has its power at its own frequency, not an octave up`() throws {
            let tone = try Self.sine(440)
            let own = tone.power(at: 440, window: 4_096, hop: 8_192)
            let octave = tone.power(at: 880, window: 4_096, hop: 8_192)
            #expect(own > 100 * octave)
            #expect(tone.power(at: 440, window: 0, hop: 1) == 0)
        }

        @Test
        func `A window that ends exactly at the signal's end is taken, and one that runs past it is not`() throws {
            let tone = try Self.sine(440)
            let exact = try tone.cropped(from: 0, count: 4_096)
            #expect(exact.power(at: 440, window: 4_096, hop: 4_096) > 0)
            let short = try tone.cropped(from: 0, count: 4_095)
            #expect(short.power(at: 440, window: 4_096, hop: 4_096) == 0)
        }

        @Test
        func `Panned to the middle each side keeps the sample whole, and to one side only that side sounds`() throws {
            let tone = try Self.sine(440, seconds: 0.01)
            let middle = try tone.panned(0)
            #expect(middle.channels == 2)
            for (index, sample) in tone.samples.enumerated() {
                #expect(try abs(middle[tick: Ordinal(UInt(index)), channel: 0] - sample) < 1e-12)
                #expect(try abs(middle[tick: Ordinal(UInt(index)), channel: 1] - sample) < 1e-12)
            }
            let left = try tone.panned(-1)
            #expect(try left.channel(1).allSatisfy { abs($0) < 1e-12 })
            #expect(throws: Signal<Double>.Error.channels) { try middle.panned(0) }
        }

        @Test
        func `The pan law keeps the power of a sample wherever it is placed`() {
            for position in [-2.0, -1, -0.5, 0, 0.3, 1, 2] {
                let (left, right) = Signal<Double>.Pan(position).gains
                #expect(abs(left.value * left.value + right.value * right.value - 2) < 1e-12)
            }
            #expect(abs(Signal<Double>.Pan.left.gains.right.value) < 1e-12 && abs(Signal<Double>.Pan.right.gains.left.value) < 1e-12)
            #expect(abs(Signal<Double>.Pan.middle.gains.left.value - 1) < 1e-12 && abs(Signal<Double>.Pan.middle.gains.right.value - 1) < 1e-12)
        }

        @Test
        func `A pan outside the two sides is held to them`() {
            #expect(Signal<Double>.Pan(-3) == .left && Signal<Double>.Pan(1.5) == .right)
        }
    }
}
