internal import Numeric
internal import Sample

extension Signal where Sample: BinaryFloatingPoint {
    /// Spectra of frames taken one hop apart, each centred on a tick.
    public struct Spectrogram {
        public let rate: Rate
        /// The tick each frame is centred on.
        public let centres: [Ordinal]
        public let frames: [Spectrum]

        @inlinable
        public init(rate: Rate, centres: [Ordinal], frames: [Spectrum]) {
            self.rate = rate
            self.centres = centres
            self.frames = frames
        }
    }
}

extension Signal.Spectrogram: Equatable {}
extension Signal.Spectrogram: Sendable where Sample: Sendable {}

extension Signal.Spectrogram {
    /// Each bin's level averaged in decibels over the frames; `nil` for no frames.
    public var mean: Signal.Spectrum? {
        guard let first = frames.first else { return nil }
        let share = 1 / Sample(frames.count)
        let levels = first.levels.indices.map { bin in
            Signal.Decibel(frames.reduce(0) { $0 + $1.levels[bin].value } * share)
        }
        return Signal.Spectrum(rate: rate, count: first.count, levels: levels)
    }

    /// The level of a group of partials in each frame: 10 log₁₀ of the sum over the partials of 10^(L / 10), L the
    /// loudest bin from `frequency(1 − spread) − margin` up to the first bin at or above
    /// `frequency(1 + spread) + margin`, plus 10⁻¹⁸. One partial reads its own loudest bin.
    public func track(of partials: [Sample], spread: Sample = 0.01, margin: Sample = 3) -> [Signal.Decibel] {
        frames.map { frame in
            let power = partials.reduce(0.0) { sum, frequency in
                let low = frame.bin(from: frequency * (1 - spread) - margin)
                let high = Swift.min(frame.bin(from: frequency * (1 + spread) + margin) + 1, frame.levels.count)
                guard low < high else { return sum }
                let loudest = frame.levels[low..<high].reduce(-Sample.infinity) { Swift.max($0, $1.value) }
                return sum + Double.math.pow(10, Double(loudest) / 10)
            }
            return Signal.Decibel(Sample(10 * Double.math.log10(power + 1e-18)))
        }
    }

    /// The mean of `track(of:spread:margin:)` over the frames; `nil` for no frames.
    public func level(of partials: [Sample], spread: Sample = 0.01, margin: Sample = 3) -> Signal.Decibel? {
        let track = track(of: partials, spread: spread, margin: margin)
        guard !track.isEmpty else { return nil }
        return Signal.Decibel(track.reduce(0) { $0 + $1.value } / Sample(track.count))
    }

    /// How fast a group of partials dies away, in decibels per the unit the rate is per: the least-squares slope of
    /// `track(of:spread:margin:)` against each frame's centre in time. `nil` below two frames.
    public func slope(of partials: [Sample], spread: Sample = 0.01, margin: Sample = 3) -> Sample? {
        let track = track(of: partials, spread: spread, margin: margin)
        let hertz = rate.frequency.approximation(as: Double.self)
        let points = zip(centres, track).map { centre, level in
            (x: Double(Int(bitPattern: centre)) / hertz, y: Double(level.value))
        }
        do throws(Statistics.Regression.Error) {
            return Sample(try Statistics.Regression.linear(points).slope)
        } catch {
            return nil
        }
    }
}
