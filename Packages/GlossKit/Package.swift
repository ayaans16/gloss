// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "GlossKit",
    platforms: [.iOS(.v27), .macOS("26.4")],
    products: [
        .library(
            name: "GlossKit",
            targets: [
                "GlossCore",
                "GlossIngest",
                "GlossEmbed",
                "GlossIndex",
                "GlossRetrieve",
                "GlossAnswer",
            ]
        ),
        .executable(name: "gloss-eval", targets: ["gloss-eval"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.12.1"),
    ],
    targets: [
        .target(name: "GlossCore"),
        .target(name: "GlossIngest", dependencies: ["GlossCore"]),
        .target(name: "GlossEmbed", dependencies: ["GlossCore"]),
        .target(
            name: "GlossIndex",
            dependencies: ["GlossCore", "GlossIngest", .product(name: "GRDB", package: "GRDB.swift")]
        ),
        .target(name: "GlossRetrieve", dependencies: ["GlossCore", "GlossIndex", "GlossEmbed"]),
        .target(name: "GlossAnswer", dependencies: ["GlossCore", "GlossRetrieve"]),
        .executableTarget(
            name: "gloss-eval",
            dependencies: [
                "GlossCore",
                "GlossIngest",
                "GlossEmbed",
                "GlossIndex",
                "GlossRetrieve",
                "GlossAnswer",
            ]
        ),

        .testTarget(name: "GlossCoreTests", dependencies: ["GlossCore"]),
        .testTarget(name: "GlossIngestTests", dependencies: ["GlossIngest"]),
        .testTarget(name: "GlossEmbedTests", dependencies: ["GlossEmbed"]),
        .testTarget(
            name: "GlossIndexTests",
            dependencies: ["GlossIndex", .product(name: "GRDB", package: "GRDB.swift")]
        ),
        .testTarget(name: "GlossRetrieveTests", dependencies: ["GlossCore", "GlossIndex", "GlossRetrieve"]),
        .testTarget(name: "GlossAnswerTests", dependencies: ["GlossCore", "GlossRetrieve", "GlossAnswer"]),
        .testTarget(name: "GlossEvalTests", dependencies: ["GlossCore", "GlossRetrieve", "GlossAnswer", "gloss-eval"]),
    ]
)
