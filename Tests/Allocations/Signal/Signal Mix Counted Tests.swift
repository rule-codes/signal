#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Signal
    import Testing

    struct Steady: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1
            return state
        }
    }

    extension Allocations {
        @Test
        func `Signal bus and mix`() throws {
            let rate = try Rate(Integer(1000))
            let samples = (0..<64).map { Double($0 % 8) / 8 - 0.5 }
            let bed = try Signal<Double>(rate: rate, channels: 1, samples: samples)
            let key = try Signal<Double>(rate: rate, channels: 1, samples: samples.reversed())
            let stereo = try bed.panned(0)
            let instant = try Rational(numerator: 1, denominator: 100)
            let mix = Signal<Double>.Mix(room: Signal<Double>.Room())
            let room = Signal<Double>.Room()
            let bus = Signal<Double>.Bus(rate: rate, count: 64)
            Self.record("Signal.Bus.init(rate:count:)", expected: 2) { Benchmark.consume(Signal<Double>.Bus(rate: rate, count: 64)) }
            Self.record("Signal.Bus.lay(_:at:gain:pan:)", expected: 37) {
                var copy = bus
                copy.lay(bed, at: instant, gain: .unity, pan: .middle)
                Benchmark.consume(copy)
            }
            Self.record("Signal.Bus.signal()", expected: 1) { Benchmark.consume(bus.signal()) }
            Self.record("Signal.Mix.init(depth:full:attack:release:ahead:hold:aside:room:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Mix(depth: 9, full: 0.05, attack: instant, release: instant, ahead: instant, hold: instant))
            }
            Self.record("Signal.Mix.ducked(_:under:)", expected: 7) { do { Benchmark.consume(try mix.ducked(bed, under: key)) } catch {} }
            Self.record("Signal.Mix.mixed(_:under:)", expected: 8) { do { Benchmark.consume(try mix.mixed(bed, under: key)) } catch {} }
            Self.record("Signal.Mix.ducking(_:under:)", expected: 7) { do { Benchmark.consume(try mix.ducking(bed, under: key)) } catch {} }
            Self.record("Signal.Mix.under(_:with:key:)", expected: 15) { do { Benchmark.consume(try mix.under(bed, with: key, key: key)) } catch {} }
            Self.record("Signal.Mix.mixed(_:with:under:)", expected: 16) {
                do { Benchmark.consume(try mix.mixed(bed, with: key, under: key)) } catch {}
            }
            Self.record("Signal.Mix.roomed(_:using:)", expected: 6) {
                var generator = Steady(state: 7)
                do { Benchmark.consume(try mix.roomed(stereo, using: &generator)) } catch {}
            }
            Self.record("Signal.Room.tone(rate:channels:count:using:)", expected: 5) {
                var generator = Steady(state: 7)
                do { Benchmark.consume(try room.tone(rate: rate, channels: 1, count: 64, using: &generator)) } catch {}
            }
            Self.record("Signal.noise(rate:channels:count:using:)", expected: 1) {
                var generator = Steady(state: 7)
                do { Benchmark.consume(try Signal<Double>.noise(rate: rate, channels: 1, count: 64, using: &generator)) } catch {}
            }
        }
    }
#endif
