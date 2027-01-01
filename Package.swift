// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "KannadaSwipeCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "KannadaSwipeCore", targets: ["KannadaSwipeCore"]),
    ],
    targets: [
        .target(name: "KannadaSwipeCore", resources: [
            .copy("Resources/kn-words.tsv"), .copy("Resources/kn-pairs.tsv"), .copy("Resources/en-words.tsv"),
        ]),
        .testTarget(
            name: "KannadaSwipeCoreTests",
            dependencies: ["KannadaSwipeCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
