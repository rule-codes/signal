// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "signal",
    platforms: [.macOS(.v27), .iOS(.v27), .tvOS(.v27), .watchOS(.v27), .visionOS(.v27)],
    products: [.library(name: "Signal", targets: ["Signal"])],
    dependencies: [
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/ordinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/rate", branch: "main"),
        .package(url: "https://github.com/rule-codes/rational", branch: "main"),
        .package(url: "https://github.com/rule-codes/trigonometry", branch: "main"),
        .package(url: "https://github.com/rule-codes/numeric", branch: "main"),
        .package(url: "https://github.com/rule-codes/pitch", branch: "main"),
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
        .package(url: "https://github.com/rule-codes/waveform", branch: "main"),
        .package(url: "https://github.com/rule-codes/sample", branch: "main"),
        .package(url: "https://github.com/rule-codes/fourier", branch: "main"),
        .package(url: "https://github.com/rule-codes/random", branch: "main"),
    ],
    targets: [
        .target(
            name: "Signal",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Ordinal", package: "ordinal"),
                .product(name: "Rate", package: "rate"),
                .product(name: "Rational", package: "rational"),
                .product(name: "Trigonometry", package: "trigonometry"),
                .product(name: "Numeric", package: "numeric"),
                .product(name: "Pitch", package: "pitch"),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions"),
                .product(name: "Waveform", package: "waveform"),
                .product(name: "Sample", package: "sample"),
                .product(name: "Fourier", package: "fourier"),
            ]
        ),
        .testTarget(
            name: "Signal Tests",
            dependencies: [
                .target(name: "Signal"),
                .product(name: "Numeric", package: "numeric"),
                .product(name: "Pitch", package: "pitch"),
                .product(name: "Rational", package: "rational"),
                .product(name: "Random", package: "random"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
