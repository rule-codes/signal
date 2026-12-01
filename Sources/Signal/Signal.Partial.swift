extension Signal {
    /// One sine of a tone: its frequency, its amplitude, how fast it dies away and when it starts.
    ///
    /// Times are in the unit the signal's rate is per, a second for sound, and the frequency is in cycles per that
    /// unit. From its onset the partial is amplitude × e^(−time / decay) × the sine of its phase; with a glide its
    /// frequency starts elsewhere and settles on `frequency`.
    public struct Partial: Hashable, Sendable {
        public var frequency: Double
        public var amplitude: Double
        /// The time to fall to 1/e of the amplitude. Infinity keeps it whole.
        public var decay: Double
        /// When the partial starts, from the tone's start.
        public var onset: Double
        /// Where the frequency starts, if not on `frequency`.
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
