extension Signal where Sample: AdditiveArithmetic {
    /// `count` ticks of zero on every channel. Fails with `.channels` for no channels.
    @inlinable
    public static func silence(rate: Rate, channels: Cardinal, count: Cardinal) throws(Error) -> Self {
        try Self(rate: rate, channels: channels, count: count, repeating: .zero)
    }

    /// This signal made `count` ticks long: padded with zero after its end, or cut after its first `count` ticks.
    /// Fails as `padded(before:after:with:)` and `cropped(from:count:)` do.
    @inlinable
    public func fitted(to count: Cardinal) throws(Error) -> Self {
        let length = Int(bitPattern: count)
        guard length > long else { return try cropped(from: 0, count: count) }
        return try padded(after: Cardinal(UInt(length - long)), with: .zero)
    }

    /// This signal with `other` added to it from tick `start` on, silent in any gap between the two.
    /// Fails as `overlaid(with:at:gap:_:)` does.
    @inlinable
    public func mixed(with other: Self, at start: Ordinal = 0) throws(Error) -> Self {
        try overlaid(with: other, at: start, gap: .zero) { $0 + $1 }
    }

    /// This signal with `other` added to it from the tick that holds `instant`, an instant in the unit the rate is
    /// per, silent in any gap between the two. Where the instant is before zero, the part of `other` before zero is
    /// left out. Fails as `mixed(with:at:)` does.
    @inlinable
    public func mixed(with other: Self, starting instant: Rational) throws(Error) -> Self {
        guard let tick = rate.index(at: instant).exactly(Int.self) else { throw .count }
        guard tick < 0 else { return try mixed(with: other, at: Ordinal(UInt(tick))) }
        let skipped = Swift.min(-tick, other.long)
        let rest = try other.cropped(from: Ordinal(UInt(skipped)), count: Cardinal(UInt(other.long - skipped)))
        return try mixed(with: rest, at: Ordinal.zero)
    }
}
