// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DicyaninVFXBudget",
    platforms: [
        .visionOS(.v2),
        .iOS(.v18),
        .macOS(.v15),
    ],
    products: [
        // XCTest-free runtime layer: the budget manager, deferred-spawn queue + ECS system,
        // category config, provider protocols and fakes. Safe to link directly into the
        // shipping app target — mirrors how `ImmersiveTestingRuntime` carries no XCTest.
        .library(name: "DicyaninVFXBudget", targets: ["DicyaninVFXBudget"]),
    ],
    dependencies: [
        // Test-only: drive the budgeter headlessly with the SystemHarness / FrameClock and
        // assert scene state with ImmersiveTesting's assertions. Not linked by the runtime.
        .package(url: "https://github.com/hunterh37/ImmersiveTesting.git", from: "1.4.0"),
    ],
    targets: [
        .target(name: "DicyaninVFXBudget"),
        .testTarget(
            name: "DicyaninVFXBudgetTests",
            dependencies: [
                "DicyaninVFXBudget",
                .product(name: "ImmersiveTesting", package: "ImmersiveTesting"),
            ]
        ),
    ]
)
