import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

struct OpenChallengeInviteView: View {
  let model: LichessClientModel
  @Environment(\.dismiss) private var dismiss
  @State private var preset = SeekPreset.defaults[0]
  @State private var confirmCancellation = false

  var body: some View {
    NavigationStack {
      Form {
        if let invite = model.openInvite {
          TimelineView(.explicit([Date.distantPast, invite.expiresAt])) { context in
            if context.date >= invite.expiresAt {
              Text("This invite has expired.")
              Button("Start a new invite") { model.discardExpiredOpenInvite() }
                .disabled(model.isUpdatingOpenInvite)
            } else {
              inviteDetails(invite)
            }
          }
        } else {
          Section("Create a casual game") {
            Picker("Time control", selection: $preset) {
              ForEach(SeekPreset.defaults) { choice in Text(choice.title).tag(choice) }
            }
            Text("The first two players to join the link play each other. No rating points are at stake.")
              .font(.footnote)
            Button(model.isUpdatingOpenInvite ? "Creating…" : "Create invite link") {
              Task { await model.prepareOpenInvite(preset: preset) }
            }
            .disabled(model.isUpdatingOpenInvite || !model.isConfigured)
          }
        }
        if let error = model.openInviteError {
          Section("Invite error") { Text(error) }
        }
      }
      .navigationTitle("Invite link")
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
      .confirmationDialog("Cancel this invite?", isPresented: $confirmCancellation) {
        Button("Cancel invite", role: .destructive) { Task { await model.cancelOpenInvite() } }
        Button("Keep invite", role: .cancel) {}
      }
    }
  }

  @ViewBuilder
  private func inviteDetails(_ invite: LichessClientModel.OpenInvite) -> some View {
    let challenge = invite.challenge
    Section("Casual · \(invite.clock)") {
      Text("Expires after 24 hours, around \(invite.expiresAt.formatted(date: .abbreviated, time: .shortened)).")
      if let qr = Self.qrCode(for: challenge.url) {
        Image(decorative: qr, scale: 1)
          .interpolation(.none)
          .resizable()
          .frame(width: 160, height: 160)
          .padding(12)
          .background(.white)
          .frame(maxWidth: .infinity)
          .accessibilityHidden(true)
      }
    }
    linkSection("Either colour", url: challenge.url)
    if challenge.urlWhite != challenge.url { linkSection("White", url: challenge.urlWhite) }
    if challenge.urlBlack != challenge.url { linkSection("Black", url: challenge.urlBlack) }
    Button("Cancel invite", role: .destructive) { confirmCancellation = true }
      .disabled(model.isUpdatingOpenInvite)
  }

  private func linkSection(_ label: String, url: URL) -> some View {
    Section(label) {
      Text(url.absoluteString).font(.footnote).textSelection(.enabled)
      Button("Copy link", systemImage: "doc.on.doc") { UIPasteboard.general.url = url }
        .accessibilityLabel("Copy \(label) link")
      ShareLink(item: url) { Label("Share link", systemImage: "square.and.arrow.up") }
        .accessibilityLabel("Share \(label) link")
    }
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
