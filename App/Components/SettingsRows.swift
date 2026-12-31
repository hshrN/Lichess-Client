import SwiftUI

/// The page shared by Settings and the screens pushed from it.
struct SettingsPage<Content: View>: View {
  var title: String
  @ViewBuilder var content: Content
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: TactileTheme.Space.s3) {
        Text(title)
          .tactileText(TactileTheme.TypeScale.pageTitle)
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
          .accessibilityAddTraits(.isHeader)
        content
      }
      .padding(.horizontal, TactileTheme.Space.pageMargin)
      .padding(.bottom, TactileTheme.Space.pageMargin)
      .frame(maxWidth: 520, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .background(TactileTheme.Colors.bg(scheme).ignoresSafeArea())
    .foregroundStyle(TactileTheme.Colors.ink(scheme))
    .tint(TactileTheme.Colors.accent(scheme))
    .navigationTitle(title)
    .navigationBarTitleDisplayMode(.inline)
    // The large heading above is the visible title; the navigation title only names the Back button.
    .toolbar {
      ToolbarItem(placement: .principal) { Color.clear.accessibilityHidden(true) }
    }
  }
}

struct SettingsLabel: View {
  var text: String
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    Text(text)
      .tactileText(TactileTheme.TypeScale.overline)
      .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      .padding(.top, TactileTheme.Space.s3)
      .accessibilityAddTraits(.isHeader)
  }
}

private struct SettingsSeparator: View {
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    // A `Divider` in an overlay can come out vertical, so the line is drawn.
    Rectangle()
      .fill(TactileTheme.Colors.ink3(scheme).opacity(0.3))
      .frame(height: 1)
  }
}

/// A flat list row. Wrap it in a `NavigationLink` or `Button` to make it pressable.
struct SettingsRow: View {
  var title: String
  var subtitle: String?
  var value: String?
  var showsChevron = true
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    HStack(spacing: TactileTheme.Space.s3) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .tactileText(TactileTheme.TypeScale.body)
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
        if let subtitle {
          Text(subtitle)
            .tactileText(TactileTheme.TypeScale.caption)
            .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .multilineTextAlignment(.leading)
      if let value {
        Text(value)
          .tactileText(TactileTheme.TypeScale.body)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      if showsChevron {
        Image(systemName: "chevron.right")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
          .accessibilityHidden(true)
      }
    }
    .padding(.vertical, TactileTheme.Space.s2)
    .frame(minHeight: 52)
    .contentShape(.rect)
    .overlay(alignment: .bottom) { SettingsSeparator() }
  }
}

struct SettingsToggle: View {
  var title: String
  @Binding var isOn: Bool
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    Toggle(isOn: $isOn) {
      Text(title).tactileText(TactileTheme.TypeScale.body)
    }
    .tint(TactileTheme.Colors.primaryFace(scheme))
    .padding(.vertical, TactileTheme.Space.s2)
    .frame(minHeight: 52)
    .overlay(alignment: .bottom) { SettingsSeparator() }
  }
}

/// Four board colours as raised tiles.
struct BoardStylePicker: View {
  @Binding var rawValue: String
  @Environment(\.colorScheme) private var scheme
  @Environment(\.dynamicTypeSize) private var typeSize

  private var selection: BoardStyle { BoardStyle(rawValue: rawValue) ?? AppPreferences.defaultBoardStyle }

  var body: some View {
    LazyVGrid(
      columns: Array(repeating: GridItem(.flexible(), spacing: TactileTheme.Space.s3), count: typeSize.isAccessibilitySize ? 2 : 4),
      spacing: TactileTheme.Space.s3
    ) {
      ForEach(BoardStyle.allCases) { style in
        let isSelected = style == selection
        VStack(spacing: TactileTheme.Space.s1) {
          Button {
            rawValue = style.rawValue
          } label: {
            swatch(style).padding(.horizontal, TactileTheme.Space.s2)
          }
          .buttonStyle(TactileKeyStyle(variant: isSelected ? .chosen : .standard, size: .tile, isHeld: isSelected))
          .accessibilityLabel("\(style.title) board")
          .accessibilityAddTraits(isSelected ? .isSelected : [])
          Text(style.title)
            .tactileText(TactileTheme.TypeScale.caption)
            .foregroundStyle((isSelected ? TactileTheme.Colors.chosenInk : TactileTheme.Colors.ink2)(scheme))
            .accessibilityHidden(true)
        }
      }
    }
  }

  private func swatch(_ style: BoardStyle) -> some View {
    VStack(spacing: 0) {
      ForEach(0..<3, id: \.self) { row in
        HStack(spacing: 0) {
          ForEach(0..<4, id: \.self) { column in
            Rectangle().fill((row + column).isMultiple(of: 2) ? style.lightSquare : style.darkSquare)
          }
        }
      }
    }
    .frame(height: 40)
    .clipShape(.rect(cornerRadius: 6))
  }
}
