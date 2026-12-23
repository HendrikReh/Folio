// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Folio",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "Folio", targets: ["Folio"]),
        .executable(name: "folio-cli", targets: ["folio-cli"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift", from: "7.0.0"),
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        .target(name: "FolioCore"),
        .target(name: "FolioRender", dependencies: ["FolioCore"], resources: [.copy("SkyModel")]),
        .target(
            name: "FolioCatalog",
            dependencies: ["FolioCore", .product(name: "GRDB", package: "GRDB.swift")]
        ),
        .target(
            name: "FolioImport",
            dependencies: [
                "FolioCore", "FolioCatalog", "FolioRender", .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .executableTarget(
            name: "Folio",
            dependencies: [
                "FolioCore", "FolioCatalog", "FolioImport", "FolioRender",
                .product(name: "GRDB", package: "GRDB.swift"),
            ],
            plugins: ["BuildCommit"]
        ),
        .plugin(name: "BuildCommit", capability: .buildTool()),
        .executableTarget(
            name: "folio-cli",
            dependencies: [
                "FolioCore",
                "FolioCatalog",
                "FolioImport",
                "FolioRender",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "FolioTests",
            dependencies: ["Folio", "FolioCore", "FolioImport", "FolioRender", "FolioCatalog", .product(name: "GRDB", package: "GRDB.swift")]
        ),
        .testTarget(name: "FolioCoreTests", dependencies: ["FolioCore"]),
        .testTarget(name: "FolioRenderTests", dependencies: ["FolioRender", "FolioCore"]),
        .testTarget(
            name: "FolioCatalogTests",
            dependencies: ["FolioCatalog", .product(name: "GRDB", package: "GRDB.swift")]
        ),
        .testTarget(
            name: "FolioImportTests",
            dependencies: [
                "FolioImport", "FolioCatalog", "FolioRender", .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
    ]
)
