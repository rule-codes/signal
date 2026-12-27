#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Signal
    import Testing

    extension Allocations {
        @Test
        func `Signal construction and shape`() throws {
            let rate = try Rate(Integer(1000))
            let samples = (0..<64).map { Double($0 % 8) / 8 - 0.5 }
            let tone = try Signal<Double>(rate: rate, channels: 1, samples: samples)
            let channels = [samples, samples]
            let half: Rational = try Rational(numerator: 1, denominator: 100)
            Self.record("Signal.init(rate:channels:samples:)", expected: 0) {
                do { Benchmark.consume(try Signal<Double>(rate: rate, channels: 1, samples: samples)) } catch {}
            }
            Self.record("Signal.init(rate:channels:count:repeating:)", expected: 1) {
                do { Benchmark.consume(try Signal<Double>(rate: rate, channels: 1, count: 64, repeating: 0)) } catch {}
            }
            Self.record("Signal.init(rate:channels:count:_:)", expected: 4) {
                do { Benchmark.consume(try Signal<Double>(rate: rate, channels: 1, count: 64) { tick, _ in Double(Int(bitPattern: tick)) }) } catch {}
            }
            Self.record("Signal.init(rate:channels:)", expected: 1) {
                do { Benchmark.consume(try Signal<Double>(rate: rate, channels: channels)) } catch {}
            }
            Self.record("Signal.silence(rate:channels:count:)", expected: 1) {
                do { Benchmark.consume(try Signal<Double>.silence(rate: rate, channels: 1, count: 64)) } catch {}
            }
            Self.record("Signal.count", expected: 0) { Benchmark.consume(tone.count) }
            Self.record("Signal.isEmpty", expected: 0) { Benchmark.consume(tone.isEmpty) }
            Self.record("Signal.samples", expected: 0) { Benchmark.consume(tone.samples) }
            Self.record("Signal.duration", expected: 29) { Benchmark.consume(tone.duration) }
            Self.record("Signal.peak", expected: 0) { Benchmark.consume(tone.peak) }
            Self.record("Signal.rootMeanSquare", expected: 0) { Benchmark.consume(tone.rootMeanSquare) }
            Self.record("Signal.subscript(tick:channel:)", expected: 0) {
                do { Benchmark.consume(try tone[tick: 3, channel: 0]) } catch {}
            }
            Self.record("Signal.channel(_:)", expected: 1) {
                do { Benchmark.consume(try tone.channel(0)) } catch {}
            }
            Self.record("Signal.step(over:)", expected: 0) { Benchmark.consume(tone.step(over: half)) }
        }

        @Test
        func `Signal transforms`() throws {
            let rate = try Rate(Integer(1000))
            let samples = (0..<64).map { Double($0 % 8) / 8 - 0.5 }
            let tone = try Signal<Double>(rate: rate, channels: 1, samples: samples)
            let other = try Signal<Double>(rate: rate, channels: 1, samples: samples.reversed())
            Self.record("Signal.map(_:)", expected: 1) { Benchmark.consume(tone.map { $0 * 2 }) }
            Self.record("Signal.zip(_:_:)", expected: 1) { do { Benchmark.consume(try tone.zip(other, +)) } catch {} }
            Self.record("Signal.cropped(from:count:)", expected: 1) { do { Benchmark.consume(try tone.cropped(from: 4, count: 16)) } catch {} }
            Self.record("Signal.padded(before:after:with:)", expected: 1) {
                do { Benchmark.consume(try tone.padded(before: 4, after: 4, with: 0)) } catch {}
            }
            Self.record("Signal.appending(_:)", expected: 1) { do { Benchmark.consume(try tone.appending(other)) } catch {} }
            Self.record("Signal.overlaid(with:at:gap:_:)", expected: 1) {
                do { Benchmark.consume(try tone.overlaid(with: other, at: 8, gap: 0, +)) } catch {}
            }
            Self.record("Signal.looped(to:)", expected: 1) { do { Benchmark.consume(try tone.looped(to: 100)) } catch {} }
            Self.record("Signal.fitted(to:)", expected: 1) { do { Benchmark.consume(try tone.fitted(to: 100)) } catch {} }
            Self.record("Signal.mixed(with:at:)", expected: 1) { do { Benchmark.consume(try tone.mixed(with: other, at: 8)) } catch {} }
            Self.record("Signal.mixed(with:starting:)", expected: 3) {
                do { Benchmark.consume(try tone.mixed(with: other, starting: .zero)) } catch {}
            }
            Self.record("Signal.scaled(by:)", expected: 1) { Benchmark.consume(tone.scaled(by: 0.5)) }
            Self.record("Signal.differenced()", expected: 1) { Benchmark.consume(tone.differenced()) }
            Self.record("Signal.faded(in:out:)", expected: 2) { Benchmark.consume(tone.faded(in: 8, out: 8)) }
            Self.record("Signal.combed(delay:feedback:damping:)", expected: 2) {
                Benchmark.consume(tone.combed(delay: 4, feedback: 0.5, damping: 0.2))
            }
            Self.record("Signal.dispersed(delay:gain:)", expected: 2) { Benchmark.consume(tone.dispersed(delay: 4, gain: 0.5)) }
            Self.record("Signal.panned(_:)", expected: 1) { do { Benchmark.consume(try tone.panned(0.25)) } catch {} }
            Self.record("Signal.filtered(_:damping:cutoff:)", expected: 3) {
                Benchmark.consume(tone.filtered(.low, damping: 1.4, cutoff: { _ in 100 }))
            }
            Self.record("Signal.band(from:to:)", expected: 6) { Benchmark.consume(tone.band(from: 50, to: 200)) }
        }
    }
#endif
