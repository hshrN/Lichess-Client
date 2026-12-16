// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "LichessComputerChecks",
  platforms: [.macOS(.v13)],
  dependencies: [
    .package(url: "https://github.com/chesskit-app/chesskit-swift.git", exact: "0.17.0")
  ],
  targets: [
    .target(
      name: "BoardProtocol",
      path: "App",
      sources: ["LichessBoardAPI.swift", "LichessModels.swift", "LichessStreamEvents.swift"]
    ),
    .target(
      name: "Lichess_Board",
      dependencies: [.product(name: "ChessKit", package: "chesskit-swift")],
      path: "App",
      sources: [
        "ChessBoardState.swift", "LichessBoardPositionBuilder.swift", "PromotionPieceOption.swift",
        "Study/OfflineStudy.swift", "Study/OfflineStudyArchive.swift", "Study/OfflineStudyFiles.swift",
        "Study/OfflineStudyRules.swift", "Study/OfflineStudySession.swift", "Study/OfflineStudyStore.swift",
        "Study/StudyFEN.swift", "Study/StudyPGN.swift", "Study/StudyTree.swift"
      ]
    ),
    .testTarget(
      name: "OfflineStudyChecks",
      dependencies: ["Lichess_Board", .product(name: "ChessKit", package: "chesskit-swift")],
      path: "Tests",
      sources: [
        "FullStudyPGNTests.swift", "LichessBoardReplayIntegrityTests.swift", "OfflineRulesContractTests.swift", "OfflineStudyArchiveTests.swift",
        "OfflineStudyFileTests.swift", "OfflineStudySessionTests.swift", "OfflineStudyStoreTests.swift",
        "OfflineStudyTests.swift", "PGN1886Games.swift", "RealGamePGNRoundTripTests.swift", "StudyFENTests.swift", "StudyTreeTests.swift"
      ]
    ),
    .testTarget(
      name: "ComputerOpponentTests",
      dependencies: ["BoardProtocol"],
      path: "ComputerOpponentTests"
    )
  ]
)
