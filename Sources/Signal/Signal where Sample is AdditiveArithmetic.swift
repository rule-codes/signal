extension Signal where Sample: AdditiveArithmetic {
    @inlinable
    public static func silence(rate: Rate, channels: Cardinal, count: Cardinal) throws(Error) -> Self {
        try Self(rate: rate, channels: channels, count: count, repeating: .zero)
    }

    @inlinable
    public func fitted(to count: Cardinal) throws(Error) -> Self {
        guard let length = Int(exactly: count), length > long else { return try cropped(from: 0, count: count) }
        return try padded(after: Cardinal(UInt(bitPattern: length - long)), with: .zero)
    }

    @inlinable
    public func mixed(with other: Self, at start: Ordinal = 0) throws(Error) -> Self {
        try overlaid(with: other, at: start, gap: .zero) { $0 + $1 }
    }

    @inlinable
    public func mixed(with other: Self, starting instant: Rational) throws(Error) -> Self {
        guard let tick = rate.index(at: instant).exactly(Int.self) else { throw .count }
        guard tick < 0 else { return try mixed(with: other, at: Ordinal(UInt(tick))) }
        let skipped = tick < -other.long ? other.long : -tick
        let rest = try other.cropped(
            from: Ordinal(UInt(bitPattern: skipped)),
            count: Cardinal(UInt(bitPattern: other.long - skipped))
        )
        return try mixed(with: rest, at: Ordinal.zero)
    }
}
