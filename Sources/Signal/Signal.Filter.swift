extension Signal {
    /// What a state-variable filter passes: the low frequencies, a band around its cutoff, or the high ones.
    public enum Filter: Sendable, Hashable, CaseIterable {
        case low
        case band
        case high
    }
}
