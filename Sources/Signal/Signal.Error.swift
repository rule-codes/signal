extension Signal {
    public enum Error: Swift.Error, Hashable, Sendable {
        /// No channels, or two signals with different numbers of channels.
        case channels
        /// A number of samples that does not fill every channel equally, or two signals of different lengths.
        case count
        /// Two signals at different rates.
        case rate
        /// A stretch that reaches outside the signal.
        case bounds
    }
}
