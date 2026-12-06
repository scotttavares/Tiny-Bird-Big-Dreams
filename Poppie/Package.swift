// swift-tools-version:5.9
// The game rules build as a plain Swift package too, so they can be compiled and tested without Xcode
// (`swift test`). The iOS app compiles the same Core/ files directly: see project.yml.
import PackageDescription

let package = Package(
    name: "PoppieCore",
    targets: [
        .target(name: "PoppieCore", path: "Core"),
        .testTarget(name: "PoppieCoreTests", dependencies: ["PoppieCore"], path: "Tests")
    ]
)
