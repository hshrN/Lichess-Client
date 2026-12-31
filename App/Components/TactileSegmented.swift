import SwiftUI

/// A sunk track where the chosen option is a raised knob. Each option is a 44 point target.
struct TactileSegmented<Value: Hashable, Label: View>: View {
  var options: [Value]
  @Binding var selection: Value
  var optionName: (Value) -> String
  @ViewBuilder var label: (Value) -> Label

  @Environment(\.colorScheme) private var scheme
  @Environment(\.isEnabled) private var isEnabled

  var body: some View {
    HStack(spacing: 2) {
      ForEach(options, id: \.self) { option in
        let isSelected = option == selection
        Button {
          selection = option
        } label: {
          label(option)
            .foregroundStyle((isSelected ? TactileTheme.Colors.ink : TactileTheme.Colors.ink2)(scheme))
            .padding(.horizontal, TactileTheme.Space.s3)
            .frame(minWidth: 36, minHeight: 28)
            .background {
              if isSelected {
                RoundedRectangle(cornerRadius: 10)
                  .fill(TactileTheme.Colors.keyFace(scheme))
                  .background {
                    RoundedRectangle(cornerRadius: 10)
                      .fill(TactileTheme.Colors.keySide(scheme))
                      .offset(y: TactileTheme.Size.Segmented.knobDepth)
                  }
                  .shadow(color: TactileTheme.Colors.keyContact(scheme), radius: 1.5, y: 2)
              }
            }
            .frame(minHeight: TactileTheme.Size.touchTargetMin)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(optionName(option))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
    .padding(.horizontal, TactileTheme.Size.Segmented.knobInset)
    .background {
      Color.clear
        .frame(maxHeight: .infinity)
        .tactileWell(radius: 14)
        .padding(.vertical, 4)
    }
    .opacity(isEnabled ? 1 : 0.5)
  }
}
