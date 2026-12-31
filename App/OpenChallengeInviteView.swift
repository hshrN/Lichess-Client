import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

struct OpenChallengeInviteView: View {
  let model: LichessClientModel
  @Environment(\.dismiss) private var dismiss
  @State private var preset = SeekPreset.defaults[0]
  @State private var confirmCancellation = false
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    NavigationStack {
      Group {
        if let invite = model.openInvite {
          TimelineView(.explicit([Date.distantPast, invite.expiresAt])) { context in
            if context.date >= invite.expiresAt {
              page { expired }
            } else {
              page { inviteDetails(invite) }
                .safeAreaInset(edge: .bottom) { shareKey(invite.challenge.url) }
            }
          }
        } else {
          page { creation }
        }
      }
      .background(TactileTheme.Colors.bg(scheme).ignoresSafeArea())
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button("Back", systemImage: "chevron.left") { dismiss() }
        }
      }
      .confirmationDialog("Cancel this invite?", isPresented: $confirmCancellation) {
        Button("Cancel invite", role: .destructive) { Task { await model.cancelOpenInvite() } }
        Button("Keep invite", role: .cancel) {}
      }
    }
    .tint(TactileTheme.Colors.ink(scheme))
  }

  private func page(@ViewBuilder content: () -> some View) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: TactileTheme.Space.s4) {
        Text("Invite a friend")
          .tactileText(TactileTheme.TypeScale.pageTitle)
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
          .accessibilityAddTraits(.isHeader)
        Text("Anyone with the link can join. The first two players to join the link play each other, so join it yourself to play. No rating points are at stake.")
          .tactileText(TactileTheme.TypeScale.body)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
          .fixedSize(horizontal: false, vertical: true)
        content()
        if let error = model.openInviteError {
          TactileErrorNotice(message: error)
        }
      }
      .padding(.horizontal, TactileTheme.Space.pageMargin)
      .padding(.bottom, TactileTheme.Space.s4)
      .frame(maxWidth: 440)
      .frame(maxWidth: .infinity)
    }
    .scrollBounceBehavior(.basedOnSize)
  }

  @ViewBuilder private var creation: some View {
    Text("Time")
      .tactileText(TactileTheme.TypeScale.overline)
      .foregroundStyle(TactileTheme.Colors.ink2(scheme))
    HStack(spacing: TactileTheme.Space.s3) {
      ForEach(SeekPreset.defaults) { choice in
        let isChosen = choice == preset
        Button("\(choice.time ?? 0)+\(choice.increment ?? 0)") { preset = choice }
          .tactileText(.init(size: 24, line: 1.2, weight: .medium, tracking: -0.02, relativeTo: .title2))
          .dynamicTypeSize(...DynamicTypeSize.xLarge)
          .buttonStyle(TactileKeyStyle(variant: isChosen ? .chosen : .standard, size: .tile, isHeld: isChosen))
          .accessibilityLabel("\(choice.time ?? 0) minutes plus \(choice.increment ?? 0) seconds")
          .accessibilityAddTraits(isChosen ? .isSelected : [])
      }
    }
    Button(model.isUpdatingOpenInvite ? "Creating…" : "Create invite link") {
      Task { await model.prepareOpenInvite(preset: preset) }
    }
    .buttonStyle(TactileKeyStyle(variant: .primary, isHeld: model.isUpdatingOpenInvite))
    .disabled(model.isUpdatingOpenInvite || !model.isConfigured)
  }

  @ViewBuilder private var expired: some View {
    TactileNotice(kind: .warning, systemImage: "clock", message: "This invite has expired.")
    Button("Start a new invite") { model.discardExpiredOpenInvite() }
      .buttonStyle(TactileKeyStyle(variant: .primary))
      .disabled(model.isUpdatingOpenInvite)
  }

  @ViewBuilder
  private func inviteDetails(_ invite: LichessClientModel.OpenInvite) -> some View {
    let challenge = invite.challenge
    VStack(spacing: 14) {
      if let qr = Self.qrCode(for: challenge.url) {
        Image(decorative: qr, scale: 1)
          .interpolation(.none)
          .resizable()
          .frame(width: 160, height: 160)
          .padding(12)
          .background(.white, in: .rect(cornerRadius: TactileTheme.Radius.field))
          .accessibilityHidden(true)
      }
      linkSection("Either colour", url: challenge.url)
    }
    .frame(maxWidth: .infinity)
    .padding(TactileTheme.Space.s5)
    .tactileWell()

    Text("\(invite.clock.replacingOccurrences(of: "Rapid ", with: "")) · Casual")
      .tactileText(TactileTheme.TypeScale.body)
      .foregroundStyle(TactileTheme.Colors.ink(scheme))

    HStack(spacing: TactileTheme.Space.s3) {
      ProgressView()
      Text("Waiting for the game to start. Expires after 24 hours, around \(invite.expiresAt.formatted(date: .abbreviated, time: .shortened)).")
        .tactileText(TactileTheme.TypeScale.caption)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .foregroundStyle(TactileTheme.Colors.wellAccentInk(scheme))
    .padding(TactileTheme.Space.s3)
    .tactileWell(TactileTheme.Colors.wellAccent, radius: TactileTheme.Radius.key)

    if challenge.urlWhite != challenge.url { linkSection("White", url: challenge.urlWhite) }
    if challenge.urlBlack != challenge.url { linkSection("Black", url: challenge.urlBlack) }

    Button {
      confirmCancellation = true
    } label: {
      Text("Cancel invite")
        .tactileText(TactileTheme.TypeScale.label)
        .foregroundStyle(TactileTheme.Colors.danger(scheme))
        .frame(maxWidth: .infinity, minHeight: TactileTheme.Size.touchTargetMin)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .disabled(model.isUpdatingOpenInvite)
  }

  /// A link with its own Copy button. Side links can also be shared from here.
  private func linkSection(_ label: String, url: URL) -> some View {
    let isGeneral = url == model.openInvite?.challenge.url

    return VStack(alignment: .leading, spacing: TactileTheme.Space.s1) {
      if !isGeneral {
        Text("Play as \(label.lowercased())")
          .tactileText(TactileTheme.TypeScale.overline)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      HStack(spacing: TactileTheme.Space.s1) {
        Text((url.host() ?? "") + url.path() + (url.query().map { "?" + $0 } ?? ""))
          .tactileText(TactileTheme.TypeScale.caption)
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
          .lineLimit(2)
          .truncationMode(.middle)
          .textSelection(.enabled)
        Spacer(minLength: 0)
        Button("Copy link", systemImage: "doc.on.doc") { UIPasteboard.general.url = url }
          .labelStyle(.iconOnly)
          .frame(width: TactileTheme.Size.touchTargetMin, height: TactileTheme.Size.touchTargetMin)
          .contentShape(.rect)
          .accessibilityLabel("Copy \(label) link")
        if !isGeneral {
          ShareLink(item: url) { Label("Share link", systemImage: "square.and.arrow.up") }
            .labelStyle(.iconOnly)
            .frame(width: TactileTheme.Size.touchTargetMin, height: TactileTheme.Size.touchTargetMin)
            .contentShape(.rect)
            .accessibilityLabel("Share \(label) link")
        }
      }
      .foregroundStyle(TactileTheme.Colors.ink(scheme))
      .padding(.leading, 14)
      .background(TactileTheme.Colors.bg(scheme), in: .rect(cornerRadius: TactileTheme.Radius.field))
    }
  }

  private func shareKey(_ url: URL) -> some View {
    ShareLink(item: url) {
      Label("Share link", systemImage: "square.and.arrow.up")
    }
    .buttonStyle(TactileKeyStyle(variant: .primary))
    .padding(.horizontal, TactileTheme.Space.pageMargin)
    .padding(.vertical, TactileTheme.Space.s2)
    .frame(maxWidth: 440)
    .frame(maxWidth: .infinity)
    .background(TactileTheme.Colors.bg(scheme))
    .accessibilityLabel("Share Either colour link")
  }

  // Generated locally from the same general URL as Copy/Share; never uploaded.
  private static func qrCode(for url: URL) -> CGImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(url.absoluteString.utf8)
    filter.correctionLevel = "M"
    guard let image = filter.outputImage else { return nil }
    return CIContext().createCGImage(image, from: image.extent)
  }
}
