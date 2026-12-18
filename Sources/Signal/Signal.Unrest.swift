extension Signal where Sample: BinaryFloatingPoint {
    public struct Unrest {
        public let level: Decibel
        public let pitch: Sample
        public let drift: Sample

        @inlinable
        public init(level: Decibel, pitch: Sample, drift: Sample) {
            self.level = level
            self.pitch = pitch
            self.drift = drift
        }
    }
}

extension Signal.Unrest: Equatable {}
extension Signal.Unrest: Sendable where Sample: Sendable {}
