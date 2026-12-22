import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct Level {
        @Test
        func `A gain and a pan keep their value from one sample type to another`() {
            let gain = Signal<Double>.Gain(0.5)
            let pan = Signal<Double>.Pan(-0.25)
            #expect(Signal<Float>.Gain(gain).value == 0.5)
            #expect(Signal<Float>.Pan(pan).position == -0.25)
        }

        @Test
        func `A gain multiplies in place, and a pan turned over is its mirror`() {
            var gain = Signal<Double>.Gain(0.5)
            gain *= 0.5
            #expect(gain == 0.25)
            #expect((-Signal<Double>.Pan(0.75)).position == -0.75)
            #expect(-Signal<Double>.Pan.left == .right)
        }

        @Test
        func `Levels in decibels add, subtract and turn over, and gains are ordered by their value`() {
            let six = Signal<Double>.Decibel(6)
            #expect(-six == -6)
            #expect(six + 3 == 9)
            #expect(six - 9 == -3)
            #expect(Signal<Double>.Gain(0.25) < 0.5)
        }
    }
}
