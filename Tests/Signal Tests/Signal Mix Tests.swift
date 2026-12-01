import Rational
import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct Mix {
        @Test
        func `A mix ducks the bed under the key by its own depth, full, attack and release, and adds the key`() throws {
            let rate = try Rate(Integer(1000))
            let bed = try Signal<Float>(rate: rate, channels: 1, count: 1000, repeating: 0.5)
            let key = try Signal<Float>(rate: rate, channels: 1, count: 1000) { tick, _ in Int(bitPattern: tick) < 500 ? 0 : 0.8 }
            let attack = try Rational(numerator: 1, denominator: 100)
            let mix = Signal<Float>.Mix(depth: 6, full: 0.2, attack: attack, release: .half)
            let mixed = try mix.mixed(bed, under: key)
            #expect(mixed == (try bed.ducked(under: key, depth: 6, full: 0.2, attack: attack, release: .half).mixed(with: key)))
            #expect(mixed.channel(0)[100] == 0.5)
            #expect(mixed.channel(0)[999] < 1.1)
        }

        @Test
        func `A mix made with no settings ducks as it always did`() throws {
            let rate = try Rate(Integer(1000))
            let bed = try Signal<Float>(rate: rate, channels: 1, count: 1000, repeating: 0.5)
            let key = try Signal<Float>(rate: rate, channels: 1, count: 1000) { tick, _ in Int(bitPattern: tick) < 500 ? 0 : 0.8 }
            let ducked = try Signal<Float>.Mix().ducked(bed, under: key)
            #expect(ducked == (try bed.ducked(under: key, depth: 9, full: 0.05, attack: try Rational(numerator: 1, denominator: 25), release: .half)))
        }
    }
}
