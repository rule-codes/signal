import Numeric
import Random
import Rational
import Signal
import Testing

@Suite
struct `Signal where Sample is Circular+Convolution Tests` {
    static func noise(_ count: Int, channels: Cardinal = 1, seed: UInt64) throws -> Signal<Double> {
        var generator = Random.Splitmix64(seed: seed)
        return try .noise(rate: Rate(Integer(48_000)), channels: channels, count: Cardinal(UInt(count)), using: &generator)
    }

    static func impulse(at tick: Int, count: Int) throws -> Signal<Double> {
        try Signal(rate: Rate(Integer(48_000)), channels: 1, count: Cardinal(UInt(count))) { place, _ in
            Int(bitPattern: place) == tick ? 1 : 0
        }
    }

    static func plain(_ one: [Double], _ other: [Double]) -> [Double] {
        (0..<(one.count + other.count)).dropLast().map { place in
            other.indices.filter { one.indices.contains(place - $0) }.reduce(0) { $0 + other[$1] * one[place - $1] }
        }
    }

    static func bound(_ one: [Double], _ other: [Double]) -> Double {
        let norms = [one, other].map { $0.reduce(0) { $0 + $1 * $1 }.squareRoot() }
        return 8 * Double.ulpOfOne * Double.math.log2(Double(one.count + other.count)) * norms[0] * norms[1]
    }

    static func distance(_ one: [Double], _ other: [Double]) -> Double {
        guard one.count == other.count else { return .infinity }
        return zip(one, other).reduce(0) { Swift.max($0, Swift.abs($1.0 - $1.1)) }
    }

    @Test(arguments: [(1, 1), (300, 7), (300, 47), (300, 48), (48, 48), (1_000, 60), (700, 512), (20, 300), (60, 300)])
    func `Every sum is the plain sum of products, for short and long kernels on both sides`(count: Int, taps: Int) throws {
        let signal = try Self.noise(count, seed: 1)
        let kernel = try Self.noise(taps, seed: 2)
        let full = try signal.convolved(with: kernel)
        let plain = Self.plain(signal.samples, kernel.samples)
        let bound = Self.bound(signal.samples, kernel.samples)
        #expect(Self.distance(full.samples, plain) <= bound)
        let own = try signal.convolved(with: kernel, extent: .own)
        #expect(own == (try full.cropped(from: Ordinal(UInt((taps - 1) / 2)), count: signal.count)))
        let correlation = try signal.correlated(with: kernel)
        #expect(Self.distance(correlation.values, Self.plain(signal.samples, kernel.samples.reversed())) <= bound)
    }

    @Test
    func `The direct and the transformed way agree: a zero after the longest direct kernel moves it to the transform`() throws {
        let signal = try Self.noise(2_000, seed: 3)
        let kernel = try Self.noise(47, seed: 4)
        let direct = try signal.convolved(with: kernel)
        let transformed = try signal.convolved(with: kernel.fitted(to: 48))
        #expect(transformed.count == 2_047)
        let distance = Self.distance(try transformed.fitted(to: direct.count).samples, direct.samples)
        #expect(distance > 0 && distance <= Self.bound(signal.samples, kernel.samples))
    }

    @Test(arguments: [1, 101])
    func `One impulse gives the signal back, and a delayed impulse delays it`(taps: Int) throws {
        let signal = try Self.noise(500, seed: 5)
        let bound = Self.bound(signal.samples, [1])
        let middle = try signal.convolved(with: Self.impulse(at: taps / 2, count: taps), extent: .own)
        #expect(Self.distance(middle.samples, signal.samples) <= bound)
        let delayed = try signal.convolved(with: Self.impulse(at: taps - 1, count: taps))
        let padded = try signal.padded(before: Cardinal(UInt(taps - 1)), with: 0)
        #expect(Self.distance(delayed.samples, padded.samples) <= bound)
    }

    @Test
    func `Each channel meets its own kernel, or the one kernel there is`() throws {
        let signal = try Self.noise(200, channels: 2, seed: 6)
        let kernel = try Self.noise(9, channels: 2, seed: 7)
        let rate = signal.rate
        func alone(_ signal: Signal<Double>, _ channel: Ordinal) throws -> Signal<Double> {
            try Signal(rate: rate, channels: 1, samples: signal.channel(channel))
        }
        let both = try signal.convolved(with: kernel)
        let one = try signal.convolved(with: alone(kernel, 0))
        for channel in [0, 1] as [Ordinal] {
            #expect(try both.channel(channel) == (try alone(signal, channel).convolved(with: alone(kernel, channel)).samples))
            #expect(try one.channel(channel) == (try alone(signal, channel).convolved(with: alone(kernel, 0)).samples))
        }
    }

    @Test
    func `Nothing to sum gives an empty whole, and silence of the signal's own length`() throws {
        let signal = try Self.noise(10, channels: 2, seed: 8)
        let empty = try signal.fitted(to: 0)
        for (one, other) in [(signal, empty), (empty, signal), (empty, empty)] {
            #expect(try one.convolved(with: other).isEmpty)
            #expect(try one.convolved(with: other, extent: .own) == one.scaled(by: 0).map { Swift.abs($0) })
            let correlation = try one.correlated(with: other)
            #expect(correlation.values.isEmpty && correlation.delay == nil)
        }
    }

    @Test
    func `Another rate or other channels are refused`() throws {
        let signal = try Self.noise(10, channels: 2, seed: 9)
        let slower = try Signal<Double>(rate: Rate(Integer(8_000)), channels: 2, samples: signal.samples)
        let three = try Self.noise(10, channels: 3, seed: 9)
        let mono = try Self.noise(10, seed: 9)
        #expect(throws: Signal<Double>.Error.rate) { try signal.convolved(with: slower) }
        #expect(throws: Signal<Double>.Error.channels) { try signal.convolved(with: three) }
        #expect(throws: Signal<Double>.Error.channels) { try mono.convolved(with: signal) }
        #expect(throws: Signal<Double>.Error.rate) { try signal.correlated(with: slower) }
        #expect(throws: Signal<Double>.Error.channels) { try signal.correlated(with: mono) }
    }

    @Test(arguments: [20, 600], [-13, 0, 137])
    func `A known delay is found again under noise, from either side`(count: Int, ticks: Int) throws {
        let sound = try Self.noise(count, channels: 2, seed: 10)
        let delay = sound.rate.start(of: Integer(ticks))
        let recording = try Self.noise(1_000, channels: 2, seed: 11).scaled(by: 0.05).mixed(with: sound, starting: delay)
        let correlation = try recording.correlated(with: sound)
        #expect(correlation.delay == delay)
        #expect(correlation.lead == Cardinal(UInt(count - 1)))
        #expect(correlation.delay(of: 0) == sound.rate.start(of: Integer(1 - count)))
        #expect(try sound.correlated(with: recording).delay == sound.rate.start(of: Integer(-ticks)))
    }

    @Test
    func `Silence agrees with nothing at any delay`() throws {
        let sound = try Self.noise(100, seed: 12)
        #expect(try sound.scaled(by: 0).correlated(with: sound).delay == nil)
    }
}
