extension Signal where Sample: Numeric {
    @inlinable
    public func scaled(by factor: Sample) -> Self {
        map { $0 * factor }
    }

    @inlinable
    public var peak: Sample.Magnitude {
        storage.reduce(into: Sample.Magnitude.zero) { peak, sample in
            if sample.magnitude > peak { peak = sample.magnitude }
        }
    }
}
