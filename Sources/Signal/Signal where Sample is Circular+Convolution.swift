public import Fourier

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular & Sendable {
    @inlinable
    public func convolved(with kernel: Self, extent: Extent = .full) throws(Error) -> Self {
        guard rate == kernel.rate else { throw .rate }
        guard kernel.wide == wide || kernel.wide == 1 else { throw .channels }
        let whole = isEmpty || kernel.isEmpty ? 0 : long + kernel.long - 1
        let (first, length) =
            switch extent {
            case .full: (0, whole)
            case .own: ((kernel.long - 1) / 2, long)
            }
        var result = [Sample](repeating: 0, count: length * wide)
        guard whole > 0 else { return Self(rate: rate, wide: wide, storage: result) }
        for channel in 0..<wide {
            let shape = kernel.channel(Ordinal(UInt(kernel.wide == 1 ? 0 : channel)))
            let sums = try Self.convolution(self.channel(Ordinal(UInt(channel))), shape)
            for tick in 0..<length { result[tick * wide + channel] = sums[first + tick] }
        }
        return Self(rate: rate, wide: wide, storage: result)
    }

    @inlinable
    public func correlated(with other: Self) throws(Error) -> Correlation {
        guard rate == other.rate else { throw .rate }
        guard channels == other.channels else { throw .channels }
        guard !isEmpty, !other.isEmpty else { return Correlation(rate: rate, lead: .zero, values: []) }
        var values = [Sample](repeating: 0, count: long + other.long - 1)
        for channel in 0..<wide {
            let place = Ordinal(UInt(channel))
            let sums = try Self.convolution(self.channel(place), other.channel(place).reversed())
            for index in values.indices { values[index] += sums[index] }
        }
        return Correlation(rate: rate, lead: Cardinal(UInt(other.long - 1)), values: values)
    }
}

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular & Sendable {
    @usableFromInline
    internal static var changeover: Int { 48 }

    @inlinable
    internal static func convolution(_ one: [Sample], _ other: [Sample]) throws(Error) -> [Sample] {
        let (long, short) = one.count < other.count ? (other, one) : (one, other)
        guard short.count >= changeover else { return summed(long, short) }
        do throws(Fourier.Error) {
            return try transformed(long, short)
        } catch {
            throw .count
        }
    }

    @inlinable
    internal static func summed(_ long: [Sample], _ short: [Sample]) -> [Sample] {
        var result = [Sample](repeating: 0, count: long.count + short.count - 1)
        for (offset, weight) in short.enumerated() {
            for tick in long.indices { result[offset + tick] += weight * long[tick] }
        }
        return result
    }

    @inlinable
    internal static func transformed(_ long: [Sample], _ short: [Sample]) throws(Fourier.Error) -> [Sample] {
        let whole = long.count + short.count - 1
        var size = 1
        while size < Swift.min(whole, 4 * short.count) { size *= 2 }
        let step = size - short.count + 1
        let transform = try Fourier.Transform<Sample>(count: Cardinal(UInt(size)))
        let response = try transform.forward(short.map { Complex.Number($0) } + repeatElement(.zero, count: size - short.count))
        var result = [Sample](repeating: 0, count: whole)
        for start in Swift.stride(from: 0, to: long.count, by: 2 * step) {
            var block = [Complex.Number<Sample>](repeating: .zero, count: size)
            for tick in 0..<Swift.min(step, long.count - start) {
                let next = start + step + tick
                block[tick] = Complex.Number(long[start + tick], next < long.count ? long[next] : 0)
            }
            block = try transform.forward(block)
            for bin in block.indices { block[bin] *= response[bin] }
            block = try transform.inverse(block)
            for tick in 0..<Swift.min(size, whole - start) { result[start + tick] += block[tick].real.value }
            for tick in 0..<Swift.max(0, Swift.min(size, whole - start - step)) {
                result[start + step + tick] += block[tick].imaginary.value
            }
        }
        return result
    }
}
