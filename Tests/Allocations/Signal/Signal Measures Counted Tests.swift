#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Numeric
    import Signal
    import Testing

    extension Allocations {
        @Test
        func `Signal measures of a held note`() throws {
            let hertz = 48000.0
            let samples = (0..<9600).map { tick -> Double in
                let time = Double(tick) / hertz
                let phase = 2 * Double.pi * 220 * time + 0.3 * Double.math.sin(2 * Double.pi * 6 * time)
                let burst = (tick % 200) < 16 ? 0.1 * Double(tick % 2 == 0 ? 1 : -1) : 0
                return 0.25 * (Double.math.sin(phase) + 0.5 * Double.math.sin(2 * phase) + burst)
            }
            let tone = try Signal<Double>(rate: Rate(Integer(48000)), channels: 1, samples: samples)
            func milliseconds(_ number: Int) throws -> Rational { try Rational(numerator: Integer(number), denominator: 1000) }
            let first = try milliseconds(30)
            let last = try milliseconds(170)
            let hop = try milliseconds(5)
            let track = try tone.intonation(of: 220, from: first, to: last, every: hop)
            Self.record("Signal.intonation(of:from:to:every:)", expected: 170_000) {
                do { Benchmark.consume(try tone.intonation(of: 220, from: first, to: last, every: hop)) } catch {}
            }
            Self.record("Signal.unrest(of:from:to:)", expected: 180_000) {
                do { Benchmark.consume(try tone.unrest(of: 220, from: first, to: last)) } catch {}
            }
            Self.record("Signal.ending(at:after:held:)", expected: 20_200) {
                do {
                    Benchmark.consume(
                        tone.ending(at: try milliseconds(150), after: try milliseconds(10), held: try milliseconds(50)..<milliseconds(100))
                    )
                } catch {}
            }
            Self.record("Signal.speaking(of:from:within:periods:likeness:)", expected: 10_100) {
                do { Benchmark.consume(tone.speaking(of: 220, from: .zero, within: try milliseconds(100), periods: 5, likeness: 0.9)) } catch {}
            }
            Self.record("Signal.octaves(from:count:)", expected: 48_800) {
                do { Benchmark.consume(try tone.octaves(from: 125, count: 5)) } catch {}
            }
            Self.record("Signal.dip(at:within:)", expected: 30_300) {
                do { Benchmark.consume(tone.dip(at: try milliseconds(100), within: try milliseconds(20))) } catch {}
            }
            Self.record("Signal.slips(of:from:to:)", expected: 10_100) {
                do { Benchmark.consume(try tone.slips(of: 240, from: milliseconds(20), to: milliseconds(180))) } catch {}
            }
            Self.record("Signal.Intonation.median", expected: 2) { Benchmark.consume(track.median) }
            Self.record("Signal.Intonation.spread", expected: 3) { Benchmark.consume(track.spread) }
            Self.record("Signal.Intonation.drift", expected: 4) { Benchmark.consume(track.drift) }
            Self.record("Signal.Intonation.vibrato(window:every:)", expected: 40) {
                do { Benchmark.consume(track.vibrato(window: try milliseconds(100), every: try milliseconds(50))) } catch {}
            }
        }
    }
#endif
