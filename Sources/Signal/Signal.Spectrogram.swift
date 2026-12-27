internal import Numeric
internal import Sample

extension Signal where Sample: BinaryFloatingPoint {
    public struct Spectrogram {
        public let rate: Rate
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
    public var mean: Signal.Spectrum? {
        guard let first = frames.first else { return nil }
        for frame in frames where frame.levels.count != first.levels.count { return nil }
        let share = 1 / Sample(frames.count)
        let levels = first.levels.indices.map { bin in
            Signal.Decibel(frames.reduce(0) { $0 + $1.levels[bin].value } * share)
        }
        return Signal.Spectrum(rate: rate, count: first.count, levels: levels)
    }

    public func track(of partials: [Sample], spread: Sample = 0.01, margin: Sample = 3) -> [Signal.Decibel] {
        let whole: Sample = 1
        return frames.map { frame in
            let power = partials.reduce(0.0) { sum, frequency in
                let low = frame.bin(from: frequency * (whole - spread) - margin)
                let high = Swift.min(frame.bin(from: frequency * (whole + spread) + margin) + 1, frame.levels.count)
                let loudest = frame.levels[low..<Swift.max(low, high)].reduce(-Sample.infinity) { Swift.max($0, $1.value) }
                return sum + Double.math.pow(10, Double(loudest) / 10)
            }
            return Signal.Decibel(Sample(10 * Double.math.log10(power + 1e-18)))
        }
    }

    public func level(of partials: [Sample], spread: Sample = 0.01, margin: Sample = 3) -> Signal.Decibel? {
        let track = track(of: partials, spread: spread, margin: margin)
        guard !track.isEmpty else { return nil }
        return Signal.Decibel(track.reduce(0) { $0 + $1.value } / Sample(track.count))
    }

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
