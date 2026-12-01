/// A stretch of samples taken at a steady rate, on one or more channels of equal length.
///
/// Tick `index` of the signal is tick `index` of its rate: it starts at `rate.start(of: index)`.
/// Samples are stored tick by tick, each tick's channels together.
public struct Signal<Sample> {
    public let rate: Rate
    public let channels: Cardinal
    @usableFromInline
    internal var storage: [Sample]

    /// Fails with `.channels` for no channels and with `.count` when the samples do not fill every channel equally.
    @inlinable
    public init(rate: Rate, channels: Cardinal, samples: [Sample]) throws(Error) {
        let wide = Int(bitPattern: channels)
        guard wide > 0 else { throw .channels }
        guard samples.count % wide == 0 else { throw .count }
        self.rate = rate
        self.channels = channels
        self.storage = samples
    }
}

extension Signal: Equatable where Sample: Equatable {}
extension Signal: Hashable where Sample: Hashable {}
extension Signal: Sendable where Sample: Sendable {}

extension Signal {
    @usableFromInline
    internal var wide: Int { Int(bitPattern: channels) }

    @usableFromInline
    internal var long: Int { storage.count / wide }

    @usableFromInline
    internal init(rate: Rate, wide: Int, storage: [Sample]) {
        self.rate = rate
        self.channels = Cardinal(UInt(wide))
        self.storage = storage
    }

    @usableFromInline
    internal static func filled<Failure: Swift::Error>(
        rate: Rate,
        wide: Int,
        long: Int,
        _ sample: (_ tick: Int, _ channel: Int) throws(Failure) -> Sample
    ) throws(Failure) -> Self {
        var storage: [Sample] = []
        storage.reserveCapacity(wide * long)
        for tick in 0..<long {
            for channel in 0..<wide {
                storage.append(try sample(tick, channel))
            }
        }
        return Self(rate: rate, wide: wide, storage: storage)
    }
}

extension Signal {
    /// `count` ticks of the same sample on every channel. Fails with `.channels` for no channels.
    @inlinable
    public init(rate: Rate, channels: Cardinal, count: Cardinal, repeating sample: Sample) throws(Error) {
        let wide = Int(bitPattern: channels)
        let long = Int(bitPattern: count)
        guard wide > 0 else { throw .channels }
        let (total, overflow) = wide.multipliedReportingOverflow(by: long)
        guard !overflow, long >= 0 else { throw .count }
        self.init(rate: rate, wide: wide, storage: [Sample](repeating: sample, count: total))
    }

    /// `count` ticks, each sample computed from its tick and channel, tick by tick.
    /// Fails with `.channels` for no channels.
    @inlinable
    public init(
        rate: Rate,
        channels: Cardinal,
        count: Cardinal,
        _ sample: (_ tick: Ordinal, _ channel: Ordinal) -> Sample
    ) throws(Error) {
        let wide = Int(bitPattern: channels)
        let long = Int(bitPattern: count)
        guard wide > 0 else { throw .channels }
        guard long >= 0, !wide.multipliedReportingOverflow(by: long).overflow else { throw .count }
        self = Self.filled(rate: rate, wide: wide, long: long) { tick, channel in
            sample(Ordinal(UInt(tick)), Ordinal(UInt(channel)))
        }
    }

    /// One array of samples per channel. Fails with `.channels` for no channels and with `.count` when
    /// the channels differ in length.
    @inlinable
    public init(rate: Rate, channels: [[Sample]]) throws(Error) {
        guard let first = channels.first else { throw .channels }
        guard channels.allSatisfy({ $0.count == first.count }) else { throw .count }
        self = Self.filled(rate: rate, wide: channels.count, long: first.count) { tick, channel in
            channels[channel][tick]
        }
    }
}

extension Signal {
    /// The number of ticks, which every channel has.
    @inlinable
    public var count: Cardinal { Cardinal(UInt(long)) }

    @inlinable
    public var isEmpty: Bool { storage.isEmpty }

    /// Every sample, tick by tick, each tick's channels together.
    @inlinable
    public var samples: [Sample] { storage }

    /// How long the signal lasts: its number of ticks times the rate's period.
    @inlinable
    public var duration: Rational { rate.start(of: Integer(long)) }

    @inlinable
    public subscript(tick tick: Ordinal, channel channel: Ordinal) -> Sample {
        get {
            precondition(tick < Ordinal(count) && channel < Ordinal(channels), "A sample position lies inside its signal")
            let row = Int(bitPattern: tick)
            let column = Int(bitPattern: channel)
            return storage[row * wide + column]
        }
        set {
            precondition(tick < Ordinal(count) && channel < Ordinal(channels), "A sample position lies inside its signal")
            let row = Int(bitPattern: tick)
            let column = Int(bitPattern: channel)
            storage[row * wide + column] = newValue
        }
    }

    /// One channel's samples in tick order.
    @inlinable
    public func channel(_ channel: Ordinal) -> [Sample] {
        precondition(channel < Ordinal(channels), "A channel lies inside its signal")
        let offset = Int(bitPattern: channel)
        return (0..<long).map { storage[$0 * wide + offset] }
    }
}

extension Signal {
    /// The same signal with every sample replaced by what `transform` makes of it.
    @inlinable
    public func map<Result, Failure: Swift::Error>(
        _ transform: (Sample) throws(Failure) -> Result
    ) throws(Failure) -> Signal<Result> {
        var result: [Result] = []
        result.reserveCapacity(storage.count)
        for sample in storage {
            result.append(try transform(sample))
        }
        return Signal<Result>(rate: rate, wide: wide, storage: result)
    }

    /// Two signals of one rate, one number of channels and one length, combined sample by sample.
    /// Fails with `.rate`, `.channels` or `.count`, checked in that order.
    @inlinable
    public func zip<Other, Result>(
        _ other: Signal<Other>,
        _ combine: (Sample, Other) -> Result
    ) throws(Error) -> Signal<Result> {
        guard rate == other.rate else { throw .rate }
        guard channels == other.channels else { throw .channels }
        guard storage.count == other.storage.count else { throw .count }
        var result: [Result] = []
        result.reserveCapacity(storage.count)
        for index in storage.indices {
            result.append(combine(storage[index], other.storage[index]))
        }
        return Signal<Result>(rate: rate, wide: wide, storage: result)
    }
}

extension Signal {
    /// `count` ticks from tick `start` on. Fails with `.bounds` when the stretch reaches outside the signal.
    @inlinable
    public func cropped(from start: Ordinal, count: Cardinal) throws(Error) -> Self {
        let first = Int(bitPattern: start)
        let length = Int(bitPattern: count)
        guard first >= 0, length >= 0, first <= long, length <= long - first else { throw .bounds }
        return Self(rate: rate, wide: wide, storage: Array(storage[(first * wide)..<((first + length) * wide)]))
    }

    /// The signal with `before` ticks of `sample` in front of it and `after` ticks of it behind.
    /// Fails with `.count` when the result would be too long to hold.
    @inlinable
    public func padded(before: Cardinal = .zero, after: Cardinal = .zero, with sample: Sample) throws(Error) -> Self {
        let front = Int(bitPattern: before)
        let back = Int(bitPattern: after)
        guard front >= 0, back >= 0 else { throw .count }
        let (ticks, first) = front.addingReportingOverflow(back)
        let (total, second) = ticks.addingReportingOverflow(long)
        guard !first, !second, !total.multipliedReportingOverflow(by: wide).overflow else { throw .count }
        var result = [Sample](repeating: sample, count: front * wide)
        result.reserveCapacity(total * wide)
        result.append(contentsOf: storage)
        result.append(contentsOf: [Sample](repeating: sample, count: back * wide))
        return Self(rate: rate, wide: wide, storage: result)
    }

    /// This signal followed at once by `other`. Fails with `.rate` or `.channels`, checked in that order.
    @inlinable
    public func appending(_ other: Self) throws(Error) -> Self {
        guard rate == other.rate else { throw .rate }
        guard channels == other.channels else { throw .channels }
        return Self(rate: rate, wide: wide, storage: storage + other.storage)
    }

    /// This signal with `other` laid over it from tick `start` on.
    ///
    /// Where both have a sample the result is `combine` of the two; where only one has, it is that one's;
    /// where neither has, between the end of this signal and a later `start`, it is `gap`. The result ends
    /// where the later of the two ends. Fails with `.rate` or `.channels`, checked in that order, and with
    /// `.count` when the result would be too long to hold.
    @inlinable
    public func overlaid(
        with other: Self,
        at start: Ordinal,
        gap: Sample,
        _ combine: (Sample, Sample) -> Sample
    ) throws(Error) -> Self {
        guard rate == other.rate else { throw .rate }
        guard channels == other.channels else { throw .channels }
        let first = Int(bitPattern: start)
        guard first >= 0 else { throw .count }
        let (end, overflow) = first.addingReportingOverflow(other.long)
        guard !overflow, !end.multipliedReportingOverflow(by: wide).overflow else { throw .count }
        var result = storage
        if first > long {
            result.append(contentsOf: [Sample](repeating: gap, count: (first - long) * wide))
        }
        let offset = first * wide
        for index in other.storage.indices {
            if offset + index < result.count {
                result[offset + index] = combine(result[offset + index], other.storage[index])
            } else {
                result.append(other.storage[index])
            }
        }
        return Self(rate: rate, wide: wide, storage: result)
    }
}

extension Signal {
    /// The signal played again and again from its start until it is `count` ticks long, and cut there; a `count`
    /// shorter than the signal cuts it there. Fails with `.count` for an empty signal looped to any ticks.
    @inlinable
    public func looped(to count: Cardinal) throws(Error) -> Self {
        let length = Int(bitPattern: count)
        guard length >= 0, !length.multipliedReportingOverflow(by: wide).overflow else { throw .count }
        guard length > 0 else { return Self(rate: rate, wide: wide, storage: []) }
        guard long > 0 else { throw .count }
        var result: [Sample] = []
        result.reserveCapacity(length * wide)
        while result.count < length * wide {
            result.append(contentsOf: storage.prefix(length * wide - result.count))
        }
        return Self(rate: rate, wide: wide, storage: result)
    }
}
