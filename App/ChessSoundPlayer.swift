#if canImport(AVFoundation)
import AVFoundation
#endif
#if canImport(AudioToolbox)
import AudioToolbox
#endif
import ChessKit
import Foundation

@MainActor
final class ChessSoundPlayer {
  static let shared = ChessSoundPlayer()

#if canImport(AVFoundation)
  private var players: [String: AVAudioPlayer] = [:]
#endif
#if canImport(AudioToolbox)
  private let fallbackSystemSounds: [String: SystemSoundID] = [
    "move": 1104,
    "capture": 1157,
    "check": 1114
  ]
#endif

  func play(for move: Move) {
    guard AppPreferences.soundEnabled else {
      return
    }

    let soundName: String
    switch move.checkState {
    case .check, .checkmate:
      soundName = "check"
    case .none, .stalemate:
      switch move.result {
      case .capture:
        soundName = "capture"
      case .move, .castle:
        soundName = "move"
      }
    }

    play(named: soundName)
  }

  private func play(named name: String) {
#if canImport(AVFoundation)
    let player: AVAudioPlayer
    if let cached = players[name] {
      player = cached
    } else {
      guard let url = Bundle.main.url(forResource: "Sounds/\(name)", withExtension: "mp3"),
            let newPlayer = try? AVAudioPlayer(contentsOf: url) else {
        playFallback(named: name)
        return
      }
      newPlayer.prepareToPlay()
      players[name] = newPlayer
      player = newPlayer
    }

    player.currentTime = 0
    player.play()
#else
    // Skip/Android has no AVFoundation playback path here yet.
    playFallback(named: name)
#endif
  }

  private func playFallback(named name: String) {
#if canImport(AudioToolbox)
    guard let soundID = fallbackSystemSounds[name] else {
      return
    }
    AudioServicesPlaySystemSound(soundID)
#else
    _ = name
#endif
  }
}
