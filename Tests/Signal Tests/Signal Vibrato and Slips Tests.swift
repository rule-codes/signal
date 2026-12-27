import Numeric
import Rational
import Signal
import Testing

extension `Signal Tests` {
    @Suite
    struct `Vibrato and Slips` {
        static func seconds(_ thousandths: Int) throws -> Rational {
            try Rational(numerator: Integer(thousandths), denominator: 1000)
        }

        static func bursts(at offsets: [Int], period: Int, periods: Int) throws -> Signal<Double> {
            var samples = (0..<(period * periods)).map { 0.25 * Double.math.sin(2 * Double.pi * Double($0) / Double(period)) }
            for index in 0..<periods {
                for offset in offsets {
                    for step in 0..<16 { samples[index * period + offset + step] += step.isMultiple(of: 2) ? 0.5 : -0.5 }
                }
            }
            return try Signal(rate: Rate(Integer(48_000)), channels: 1, samples: samples)
        }

        @Test
        func `A vibrato of 6 Hz and 20 cents is found in every window, with little left`() throws {
            let tone = try `Signal Tests`.Measures.tone(220, seconds: 1.6, cents: { 20 * Double.math.sin(2 * Double.pi * 6 * $0) })
            let track = try tone.intonation(of: 220, from: Self.seconds(100), to: Self.seconds(1500), every: Self.seconds(10))
            let windows = track.vibrato(window: try Self.seconds(500), every: try Self.seconds(250))
            #expect(windows.count >= 4)
            for window in windows {
                #expect(Swift.abs(window.rate - 6) < 0.3)
                #expect(Swift.abs(window.depth - 20) < 2)
                #expect(window.unrest < 10)
            }
        }

        @Test
        func `A drifting pitch with no vibrato has a small depth and a straight line taken off`() throws {
            let tone = try `Signal Tests`.Measures.tone(220, seconds: 1.6, cents: { 30 * $0 })
            let track = try tone.intonation(of: 220, from: Self.seconds(100), to: Self.seconds(1500), every: Self.seconds(10))
            let windows = track.vibrato(window: try Self.seconds(500), every: try Self.seconds(500))
            #expect(!windows.isEmpty)
            #expect(windows.allSatisfy { $0.depth < 2 })
        }

        @Test
        func `One burst in each period is one slip, and two are a split`() throws {
            let single = try Self.bursts(at: [30], period: 200, periods: 20)
            let one = try single.slips(of: 240, from: .zero, to: Self.seconds(400))
            #expect(one.periods >= Cardinal(19))
            #expect(one.split == Cardinal.zero)
            #expect(one.shares.count >= 19)
            #expect(one.shares.allSatisfy { $0 > 0.95 })
            let double = try Self.bursts(at: [30, 130], period: 200, periods: 20)
            let two = try double.slips(of: 240, from: .zero, to: Self.seconds(400))
            #expect(two.shares.count >= 19 && two.split == Cardinal(UInt(two.shares.count)))
            #expect(two.shares.allSatisfy { Swift.abs($0 - 0.5) < 0.1 })
        }

        @Test
        func `A pure tone has no energy above 8 kHz to slip`() throws {
            let tone = try Self.bursts(at: [], period: 200, periods: 20)
            let none = try tone.slips(of: 240, from: Self.seconds(20), to: Self.seconds(400))
            #expect(none.split == Cardinal.zero)
            #expect(none.shares.isEmpty)
        }

        @Test
        func `A stretch of no length has no periods to slip`() throws {
            let tone = try Self.bursts(at: [30], period: 200, periods: 20)
            let none = try tone.slips(of: 240, from: Self.seconds(20), to: Self.seconds(20))
            #expect(none.periods == Cardinal.zero)
            #expect(none.split == Cardinal.zero)
            #expect(none.shares.isEmpty)
        }
    }
}
