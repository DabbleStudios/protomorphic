// swift-tools-version: 6.0
import PackageDescription

// The conformance tests for protoc-gen-protomorphic-swift: Tests/ConformanceTests compiles the Swift
// generated from ../src/commonMain/proto (by `./gradlew :conformance:generateSwiftConformance`) and
// checks it against the same `protoc --encode` goldens as the Kotlin tests.
let package = Package(
    name: "ProtoMorphicConformance",
    platforms: [.iOS(.v16), .macOS(.v13)],
    dependencies: [.package(name: "ProtoMorphic", path: "../..")],
    targets: [
        .testTarget(name: "ConformanceTests", dependencies: [.product(name: "ProtoMorphic", package: "ProtoMorphic")]),
    ]
)
