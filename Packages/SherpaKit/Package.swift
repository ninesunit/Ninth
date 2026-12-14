// swift-tools-version: 5.9
// On-device neural TTS for Nyx's voice: sherpa-onnx (Apache-2.0) + onnxruntime (MIT), prebuilt static
// xcframeworks fetched by scripts/fetch-sherpa.sh (checksums pinned). Swift 5 mode keeps the upstream
// wrapper out of the app's Swift 6 strict-concurrency checks.
import PackageDescription

let package = Package(
    name: "SherpaKit",
    platforms: [.iOS(.v15)],
    products: [.library(name: "SherpaKit", targets: ["SherpaOnnxSwift"])],
    targets: [
        .binaryTarget(name: "SherpaOnnxC", path: "Frameworks/sherpa-onnx.xcframework"),
        .binaryTarget(name: "onnxruntime", path: "Frameworks/onnxruntime.xcframework"),
        .target(
            name: "SherpaOnnxSwift",
            dependencies: ["SherpaOnnxC", "onnxruntime"],
            linkerSettings: [.linkedLibrary("c++")]
        ),
    ],
    swiftLanguageVersions: [.v5]
)
