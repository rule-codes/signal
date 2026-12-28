import Random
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
            let ducked = try bed.ducked(under: key, depth: 6, full: 0.2, attack: attack, release: .half, ahead: mix.ahead, hold: mix.hold)
            #expect(mixed == (try ducked.mixed(with: key)))
            #expect(try mixed.channel(0)[100] == 0.5)
            #expect(try mixed.channel(0)[999] < 1.1)
        }

        @Test
        func `A mix made with no settings comes down a fifth of a second ahead and what is beside by half the depth`() throws {
            let rate = try Rate(Integer(1000))
            let bed = try Signal<Float>(rate: rate, channels: 1, count: 1000, repeating: 0.5)
            let key = try Signal<Float>(rate: rate, channels: 1, count: 1000) { tick, _ in Int(bitPattern: tick) < 500 ? 0 : 0.8 }
            let mix = Signal<Float>.Mix()
            let ducked = try mix.ducked(bed, under: key)
            #expect(ducked == (try bed.ducked(under: key, depth: 9, full: 0.05, attack: 0.2, release: 0.6, ahead: 0.2, hold: 0.4)))
            #expect(mix.aside == 4.5 && mix.room == nil)
            #expect(Signal<Float>.Mix(depth: 6).aside == 3)
        }

        @Test
        func `The bed starts to give way before the key sounds and stays down through a short pause in it`() throws {
            let rate = try Rate(Integer(1000))
            let bed = try Signal<Float>(rate: rate, channels: 1, count: 2000, repeating: 0.5)
            let key = try Signal<Float>(rate: rate, channels: 1, count: 2000) { tick, _ in
                let index = Int(bitPattern: tick)
                return (500..<800).contains(index) || (1100..<1400).contains(index) ? 0.8 : 0
            }
            let ahead = try Signal<Float>.Mix().ducked(bed, under: key).channel(0)
            #expect(ahead[250] == 0.5)
            #expect(ahead[400] < 0.5)
            let held = try Signal<Float>.Mix(full: 0.8).ducked(bed, under: key).channel(0)
            #expect(held[899] < held[790])
            #expect(held[1999] > held[1399])
            let unheld = try bed.ducked(under: key, depth: 9, full: 0.8, attack: 0.2, release: 0.6, ahead: 0.2).channel(0)
            #expect(unheld[899] > unheld[790])
        }

        @Test
        func `What is beside gives way under the key by the lesser depth`() throws {
            let rate = try Rate(Integer(1000))
            let bed = try Signal<Float>(rate: rate, channels: 2, count: 1000, repeating: 0.5)
            let beside = try Signal<Float>(rate: rate, channels: 2, count: 1000, repeating: 0.25)
            let key = try Signal<Float>(rate: rate, channels: 1, count: 1000, repeating: 0)
            let silent = try Signal<Float>.Mix().under(bed, with: beside, key: key)
            #expect(try silent.channel(0)[999] == 0.75)
            let loud = try Signal<Float>(rate: rate, channels: 1, count: 1000, repeating: 0.8)
            let mix = Signal<Float>.Mix(depth: 12, attack: 0.01, aside: 6)
            let under = try mix.under(bed, with: beside, key: loud).channel(0)[999]
            let expected = 0.5 * Float(Signal<Float>.Decibel(-12).amplitude) + 0.25 * Float(Signal<Float>.Decibel(-6).amplitude)
            #expect(abs(under - expected) < 1e-3)
        }

        @Test
        func `A mix of bed, beside and key lays the key in the middle over what gives way under it`() throws {
            let rate = try Rate(Integer(1000))
            let bed = try Signal<Float>(rate: rate, channels: 2, count: 1000, repeating: 0.5)
            let beside = try Signal<Float>(rate: rate, channels: 2, count: 1000, repeating: 0.25)
            let key = try Signal<Float>(rate: rate, channels: 1, count: 1000, repeating: 0.8)
            let mix = Signal<Float>.Mix(depth: 12, attack: 0.01, aside: 6)
            let mixed = try mix.mixed(bed, with: beside, under: key)
            let under = try mix.under(bed, with: beside, key: key)
            let middle = try key.panned(0)
            #expect(mixed.channels == 2 && mixed.count == key.count)
            #expect(try abs(mixed.channel(0)[999] - under.channel(0)[999] - middle.channel(0)[999]) < 1e-6)
            #expect(try abs(mixed.channel(1)[999] - under.channel(1)[999] - middle.channel(1)[999]) < 1e-6)
        }

        @Test
        func `A room's tone is seeded noise at its level, and a mix lays it only when it has a room`() throws {
            let rate = try Rate(Integer(48_000))
            var first = Random.Splitmix64(seed: 3)
            var second = Random.Splitmix64(seed: 3)
            let room = Signal<Float>.Room(level: -58)
            let tone = try room.tone(rate: rate, channels: 2, count: 48_000, using: &first)
            #expect(tone == (try room.tone(rate: rate, channels: 2, count: 48_000, using: &second)))
            #expect(abs(tone.rootMeanSquare / Signal<Float>.Decibel(-58).amplitude - 1) < 1e-3)
            let silence = try Signal<Float>(rate: rate, channels: 2, count: 48_000, repeating: 0)
            #expect(try Signal<Float>.Mix().roomed(silence, using: &first) == silence)
            let roomed = try Signal<Float>.Mix(room: room).roomed(silence, using: &first)
            #expect(roomed.count == silence.count && roomed.channels == 2)
            #expect(abs(roomed.rootMeanSquare / Signal<Float>.Decibel(-58).amplitude - 1) < 1e-3)
        }
    }
}
