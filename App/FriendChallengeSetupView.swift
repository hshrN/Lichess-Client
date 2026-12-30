import SwiftUI

/// A sheet-local choice. Picking a color must not change the preset clock or rating mode.
struct FriendChallengeDraft {
  var timeControl = SeekPreset.defaults[0]
  var color: SeekColor = .random

  var preset: SeekPreset {
    var result = timeControl
    result.color = color
    return result
  }
}

struct FriendChallengeSetupView: View {
  let player: LichessFollowedPlayer
  let canSend: Bool
  let onSend: (SeekPreset) -> Void
  let onCancel: () -> Void
  @State private var draft = FriendChallengeDraft()

  var body: some View {
    NavigationStack {
      Form {
        Section("Game setup") {
          Picker("Time control", selection: $draft.timeControl) {
            ForEach(SeekPreset.defaults) { control in
              Text(control.title).tag(control)
            }
          }
          Picker("Your color", selection: $draft.color) {
            ForEach(SeekColor.allCases) { color in
              Text(color.title).tag(color)
            }
          }
        }

        Section("Review challenge") {
          LabeledContent("Opponent", value: player.username)
          LabeledContent("Time control", value: draft.preset.title)
          LabeledContent("Your color", value: draft.preset.color.title)
          LabeledContent("Game", value: draft.preset.rated ? "Rated" : "Casual")
        }

        Section {
          Button("Send challenge") {
            onSend(draft.preset)
          }
          .disabled(!canSend)
        }
      }
      .navigationTitle("Challenge a friend")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", role: .cancel, action: onCancel)
        }
      }
    }
  }
}
