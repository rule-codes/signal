#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Signal
    import Testing

    extension Allocations {
        @Test
        func `Signal decibel and gain`() {
            let loud = Signal<Double>.Decibel(6)
            let soft = Signal<Double>.Decibel(-3)
            let half = Signal<Double>.Gain(0.5)
            let quarter = Signal<Double>.Gain(0.25)
            let other = Signal<Float>.Gain(0.5)
            Self.record("Signal.Decibel.+(_:_:)", expected: 0) { Benchmark.consume(loud + soft) }
            Self.record("Signal.Decibel.-(_:_:)", expected: 0) { Benchmark.consume(loud - soft) }
            Self.record("Signal.Decibel.<(_:_:)", expected: 0) { Benchmark.consume(soft < loud) }
            Self.record("Signal.Decibel.prefix -(_:)", expected: 0) { Benchmark.consume(-loud) }
            Self.record("Signal.Decibel.amplitude", expected: 0) { Benchmark.consume(loud.amplitude) }
            Self.record("Signal.Decibel.power", expected: 0) { Benchmark.consume(loud.power) }
            Self.record("Signal.Decibel.init(floatLiteral:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Decibel(floatLiteral: 1.5))
            }
            Self.record("Signal.Decibel.init(integerLiteral:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Decibel(integerLiteral: 3))
            }
            Self.record("Signal.Gain.*(_:_:)", expected: 0) { Benchmark.consume(half * quarter) }
            Self.record("Signal.Gain.*=(_:_:)", expected: 0) {
                var gain = half
                gain *= quarter
                Benchmark.consume(gain)
            }
            Self.record("Signal.Gain.<(_:_:)", expected: 0) { Benchmark.consume(quarter < half) }
            Self.record("Signal.Gain.decibel", expected: 0) { Benchmark.consume(half.decibel) }
            Self.record("Signal.Gain.init(_: Signal<Other>.Gain)", expected: 0) { Benchmark.consume(Signal<Double>.Gain(other)) }
            Self.record("Signal.Gain.init(decibel:)", expected: 0) { Benchmark.consume(Signal<Double>.Gain(decibel: loud)) }
            Self.record("Signal.Gain.init(floatLiteral:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Gain(floatLiteral: 0.5))
            }
            Self.record("Signal.Gain.init(integerLiteral:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Gain(integerLiteral: 2))
            }
            Self.record("Signal.Gain.unity", expected: 0) { Benchmark.consume(Signal<Double>.Gain.unity) }
        }

        @Test
        func `Signal pan and partial`() {
            let pan = Signal<Double>.Pan(0.25)
            let other = Signal<Float>.Pan(0.5)
            Self.record("Signal.Pan.init(_: Signal<Other>.Pan)", expected: 0) { Benchmark.consume(Signal<Double>.Pan(other)) }
            Self.record("Signal.Pan.init(floatLiteral:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Pan(floatLiteral: 0.5))
            }
            Self.record("Signal.Pan.init(integerLiteral:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Pan(integerLiteral: 1))
            }
            Self.record("Signal.Pan.left", expected: 0) { Benchmark.consume(Signal<Double>.Pan.left) }
            Self.record("Signal.Pan.middle", expected: 0) { Benchmark.consume(Signal<Double>.Pan.middle) }
            Self.record("Signal.Pan.right", expected: 0) { Benchmark.consume(Signal<Double>.Pan.right) }
            Self.record("Signal.Pan.prefix -(_:)", expected: 0) { Benchmark.consume(-pan) }
            Self.record("Signal.Pan.gains", expected: 0) { Benchmark.consume(pan.gains) }
            Self.record("Signal.Unrest.init(level:pitch:drift:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Unrest(level: Signal<Double>.Decibel(6), pitch: 220, drift: 0.5))
            }
            Self.record("Signal.Room.init(level:cutoff:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Room(level: -40, cutoff: 800))
            }
            Self.record("Signal.Window.weights(count:as:)", expected: 3) {
                Benchmark.consume(Signal<Double>.Window.hann.weights(count: 8, as: Double.self))
            }
        }

        @Test
        func `Signal chroma and spectra`() throws {
            let rate = try Rate(Integer(1000))
            let chroma = Signal<Double>.Chroma(powers: [.g: 1, .d: 1, .a: 2])
            let spectrum = Signal<Double>.Spectrum(rate: rate, count: 4, levels: [-3, -6, -9])
            let series = Signal<Double>.Spectrum.Series(frequencies: [100, 200], clear: [true, true], fundamental: 100, inharmonicity: 0.01)
            Self.record("Signal.Chroma.init(powers:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Chroma(powers: chroma.powers))
            }
            Self.record("Signal.Chroma.strongest(_:)", expected: 1) { Benchmark.consume(chroma.strongest(2)) }
            Self.record("Signal.Spectrum.init(rate:count:levels:)", expected: 0) {
                Benchmark.consume(Signal<Double>.Spectrum(rate: rate, count: 4, levels: spectrum.levels))
            }
            Self.record("Signal.Spectrum.frequency(of:)", expected: 0) { Benchmark.consume(spectrum.frequency(of: 1)) }
            Self.record("Signal.Spectrum.Series.init(frequencies:clear:fundamental:inharmonicity:)", expected: 0) {
                Benchmark.consume(
                    Signal<Double>.Spectrum.Series(frequencies: series.frequencies, clear: series.clear, fundamental: 100, inharmonicity: 0)
                )
            }
            Self.record("Signal.Spectrum.Series.frequency(of:)", expected: 0) { Benchmark.consume(series.frequency(of: 2)) }
            Self.record("Signal.Spectrum.series(fundamental:through:)", expected: 22) {
                Benchmark.consume(spectrum.series(fundamental: 250, through: 500))
            }
        }
    }
#endif
