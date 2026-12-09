// swift-tools-version: 6.2
import PackageDescription

// Turns a sentence in European Portuguese ("Hoje gastei 42 euros no Continente e recebi 120 do
// freelance") or in English ("Spent £12.50 at Tesco and got paid 1,500") into money movements,
// with deterministic rules only: no AI, no clock, no network.
let package = Package(
    name: "EntryParsing",
    platforms: [
        .iOS("27.0"),
        .macOS("26.0"),
    ],
    products: [
        .library(name: "EntryParsing", targets: ["EntryParsing"]),
    ],
    targets: [
        .target(
            name: "EntryParsing",
            swiftSettings: [
                .enableUpcomingFeature("ExistentialAny"),
                .enableUpcomingFeature("MemberImportVisibility"),
            ]
        ),
        .testTarget(
            name: "EntryParsingTests",
            dependencies: ["EntryParsing"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
