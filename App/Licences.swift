import Foundation

/// Credits and licence texts shown in About. Sources are listed in `ASSET_CREDITS.md`.
enum Licences {
  struct Entry: Identifiable {
    var title: String
    var credit: String
    var text: String
    var id: String { title }
  }

  static let cburnettCredit =
    "Chess pieces by Colin M.L. Burnett (Cburnett), from Wikimedia Commons, used under the BSD licence."

  static var all: [Entry] {
    [
      Entry(
        title: "Porcelain pieces", credit: cburnettCredit,
        text: bundled("porcelain-LICENSE", in: "Pieces/Porcelain")),
      Entry(
        title: "Geist typeface", credit: "Geist by Vercel, SIL Open Font License 1.1.",
        text: bundled("OFL", in: "Fonts")),
      Entry(
        title: "Staunton pieces", credit: "By James Clarke, MIT licence.",
        text: mit("The MIT License (MIT)\n\nCopyright (c) 2014 clarkerubber")),
      Entry(
        title: "Fantasy, Spatial and Celtic pieces", credit: "By Maurizio Monge, MIT licence.",
        text: mit("MIT License\n\nCopyright (c) Maurizio Monge")),
      Entry(
        title: "Rhosgfx and Sashite pieces", credit: "By RhosGFX, and by Cyril Kato (Sashite). CC0 1.0.",
        text: """
        Both sets are dedicated to the public domain under CC0 1.0 Universal.
        https://creativecommons.org/publicdomain/zero/1.0/
        """),
      Entry(
        title: "ChessKit", credit: "Move rules library, MIT licence.",
        text: mit("MIT License\n\nCopyright (c) 2023 ChessKit (https://github.com/chesskit-app)")),
    ]
  }

  /// Bundled files are found with or without their source folder.
  private static func bundled(_ name: String, in folder: String) -> String {
    let url = Bundle.main.url(forResource: name, withExtension: "txt", subdirectory: folder)
      ?? Bundle.main.url(forResource: name, withExtension: "txt")
    return url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
      ?? "The licence file is missing from this build."
  }

  private static func mit(_ heading: String) -> String { heading + "\n\n" + mitTerms }

  private static let mitTerms = """
    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
    """
}
