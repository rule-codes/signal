extension Signal {
    public enum Filter: Sendable, Hashable, CaseIterable {
        case low
        case band
        case high
    }
}
