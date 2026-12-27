#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Signal
    import Testing

    extension Allocations {
        @Test
        func `Signal levels and envelopes`() throws {
            let rate = try Rate(Integer(1000))
            let samples = (0..<64).map { $0 < 32 ? 0 : Double($0 % 8) / 8 - 0.5 }
            let tone = try Signal<Double>(rate: rate, channels: 1, samples: samples)
            let attack = try Rational(numerator: 1, denominator: 100)
            let release = try Rational(numerator: 1, denominator: 20)
            let instant = try Rational(numerator: 1, denominator: 30)
            let peaks = samples.map { Swift.abs($0) }
            Self.record("Signal.followed(attack:release:)", expected: 1) {
                Benchmark.consume(tone.followed(attack: attack, release: release))
            }
            Self.record("Signal.enveloped(attack:decay:)", expected: 2) {
                Benchmark.consume(tone.enveloped(attack: attack, decay: release))
            }
            Self.record("Signal.limited(below:peaks:ahead:release:)", expected: 4) {
                do { Benchmark.consume(try tone.limited(below: 0.3, peaks: peaks, ahead: 4, release: release)) } catch {}
            }
            Self.record("Signal.levels(every:)", expected: 70) {
                do { Benchmark.consume(try tone.levels(every: 8)) } catch {}
            }
            Self.record("Signal.silences(below:longerThan:)", expected: 101) {
                Benchmark.consume(tone.silences(below: -40, longerThan: attack))
            }
            Self.record("Signal.onset(near:within:)", expected: 159) {
                Benchmark.consume(tone.onset(near: instant, within: attack))
            }
            Self.record("Signal.fundamental(near:within:)", expected: 66) {
                Benchmark.consume(tone.fundamental(near: 125, within: 0.06))
            }
            Self.record("Signal.ducked(under:depth:full:attack:release:ahead:hold:)", expected: 11) {
                do {
                    Benchmark.consume(
                        try tone.ducked(under: tone, depth: 9, full: 0.05, attack: attack, release: release, ahead: .zero, hold: .zero)
                    )
                } catch {}
            }
            Self.record("Signal.level(over:from:to:every:floor:within:)", expected: 187) {
                do { Benchmark.consume(try tone.level(over: tone, from: 50, to: 200, every: 8, floor: -70, within: nil)) } catch {}
            }
        }

        @Test
        func `Signal spectra and tones`() throws {
            let rate = try Rate(Integer(1000))
            let samples = (0..<64).map { Double($0 % 8) / 8 - 0.5 }
            let tone = try Signal<Double>(rate: rate, channels: 1, samples: samples)
            let partials = [Signal<Double>.Partial(frequency: 100, amplitude: 1, decay: 0.5)]
            let spectrogram = try tone.spectrogram(from: 8, to: 56, hop: 16, count: 16, window: .hann)
            let tracked = [125.0, 250.0]
            Self.record("Signal.power(at:window:hop:)", expected: 1) { Benchmark.consume(tone.power(at: 125, window: 16, hop: 8)) }
            Self.record("Signal.spectrum(at:count:window:)", expected: 29) {
                do { Benchmark.consume(try tone.spectrum(at: 32, count: 16, window: .hann)) } catch {}
            }
            Self.record("Signal.spectrogram(from:to:hop:count:window:)", expected: 41) {
                do { Benchmark.consume(try tone.spectrogram(from: 8, to: 56, hop: 16, count: 16, window: .hann)) } catch {}
            }
            Self.record("Signal.chroma(octaves:tuning:window:hop:)", expected: 16) {
                Benchmark.consume(tone.chroma(octaves: 4...4, tuning: .standard, window: 16, hop: 16))
            }
            Self.record("Signal.tone(_:attack:rate:count:)", expected: 1) {
                do { Benchmark.consume(try Signal<Double>.tone(partials, attack: 0.01, rate: rate, count: 64)) } catch {}
            }
            Self.record("Signal.Spectrogram.init(rate:centres:frames:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Spectrogram(rate: rate, centres: spectrogram.centres, frames: spectrogram.frames))
            }
            Self.record("Signal.Spectrum.Peak.init(frequency:level:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Spectrum.Peak(frequency: 125, level: -3))
            }
            Self.record("Signal.Spectrogram.mean", expected: 38) { Benchmark.consume(spectrogram.mean) }
            Self.record("Signal.Spectrogram.track(of:spread:margin:)", expected: 22) {
                Benchmark.consume(spectrogram.track(of: tracked, spread: 0.01, margin: 3))
            }
            Self.record("Signal.Spectrogram.level(of:spread:margin:)", expected: 25) {
                Benchmark.consume(spectrogram.level(of: tracked, spread: 0.01, margin: 3))
            }
            Self.record("Signal.Spectrogram.slope(of:spread:margin:)", expected: 29) {
                Benchmark.consume(spectrogram.slope(of: tracked, spread: 0.01, margin: 3))
            }
        }
    }
#endif
