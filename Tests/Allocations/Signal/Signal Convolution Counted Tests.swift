#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Signal
    import Testing

    extension Allocations {
        @Test
        func `Signal convolution and correlation`() throws {
            let rate = try Rate(Integer(1000))
            let tone = try Signal<Double>(rate: rate, channels: 1, samples: (0..<64).map { Double($0 % 8) / 8 - 0.5 })
            let kernel = try tone.cropped(from: 0, count: 8)
            let correlation = try tone.correlated(with: kernel)
            Self.record("Signal.convolved(with:extent:)", expected: 4) {
                do { Benchmark.consume(try tone.convolved(with: kernel)) } catch {}
            }
            Self.record("Signal.correlated(with:)", expected: 4) { do { Benchmark.consume(try tone.correlated(with: kernel)) } catch {} }
            Self.record("Signal.Correlation.init(rate:lead:values:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Correlation(rate: rate, lead: 7, values: correlation.values))
            }
            Self.record("Signal.Correlation.delay(of:)", expected: 0) { Benchmark.consume(correlation.delay(of: 3)) }
            Self.record("Signal.Correlation.delay", expected: 0) { Benchmark.consume(correlation.delay) }
        }
    }
#endif
