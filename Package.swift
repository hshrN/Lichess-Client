// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "LichessComputerChecks",
  platforms: [.macOS(.v13)],
  targets: [
    .target(
      name: "BoardProtocol",
      path: "App",
      sources: ["LichessBoardAPI.swift", "LichessModels.swift", "LichessStreamEvents.swift"]
    ),
    .testTarget(
      name: "ComputerOpponentTests",
      dependencies: ["BoardProtocol"],
      path: "ComputerOpponentTests"
    )
  ]
)
