// swift-tools-version: 6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import CompilerPluginSupport
import PackageDescription

let package = Package(
    name: "Redux",
    platforms: [.macOS(.v15), .iOS(.v17)],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "Redux",
            targets: ["Redux"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "601.0.0-latest")
    ],
    targets: [
        .target(
            name: "Redux",
            dependencies: ["ReduxCore", "ReduxMacro"]
        ),
        .target(
            name: "ReduxCore"
        ),
        .target(
            name: "ReduxMacro",
            dependencies: ["ReduxMacros", "ReduxCore"]
        ),
        .macro(
            name: "ReduxMacros",
            dependencies: [
                "ReduxCore",
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax")
            ]
        ),
        .testTarget(
            name: "ReduxMacrosTests",
            dependencies: [
                "ReduxMacros",
                "ReduxCore",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax")
            ]
        ),
        .testTarget(
            name: "ReduxTests",
            dependencies: [
                "Redux",
                "ReduxMacros"
            ]
        )
    ]
)
