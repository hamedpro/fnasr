// swift-tools-version: 5.10
import PackageDescription

let tinyasrLib = Context.packageDirectory + "/Vendor/tinyasr/target/release"

let package = Package(
  name: "FnASR",
  platforms: [.macOS(.v14)],
  products: [
    .executable(name: "FnASR", targets: ["FnASR"])
  ],
  targets: [
    .target(
      name: "CTinyASR",
      path: "Sources/CTinyASR",
      publicHeadersPath: "include"
    ),
    .executableTarget(
      name: "FnASR",
      dependencies: ["CTinyASR"],
      linkerSettings: [
        .unsafeFlags(["-L\(tinyasrLib)"]),
        .linkedLibrary("tinyasr"),
        .linkedLibrary("c++"),
        .linkedFramework("AppKit"),
        .linkedFramework("AVFoundation"),
        .linkedFramework("ApplicationServices"),
        .linkedFramework("Carbon"),
        .linkedFramework("Accelerate"),
      ]
    ),
    .testTarget(
      name: "FnASRTests",
      dependencies: ["FnASR"]
    ),
  ]
)
