import Signal
import Testing

enum `Signal Tests` {}

extension `Signal Tests` {
    fileprivate static func rate(_ count: Int = 48000) throws(Rate.Error) -> Rate { try Rate(Integer(count)) }

    /// Two channels of `count` ticks: the left counts up from zero, the right is a hundred more.
    fileprivate static func stereo(_ count: Cardinal, from first: Int = 0) throws(Signal<Int>.Error) -> Signal<Int> {
        let rate: Rate
        do throws(Rate.Error) {
            rate = try Self.rate()
        } catch {
            preconditionFailure("48000 a second is a rate")
        }
        return try Signal(rate: rate, channels: 2, count: count) { tick, channel in
            let row = Int(bitPattern: tick)
            let column = Int(bitPattern: channel)
            return first + row + 100 * column
        }
    }
}

extension `Signal Tests` {
    @Suite
    struct Description {
        @Test
        func `A signal has at least one channel and the same number of samples on each`() throws {
            let rate = try `Signal Tests`.rate()
            let signal = try Signal(rate: rate, channels: 2, samples: [1, 2, 3, 4, 5, 6])
            #expect(signal.channels == 2 && signal.count == 3 && signal.rate == rate)
            #expect(throws: Signal<Int>.Error.channels) { try Signal(rate: rate, channels: 0, samples: [Int]()) }
            #expect(throws: Signal<Int>.Error.count) { try Signal(rate: rate, channels: 2, samples: [1, 2, 3]) }
            #expect(throws: Signal<Int>.Error.channels) { try Signal(rate: rate, channels: [[Int]]()) }
            #expect(throws: Signal<Int>.Error.count) { try Signal(rate: rate, channels: [[1, 2], [3]]) }
            #expect(throws: Signal<Int>.Error.channels) { try Signal(rate: rate, channels: 0, count: 4, repeating: 0) }
        }

        @Test
        func `Samples are stored tick by tick, each tick's channels together`() throws {
            let signal = try `Signal Tests`.stereo(3)
            #expect(signal.samples == [0, 100, 1, 101, 2, 102])
            #expect(signal.channel(0) == [0, 1, 2])
            #expect(signal.channel(1) == [100, 101, 102])
            #expect(signal[tick: 2, channel: 1] == 102)
            #expect(try Signal(rate: `Signal Tests`.rate(), channels: [[0, 1, 2], [100, 101, 102]]) == signal)
        }

        @Test
        func `Setting one sample changes that sample alone`() throws {
            var signal = try `Signal Tests`.stereo(3)
            signal[tick: 1, channel: 0] = -7
            #expect(signal.samples == [0, 100, -7, 101, 2, 102])
        }

        @Test
        func `A signal of no ticks is empty and still has its channels`() throws {
            let signal = try `Signal Tests`.stereo(0)
            #expect(signal.isEmpty && signal.count == 0 && signal.channels == 2)
            #expect(signal.channel(1).isEmpty)
            #expect(signal.duration == Rational(0))
        }

        @Test
        func `A signal lasts its number of ticks times the period of its rate`() throws {
            let second = try Signal(rate: `Signal Tests`.rate(), channels: 1, count: 48000, repeating: 0.0)
            #expect(second.duration == Rational(1))
            let frames = try Signal(rate: Rate(30000, per: 1001), channels: 1, count: 30, repeating: 0.0)
            #expect(try frames.duration == Rational(numerator: 1001, denominator: 1000))
        }
    }

    @Suite
    struct Combination {
        @Test
        func `Mapping keeps the rate, the channels and the order`() throws {
            let signal = try `Signal Tests`.stereo(3)
            let doubled = signal.map { Double($0) * 2 }
            #expect(doubled.samples == [0, 200, 2, 202, 4, 204])
            #expect(doubled.rate == signal.rate && doubled.channels == signal.channels)
            #expect(signal.map { $0 } == signal)
        }

        @Test
        func `Zipping combines two signals of one shape sample by sample`() throws {
            let first = try `Signal Tests`.stereo(3)
            let second = try `Signal Tests`.stereo(3, from: 10)
            #expect(try first.zip(second) { $1 - $0 }.samples == [10, 10, 10, 10, 10, 10])
            let slower = try Signal(rate: `Signal Tests`.rate(44100), channels: 2, samples: first.samples)
            let mono = try Signal(rate: `Signal Tests`.rate(), channels: 1, samples: first.samples)
            #expect(throws: Signal<Int>.Error.rate) { try first.zip(slower, +) }
            #expect(throws: Signal<Int>.Error.channels) { try first.zip(mono, +) }
            #expect(throws: Signal<Int>.Error.count) { try first.zip(`Signal Tests`.stereo(4), +) }
        }

        @Test
        func `Cropping takes a stretch of ticks and fails outside the signal`() throws {
            let signal = try `Signal Tests`.stereo(5)
            #expect(try signal.cropped(from: 1, count: 2).samples == [1, 101, 2, 102])
            #expect(try signal.cropped(from: 0, count: 5) == signal)
            #expect(try signal.cropped(from: 5, count: 0).isEmpty)
            #expect(throws: Signal<Int>.Error.bounds) { try signal.cropped(from: 4, count: 2) }
            #expect(throws: Signal<Int>.Error.bounds) { try signal.cropped(from: 6, count: 0) }
        }

        @Test
        func `Appending the two parts of a signal gives the signal back`() throws {
            let signal = try `Signal Tests`.stereo(5)
            try [UInt](arrayLiteral: 0, 1, 2, 3, 4, 5).forEach { cut in
                let head = try signal.cropped(from: 0, count: Cardinal(cut))
                let tail = try signal.cropped(from: Ordinal(cut), count: Cardinal(5 - cut))
                #expect(try head.appending(tail) == signal)
            }
            let mono = try Signal(rate: `Signal Tests`.rate(), channels: 1, samples: [1])
            #expect(throws: Signal<Int>.Error.channels) { try signal.appending(mono) }
        }

        @Test
        func `Padding puts ticks of one sample before and after`() throws {
            let signal = try `Signal Tests`.stereo(1)
            let padded = try signal.padded(before: 1, after: 2, with: -1)
            #expect(padded.samples == [-1, -1, 0, 100, -1, -1, -1, -1])
            #expect(try padded.cropped(from: 1, count: 1) == signal)
            #expect(try signal.padded(with: 9) == signal)
        }

        @Test
        func `Fitting pads with zero after the end or cuts after the length asked for`() throws {
            let signal = try `Signal Tests`.stereo(3)
            #expect(try signal.fitted(to: 5) == signal.padded(after: 2, with: 0))
            #expect(try signal.fitted(to: 2) == signal.cropped(from: 0, count: 2))
            #expect(try signal.fitted(to: 3) == signal)
            #expect(try signal.fitted(to: 0).count == 0)
        }
    }

    @Suite
    struct Mixing {
        @Test
        func `Laying one signal over another combines where both have a sample and keeps the rest`() throws {
            let rate = try `Signal Tests`.rate()
            let base = try Signal(rate: rate, channels: 1, samples: [1, 2, 3, 4])
            let other = try Signal(rate: rate, channels: 1, samples: [10, 20])
            #expect(try base.mixed(with: other, at: 1).samples == [1, 12, 23, 4])
            #expect(try base.mixed(with: other, at: 3).samples == [1, 2, 3, 14, 20])
            #expect(try base.mixed(with: other, at: 4).samples == [1, 2, 3, 4, 10, 20])
            #expect(try base.mixed(with: other, at: 6).samples == [1, 2, 3, 4, 0, 0, 10, 20])
            #expect(try base.overlaid(with: other, at: 5, gap: -1) { $0 * $1 }.samples == [1, 2, 3, 4, -1, 10, 20])
            #expect(try base.overlaid(with: other, at: 0, gap: 0) { $0 * $1 }.samples == [10, 40, 3, 4])
        }

        @Test
        func `Mixing two signals from tick zero is the same either way round`() throws {
            let first = try `Signal Tests`.stereo(5)
            let second = try `Signal Tests`.stereo(3, from: 40)
            #expect(try first.mixed(with: second) == second.mixed(with: first))
        }

        @Test
        func `Mixing with silence changes nothing, and mixing over silence places a signal`() throws {
            let signal = try `Signal Tests`.stereo(3)
            let silence = try Signal<Int>.silence(rate: signal.rate, channels: 2, count: 3)
            #expect(try signal.mixed(with: silence) == signal)
            let placed = try Signal<Int>.silence(rate: signal.rate, channels: 2, count: 0).mixed(with: signal, at: 2)
            #expect(try placed == signal.padded(before: 2, with: 0))
        }

        @Test
        func `Signals of different rates or channels do not mix`() throws {
            let signal = try `Signal Tests`.stereo(3)
            let slower = try Signal(rate: `Signal Tests`.rate(44100), channels: 2, samples: signal.samples)
            let mono = try Signal(rate: signal.rate, channels: 1, samples: [1])
            #expect(throws: Signal<Int>.Error.rate) { try signal.mixed(with: slower) }
            #expect(throws: Signal<Int>.Error.channels) { try signal.mixed(with: mono) }
        }

        @Test
        func `Scaling multiplies every sample, and the peak is the largest magnitude`() throws {
            let signal = try Signal(rate: `Signal Tests`.rate(), channels: 2, samples: [0.5, -0.75, 0.25, 0.125])
            #expect(signal.peak == 0.75)
            #expect(signal.scaled(by: -2).samples == [-1, 1.5, -0.5, -0.25])
            #expect(signal.scaled(by: 2).peak == 1.5)
            #expect(try Signal<Double>.silence(rate: signal.rate, channels: 2, count: 0).peak == 0)
        }
    }
}
