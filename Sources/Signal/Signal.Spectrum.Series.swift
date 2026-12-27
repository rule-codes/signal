extension Signal.Spectrum {
    public struct Series {
        public let frequencies: [Sample]
        public let clear: [Bool]
        public let fundamental: Sample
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
    @inlinable
    public func frequency(of n: Cardinal) -> Sample {
        let n = Sample(Int(bitPattern: n))
        let whole: Sample = 1
        return n * fundamental * (whole + inharmonicity * n * n).squareRoot()
    }
}
