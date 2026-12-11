extension Signal {
    public struct Partial: Hashable, Sendable {
        public var frequency: Double
        public var amplitude: Double
        public var decay: Double
        public var onset: Double
        public var glide: Glide?

        @inlinable
        public init(frequency: Double, amplitude: Double, decay: Double, onset: Double = 0, glide: Glide? = nil) {
            self.frequency = frequency
            self.amplitude = amplitude
            self.decay = decay
            self.onset = onset
            self.glide = glide
        }
    }
}
