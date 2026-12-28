extension Signal.Spectrum {
    public struct Peak {
        public let frequency: Sample
        public let level: Signal.Decibel

        @inlinable
        public init(frequency: Sample, level: Signal.Decibel) {
            self.frequency = frequency
            self.level = level
        }
    }
}

extension Signal.Spectrum.Peak: Equatable {}
extension Signal.Spectrum.Peak: Sendable where Sample: Sendable {}

extension Signal.Spectrum {
    public func peaks(strongest count: Cardinal, above floor: Signal.Decibel? = nil) -> [Peak] {
        let width = frequency(of: 1)
        var found: [Peak] = []
        for bin in levels.indices where bin > 0 && bin < levels.endIndex - 1 {
            let (left, centre, right) = (levels[bin - 1].value, levels[bin].value, levels[bin + 1].value)
            guard centre > left, centre >= right else { continue }
            let bend = left - (centre + centre) + right
            let offset = bend < 0 ? (left - right) / (bend + bend) : 0
            let peak = Peak(frequency: (Sample(bin) + offset) * width, level: Signal.Decibel(centre - (left - right) * offset / 4))
            if let floor, peak.level < floor { continue }
            found.append(peak)
        }
        found.sort { $0.level > $1.level }
        return Array(found.prefix(Signal.whole(count)))
    }
}
