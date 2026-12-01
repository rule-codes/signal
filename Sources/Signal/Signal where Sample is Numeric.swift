extension Signal where Sample: Numeric {
    /// Every sample multiplied by `factor`.
    @inlinable
    public func scaled(by factor: Sample) -> Self {
        map { $0 * factor }
    }

    /// The largest magnitude of any sample; zero for a signal of no ticks.
    @inlinable
    public var peak: Sample.Magnitude {
        storage.reduce(into: Sample.Magnitude.zero) { peak, sample in
            if sample.magnitude > peak { peak = sample.magnitude }
        }
    }
}
