// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LiteChat",
    platforms: [.macOS(.v15)],
    products: [.library(name: "LiteChatCore", targets: ["LiteChatCore"]),
               .executable(name: "LiteChat", targets: ["LiteChat"])],
    targets: [.target(name: "LiteChatCore"),
              .executableTarget(name: "LiteChat", dependencies: ["LiteChatCore"]),
              .testTarget(name: "LiteChatCoreTests", dependencies: ["LiteChatCore"])]
)
