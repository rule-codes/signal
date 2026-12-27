internal import Numeric
public import Rational

extension Signal where Sample: BinaryFloatingPoint {
    public struct Vibrato {
        public let instant: Rational
        public let rate: Sample
        public let depth: Sample
        public let unrest: Sample

        @inlinable
        public init(instant: Rational, rate: Sample, depth: Sample, unrest: Sample) {
            self.instant = instant
            self.rate = rate
            self.depth = depth
            self.unrest = unrest
        }
    }
}

extension Signal.Vibrato: Equatable {}
extension Signal.Vibrato: Sendable where Sample: Sendable {}

extension Signal.Intonation {
    public func vibrato(window: Rational, every hop: Rational) -> [Signal.Vibrato] {
        let width = window.approximation(as: Double.self)
        let step = hop.approximation(as: Double.self)
        let instants = instants.prefix(cents.count)
        guard width > 0, step > 0, let first = instants.first, let last = instants.last else { return [] }
        let times = instants.map { $0.approximation(as: Double.self) }
        let start = first.approximation(as: Double.self)
        let end = last.approximation(as: Double.self)
        var result: [Signal.Vibrato] = []
        var from = start
        var low = 0
        while from + width <= end + 1e-9 {
            while low < times.count, times[low] < from - 1e-9 { low += 1 }
            var high = low
            while high < times.count, times[high] <= from + width + 1e-9 { high += 1 }
            if high - low >= 8, let fit = Self.fit(times.prefix(high).dropFirst(low), cents.prefix(high).dropFirst(low)) {
                let centre = from + width / 2
                let instant = instants.prefix(high).dropFirst(low).min { ($0.approximation(as: Double.self) - centre).magnitude < ($1.approximation(as: Double.self) - centre).magnitude }
                if let instant {
                    result.append(
                        Signal.Vibrato(instant: instant, rate: Sample(fit.rate), depth: Sample(fit.depth), unrest: Sample(fit.unrest))
                    )
                }
            }
            from += step
        }
        return result
    }

    internal static func fit(_ times: ArraySlice<Double>, _ cents: ArraySlice<Sample>) -> (rate: Double, depth: Double, unrest: Double)? {
        let count = Double(times.count)
        let values = cents.map { Double($0) }
        let moments = Swift.zip(times, values).reduce((t: 0.0, y: 0.0, tt: 0.0, ty: 0.0)) {
            ($0.t + $1.0, $0.y + $1.1, $0.tt + $1.0 * $1.0, $0.ty + $1.0 * $1.1)
        }
        let denominator = count * moments.tt - moments.t * moments.t
        guard denominator > 0 else { return nil }
        let slope = (count * moments.ty - moments.t * moments.y) / denominator
        let offset = (moments.y - slope * moments.t) / count
        let flat = Swift.zip(times, values).map { $1 - offset - slope * $0 }
        var best: (rate: Double, a: Double, b: Double, left: Double)?
        var rate = 3.0
        while rate <= 9.0 + 1e-9 {
            let omega = 2 * Double.pi * rate
            var ss = 0.0
            var cc = 0.0
            var sc = 0.0
            var sy = 0.0
            var cy = 0.0
            for (time, y) in Swift.zip(times, flat) {
                let s = Double.math.sin(omega * time)
                let c = Double.math.cos(omega * time)
                ss += s * s
                cc += c * c
                sc += s * c
                sy += s * y
                cy += c * y
            }
            let determinant = ss * cc - sc * sc
            if determinant > 1e-12 {
                let a = (sy * cc - cy * sc) / determinant
                let b = (cy * ss - sy * sc) / determinant
                var left = 0.0
                for (time, y) in Swift.zip(times, flat) {
                    let miss = y - a * Double.math.sin(omega * time) - b * Double.math.cos(omega * time)
                    left += miss * miss
                }
                if let held = best, held.left <= left {} else { best = (rate, a, b, left) }
            }
            rate += 0.05
        }
        guard let best else { return nil }
        let omega = 2 * Double.pi * best.rate
        let rest = Swift.zip(times, flat).map { $1 - best.a * Double.math.sin(omega * $0) - best.b * Double.math.cos(omega * $0) }
        let depth = (best.a * best.a + best.b * best.b).squareRoot()
        return Signal.spread(rest).map { (best.rate, depth, $0) }
    }
}
