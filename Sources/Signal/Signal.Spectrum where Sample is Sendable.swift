internal import Sample

internal typealias Statistics = Sample

extension Signal.Spectrum where Sample: Sendable {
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
            guard let last = partials.last else { return 0 }
            return last.frequency / Sample(last.number)
        }
        let n = Double(number)
        return Sample(Swift.max(line.a + line.c * n * n, 1e-9).squareRoot())
    }

    @usableFromInline
    internal static func fit(_ partials: [(number: Int, frequency: Sample)]) -> (fundamental: Sample, inharmonicity: Sample) {
        guard partials.count >= 3, let line = line(through: partials), line.a > 0 else {
            guard let last = partials.last else { return (0, 0) }
            return (last.frequency / Sample(last.number), 0)
        }
        return (Sample(line.a.squareRoot()), Sample(line.c / line.a))
    }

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
