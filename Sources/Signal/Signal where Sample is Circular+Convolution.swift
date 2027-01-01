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
        let total = try Self.shape(channels: channels, count: Cardinal(UInt(bitPattern: length))).total
        var result = [Sample](repeating: 0, count: total)
        guard whole > 0 else { return Self(rate: rate, wide: wide, storage: result) }
        for channel in 0..<wide {
            let sums = try Self.convolution(column(channel), kernel.column(kernel.wide == 1 ? 0 : channel))
            for (index, sum) in Swift.zip(Swift.stride(from: channel, to: total, by: wide), sums.dropFirst(first)) { result[index] = sum }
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
            let sums = try Self.convolution(column(channel), other.column(channel).reversed())
            for (index, sum) in sums.enumerated() where index < values.count { values[index] += sum }
        }
        return Correlation(rate: rate, lead: Cardinal(UInt(bitPattern: other.long - 1)), values: values)
    }
}

extension Signal where Sample: BinaryFloatingPoint & Trigonometry.Circular & Sendable {
    @usableFromInline
    internal static var changeover: Int { 48 }

    @inlinable
    internal static func convolution(_ one: [Sample], _ other: [Sample]) throws(Error) -> [Sample] {
        let (long, short) = one.count < other.count ? (other, one) : (one, other)
        guard short.count >= changeover else { return summed(long, short) }
        return try counted { () throws(Fourier.Error) in try transformed(long, short) }
    }

    @inlinable
    internal static func counted<Result>(_ body: () throws(Fourier.Error) -> Result) throws(Error) -> Result {
        do throws(Fourier.Error) { return try body() } catch { throw .count }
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
        let spare = size - short.count
        let step = spare + 1
        let transform = try Fourier.Transform<Sample>(count: Cardinal(UInt(bitPattern: size)))
        let response = try transform.forward(short.map { Complex.Number($0) } + repeatElement(.zero, count: spare))
        var result = [Sample](repeating: 0, count: whole)
        for start in Swift.stride(from: 0, to: long.count, by: 2 * step) {
            let middle = start + step
            var block: [Complex.Number<Sample>] = []
            block.reserveCapacity(size)
            for tick in start..<Swift.min(middle, long.count) {
                let next = tick + step
                block.append(Complex.Number(long[tick], next < long.count ? long[next] : 0))
            }
            while block.count < size { block.append(.zero) }
            block = try transform.forward(block)
            for (bin, factor) in response.enumerated() where bin < block.count { block[bin] *= factor }
            block = try transform.inverse(block)
            for (tick, sum) in Swift.zip(result.indices.dropFirst(start), block) { result[tick] += sum.real.value }
            for (tick, sum) in Swift.zip(result.indices.dropFirst(middle), block) { result[tick] += sum.imaginary.value }
        }
        return result
    }
}
