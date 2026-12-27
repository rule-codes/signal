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
    internal var wide: Int {
        let count = Int(bitPattern: channels)
        return count > 0 ? count : 1
    }

    @usableFromInline
    internal var long: Int { storage.count / wide }

    @usableFromInline
    internal init(rate: Rate, wide: Int, storage: [Sample]) {
        self.rate = rate
        self.channels = Cardinal(UInt(bitPattern: wide))
        self.storage = storage
    }

    @usableFromInline
    internal static func shape(channels: Cardinal, count: Cardinal) throws(Error) -> (wide: Int, long: Int, total: Int) {
        guard let wide = Int(exactly: channels), wide > 0 else { throw .channels }
        guard let long = Int(exactly: count), long >= 0 else { throw .count }
        let (total, overflow) = wide.multipliedReportingOverflow(by: long)
        guard !overflow, total >= 0 else { throw .count }
        return (wide, long, total)
    }

    @inlinable
    @inline(__always)
    internal func rows<Result>(_ body: (ArraySlice<Sample>) -> Result) -> [Result] {
        let wide = wide
        return places(of: 0).map { body(storage[$0..<$0 + wide]) }
    }

    @inlinable
    internal func places(of channel: Int) -> StrideTo<Int> { Swift.stride(from: channel, to: storage.count, by: wide) }

    @usableFromInline
    internal static func whole(_ count: Cardinal) -> Int {
        let whole = Int(clamping: count)
        return whole > 0 ? whole : 0
    }

    @inlinable
    internal func column(_ offset: Int) -> [Sample] {
        var result: [Sample] = []
        result.reserveCapacity(long)
        for index in places(of: offset) { result.append(storage[index]) }
        return result
    }
}

extension Signal {
    @inlinable
    public init(rate: Rate, channels: Cardinal, count: Cardinal, repeating sample: Sample) throws(Error) {
        let shape = try Self.shape(channels: channels, count: count)
        self.init(rate: rate, wide: shape.wide, storage: [Sample](repeating: sample, count: shape.total))
    }

    @inlinable
    public init(
        rate: Rate,
        channels: Cardinal,
        count: Cardinal,
        _ sample: (_ tick: Ordinal, _ channel: Ordinal) -> Sample
    ) throws(Error) {
        let shape = try Self.shape(channels: channels, count: count)
        var storage: [Sample] = []
        storage.reserveCapacity(shape.total)
        for tick in 0..<shape.long {
            for channel in 0..<shape.wide {
                storage.append(sample(Ordinal(UInt(bitPattern: tick)), Ordinal(UInt(bitPattern: channel))))
            }
        }
        self.init(rate: rate, wide: shape.wide, storage: storage)
    }

    @inlinable
    public init(rate: Rate, channels: [[Sample]]) throws(Error) {
        guard let first = channels.first else { throw .channels }
        guard channels.allSatisfy({ $0.count == first.count }) else { throw .count }
        let shape = try Self.shape(channels: Cardinal(UInt(bitPattern: channels.count)), count: Cardinal(UInt(bitPattern: first.count)))
        var storage: [Sample] = []
        storage.reserveCapacity(shape.total)
        for tick in first.indices {
            for channel in channels { storage.append(channel[tick]) }
        }
        self.init(rate: rate, wide: shape.wide, storage: storage)
    }
}

extension Signal {
    @inlinable
    public var count: Cardinal { Cardinal(UInt(bitPattern: long)) }

    @inlinable
    public var isEmpty: Bool { storage.isEmpty }

    @inlinable
    public var samples: [Sample] { storage }

    @inlinable
    public var duration: Rational { rate.start(of: Integer(long)) }

    @inlinable
    public subscript(tick tick: Ordinal, channel channel: Ordinal) -> Sample {
        get throws(Error) { storage[try place(tick: tick, channel: channel)] }
    }

    @inlinable
    public mutating func set(_ sample: Sample, tick: Ordinal, channel: Ordinal) throws(Error) {
        storage[try place(tick: tick, channel: channel)] = sample
    }

    @inlinable
    public func channel(_ channel: Ordinal) throws(Error) -> [Sample] {
        guard channel < Ordinal(channels) else { throw .bounds }
        return column(Int(bitPattern: channel))
    }

    @inlinable
    internal func place(tick: Ordinal, channel: Ordinal) throws(Error) -> Int {
        guard channel < Ordinal(channels) else { throw .bounds }
        let (start, overflow) = Int(bitPattern: tick).multipliedReportingOverflow(by: Int(bitPattern: channels))
        let place = start &+ Int(bitPattern: channel)
        guard !overflow, place >= 0, place < storage.count else { throw .bounds }
        return place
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
        guard let first = Int(exactly: start), let length = Int(exactly: count) else { throw .bounds }
        guard first >= 0, length >= 0, first <= long, length <= long - first else { throw .bounds }
        let from = first * wide
        return Self(rate: rate, wide: wide, storage: Array(storage[from..<from + length * wide]))
    }

    @inlinable
    public func padded(before: Cardinal = .zero, after: Cardinal = .zero, with sample: Sample) throws(Error) -> Self {
        guard let front = Int(exactly: before), let back = Int(exactly: after), front >= 0, back >= 0 else { throw .count }
        let (ticks, first) = front.addingReportingOverflow(back)
        let (sum, second) = ticks.addingReportingOverflow(long)
        let (total, third) = sum.multipliedReportingOverflow(by: wide)
        guard !first, !second, !third else { throw .count }
        var result: [Sample] = []
        result.reserveCapacity(total)
        result.append(contentsOf: held(sample, ticks: front))
        result.append(contentsOf: storage)
        result.append(contentsOf: held(sample, ticks: back))
        return Self(rate: rate, wide: wide, storage: result)
    }

    @inlinable
    internal func held(_ sample: Sample, ticks: Int) -> Repeated<Sample> { repeatElement(sample, count: ticks * wide) }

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
        guard let first = Int(exactly: start) else { throw .count }
        let (sum, overflow) = first.addingReportingOverflow(other.long)
        let (end, excess) = sum.multipliedReportingOverflow(by: wide)
        guard !overflow, !excess else { throw .count }
        var result: [Sample] = []
        result.reserveCapacity(Swift.max(storage.count, end))
        result.append(contentsOf: storage)
        if first > long { result.append(contentsOf: held(gap, ticks: first - long)) }
        var place = first * wide
        for sample in other.storage {
            if place < result.count {
                result[place] = combine(result[place], sample)
            } else {
                result.append(sample)
            }
            place += 1
        }
        return Self(rate: rate, wide: wide, storage: result)
    }
}

extension Signal {
    @inlinable
    public func looped(to count: Cardinal) throws(Error) -> Self {
        let total = try Self.shape(channels: channels, count: count).total
        guard total > 0 else { return Self(rate: rate, wide: wide, storage: []) }
        guard !storage.isEmpty else { throw .count }
        var result: [Sample] = []
        result.reserveCapacity(total)
        while result.count < total {
            result.append(contentsOf: storage.prefix(total - result.count))
        }
        return Self(rate: rate, wide: wide, storage: result)
    }
}
