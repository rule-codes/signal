extension Signal {
    public enum Error: Swift.Error, Hashable, Sendable {
        case channels
        case count
        case rate
        case bounds
    }
}
