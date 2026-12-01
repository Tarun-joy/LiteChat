// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LiteChat",
    platforms: [.macOS(.v15)],
    products: [.library(name: "LiteChatCore", targets: ["LiteChatCore"]),
               .executable(name: "LiteChat", targets: ["LiteChat"])],
    dependencies: [.package(url: "https://github.com/gonzalezreal/swift-markdown-ui", exact: "2.4.1")],
    targets: [.target(name: "LiteChatCore"),
              .executableTarget(name: "LiteChat", dependencies: ["LiteChatCore", .product(name: "MarkdownUI", package: "swift-markdown-ui")]),
              .testTarget(name: "LiteChatCoreTests", dependencies: ["LiteChatCore"]),
              .testTarget(name: "LiteChatViewTests", dependencies: ["LiteChat", "LiteChatCore"])]
)
