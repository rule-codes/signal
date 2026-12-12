public struct Signal<Sample> {
    public let rate: Rate
    public let channels: Cardinal
    @usableFromInline
    internal var storage: [Sample]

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
    @inlinable
    public init(rate: Rate, channels: Cardinal, count: Cardinal, repeating sample: Sample) throws(Error) {
        let wide = Int(bitPattern: channels)
        let long = Int(bitPattern: count)
        guard wide > 0 else { throw .channels }
        let (total, overflow) = wide.multipliedReportingOverflow(by: long)
        guard !overflow, long >= 0 else { throw .count }
        self.init(rate: rate, wide: wide, storage: [Sample](repeating: sample, count: total))
    }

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
    @inlinable
    public var count: Cardinal { Cardinal(UInt(long)) }

    @inlinable
    public var isEmpty: Bool { storage.isEmpty }

    @inlinable
    public var samples: [Sample] { storage }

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

    @inlinable
    public func channel(_ channel: Ordinal) -> [Sample] {
        precondition(channel < Ordinal(channels), "A channel lies inside its signal")
        let offset = Int(bitPattern: channel)
        return (0..<long).map { storage[$0 * wide + offset] }
    }
}

extension Signal {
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
    @inlinable
    public func cropped(from start: Ordinal, count: Cardinal) throws(Error) -> Self {
        let first = Int(bitPattern: start)
        let length = Int(bitPattern: count)
        guard first >= 0, length >= 0, first <= long, length <= long - first else { throw .bounds }
        return Self(rate: rate, wide: wide, storage: Array(storage[(first * wide)..<((first + length) * wide)]))
    }

    @inlinable
    public func padded(before: Cardinal = .zero, after: Cardinal = .zero, with sample: Sample) throws(Error) -> Self {
        let front = Int(bitPattern: before)
        let back = Int(bitPattern: after)
        guard front >= 0, back >= 0 else { throw .count }
        let (ticks, first) = front.addingReportingOverflow(back)
        let (total, second) = ticks.addingReportingOverflow(long)
        guard !first, !second, !total.multipliedReportingOverflow(by: wide).overflow else { throw .count }
        var result: [Sample] = []
        result.reserveCapacity(total * wide)
        result.append(contentsOf: repeatElement(sample, count: front * wide))
        result.append(contentsOf: storage)
        result.append(contentsOf: repeatElement(sample, count: back * wide))
        return Self(rate: rate, wide: wide, storage: result)
    }

    @inlinable
    public func appending(_ other: Self) throws(Error) -> Self {
        guard rate == other.rate else { throw .rate }
        guard channels == other.channels else { throw .channels }
        return Self(rate: rate, wide: wide, storage: storage + other.storage)
    }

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
        var result: [Sample] = []
        result.reserveCapacity(Swift.max(storage.count, end * wide))
        result.append(contentsOf: storage)
        if first > long {
            result.append(contentsOf: repeatElement(gap, count: (first - long) * wide))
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
