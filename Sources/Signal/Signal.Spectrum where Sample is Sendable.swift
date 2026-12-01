internal import Sample

/// swift-sample's namespace, named apart from the signal's `Sample` parameter.
internal typealias Statistics = Sample

extension Signal.Spectrum where Sample: Sendable {
    /// The partials of a stiff string with fundamental near `fundamental`, located up to `top`.
    ///
    /// Partial n is looked for at n times a ratio: the last clear partial's frequency over its number, or, once
    /// three partials are clear (the fundamental given counting as the first), √(a + c n²) of the least-squares line
    /// (f / m)² = a + c m² through the clear partials m, with c at least zero, so the series follows a stiff string's
    /// stretch. The search runs ±¼ fundamental around that guess; the loudest bin there, moved between bins by a
    /// parabola through it and its neighbours when they bend down, is the partial, and it is clear when it stands
    /// 10 dB over the median (the upper of the two middle ones for an even count) of the bins ±½ fundamental around
    /// the guess. A partial that is not clear is put at the guess. The search ends at the first guess above `top` or past the last bin.
    public func series(fundamental: Sample, through top: Sample) -> Series {
        let width = frequency(of: 1)
        var found: [Sample] = []
        var clear: [Bool] = []
        var clearPartials: [(number: Int, frequency: Sample)] = [(1, fundamental)]
        var number = 1
        while true {
            let ratio = Self.ratio(of: number, from: clearPartials)
            let guess = Sample(number) * ratio
            guard guess <= Swift.min(top, frequency(of: Ordinal(UInt(levels.count)))), ratio > 0 else { break }
            let low = bin(from: guess - fundamental / 4)
            let high = bin(from: guess + fundamental / 4)
            var located = guess
            var standing = false
            if low < high {
                let window = levels[low..<high]
                let peak = window.indices.reduce(low) { levels[$1].value > levels[$0].value ? $1 : $0 }
                located = Sample(peak) * width
                if peak > 0, peak + 1 < levels.count {
                    let left = levels[peak - 1].value
                    let centre = levels[peak].value
                    let right = levels[peak + 1].value
                    let bend = left - 2 * centre + right
                    if bend < 0 { located += (left - right) / (2 * bend) * width }
                }
                let around = levels[bin(from: guess - fundamental / 2)..<bin(from: guess + fundamental / 2)].map(\.value)
                if let median = Statistics.Batch(around).median, levels[peak].value > median + 10 {
                    standing = true
                    clearPartials.append((number, located))
                }
            }
            found.append(standing ? located : guess)
            clear.append(standing)
            number += 1
        }
        let (fitted, stiffness) = Self.fit(clearPartials)
        return Series(frequencies: found, clear: clear, fundamental: fitted, inharmonicity: stiffness)
    }

    @usableFromInline
    internal static func ratio(of number: Int, from partials: [(number: Int, frequency: Sample)]) -> Sample {
        guard partials.count >= 3, let line = line(through: partials) else {
            return partials.last.map { $0.frequency / Sample($0.number) } ?? 0
        }
        let n = Double(number)
        return Sample(Swift.max(line.a + line.c * n * n, 1e-9).squareRoot())
    }

    @usableFromInline
    internal static func fit(_ partials: [(number: Int, frequency: Sample)]) -> (fundamental: Sample, inharmonicity: Sample) {
        guard partials.count >= 3, let line = line(through: partials), line.a > 0 else {
            return (partials.last.map { $0.frequency / Sample($0.number) } ?? 0, 0)
        }
        return (Sample(line.a.squareRoot()), Sample(line.c / line.a))
    }

    /// The line (f / m)² = a + c m² through the partials by least squares, with c at least zero.
    @usableFromInline
    internal static func line(through partials: [(number: Int, frequency: Sample)]) -> (a: Double, c: Double)? {
        let points = partials.map { partial in
            let m = Double(partial.number)
            let ratio = Double(partial.frequency) / m
            return (x: m * m, y: ratio * ratio)
        }
        do throws(Statistics.Regression.Error) {
            let fit = try Statistics.Regression.linear(points)
            return (fit.intercept, Swift.max(fit.slope, 0))
        } catch {
            return nil
        }
    }
}
