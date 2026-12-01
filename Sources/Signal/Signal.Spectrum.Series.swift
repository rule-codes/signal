extension Signal.Spectrum {
    /// The partials of a stiff string located in a spectrum: the n-th is near n × f₀ × √(1 + B n²), f₀ the
    /// fundamental and B the inharmonicity.
    public struct Series {
        /// Each partial's frequency, from the first.
        public let frequencies: [Sample]
        /// Whether each partial stood clear in the spectrum; one that did not is where the series put it.
        public let clear: [Bool]
        /// f₀ of the series fitted to the clear partials.
        public let fundamental: Sample
        /// B of the series fitted to the clear partials; zero for a series of fewer than three.
        public let inharmonicity: Sample

        @inlinable
        public init(frequencies: [Sample], clear: [Bool], fundamental: Sample, inharmonicity: Sample) {
            self.frequencies = frequencies
            self.clear = clear
            self.fundamental = fundamental
            self.inharmonicity = inharmonicity
        }
    }
}

extension Signal.Spectrum.Series: Equatable {}
extension Signal.Spectrum.Series: Sendable where Sample: Sendable {}

extension Signal.Spectrum.Series {
    /// Where the fitted series puts the `n`-th partial, the fundamental being the first: n × f₀ × √(1 + B n²).
    @inlinable
    public func frequency(of n: Cardinal) -> Sample {
        let n = Sample(Int(bitPattern: n))
        return n * fundamental * (1 + inharmonicity * n * n).squareRoot()
    }
}
