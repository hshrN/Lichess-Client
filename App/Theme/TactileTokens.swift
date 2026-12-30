// Derived from the pinned Tactile handoff; see Tests/check_theme_tokens_parity.py.
import SwiftUI

enum TactileTheme {
    enum Colors {
        static let bg = TactilePair(light: TactileSRGB(0xE9EEF8), dark: TactileSRGB(0x0B0E15))
        static let sheet = TactilePair(light: TactileSRGB(0xFFFFFF), dark: TactileSRGB(0x161A24))
        static let card = TactilePair(light: TactileSRGB(0xFFFFFF), dark: TactileSRGB(0x161A24))
        static let ink = TactilePair(light: TactileSRGB(0x111113), dark: TactileSRGB(0xF2F2F4))
        static let ink2 = TactilePair(light: TactileSRGB(0x5F616B), dark: TactileSRGB(0xA0A4B2))
        static let ink3 = TactilePair(light: TactileSRGB(0x9DA1AE), dark: TactileSRGB(0x5E6372))
        static let inkOnAccent = TactilePair(light: TactileSRGB(0xFFFFFF), dark: TactileSRGB(0xFFFFFF))
        static let line = TactilePair(light: TactileSRGB(0xD8DFEC), dark: TactileSRGB(0x1F2430))
        static let scrim = TactilePair(light: TactileSRGB(0x0E162C, opacity: 0.36), dark: TactileSRGB(0x000000, opacity: 0.58))
        static let accent = TactilePair(light: TactileSRGB(0x2449A8), dark: TactileSRGB(0x8DA8F5))
        static let accentSoft = TactilePair(light: TactileSRGB(0xE3EAFB), dark: TactileSRGB(0x18244A))
        static let positive = TactilePair(light: TactileSRGB(0x167A45), dark: TactileSRGB(0x4CD38A))
        static let positiveDot = TactilePair(light: TactileSRGB(0x1FA45C), dark: TactileSRGB(0x34C27A))
        static let warn = TactilePair(light: TactileSRGB(0x8A5300), dark: TactileSRGB(0xF2B95A))
        static let warnSoft = TactilePair(light: TactileSRGB(0xFBEBC9), dark: TactileSRGB(0x3A2A0C))
        static let danger = TactilePair(light: TactileSRGB(0xB0232B), dark: TactileSRGB(0xFF7A7F))
        static let dangerSoft = TactilePair(light: TactileSRGB(0xFBE1E2), dark: TactileSRGB(0x3D1416))
        static let playing = TactilePair(light: TactileSRGB(0x2D5BDB), dark: TactileSRGB(0x6E90F0))
        static let keyFace = TactilePair(light: TactileSRGB(0xFFFFFF), dark: TactileSRGB(0x2A3142))
        static let keySide = TactilePair(light: TactileSRGB(0xB8C5DF), dark: TactileSRGB(0x141A28))
        static let keyRing = TactilePair(light: TactileSRGB(0x182C60, opacity: 0.12), dark: TactileSRGB(0x000000, opacity: 0.65))
        static let keyHl = TactilePair(light: TactileSRGB(0xFFFFFF, opacity: 1), dark: TactileSRGB(0xFFFFFF, opacity: 0.10))
        static let keyContact = TactilePair(light: TactileSRGB(0x182C60, opacity: 0.14), dark: TactileSRGB(0x000000, opacity: 0.60))
        static let keyAmbient = TactilePair(light: TactileSRGB(0x1E346E, opacity: 0.13), dark: TactileSRGB(0x000000, opacity: 0.50))
        static let primaryFace = TactilePair(light: TactileSRGB(0x2D5BDB), dark: TactileSRGB(0x3F68DA))
        static let primarySide = TactilePair(light: TactileSRGB(0x18368E), dark: TactileSRGB(0x1F3B8C))
        static let primaryRing = TactilePair(light: TactileSRGB(0x0E1E54, opacity: 0.30), dark: TactileSRGB(0x000000, opacity: 0.55))
        static let primaryHl = TactilePair(light: TactileSRGB(0xFFFFFF, opacity: 0.22), dark: TactileSRGB(0xFFFFFF, opacity: 0.22))
        static let primaryContact = TactilePair(light: TactileSRGB(0x142E8C, opacity: 0.28), dark: TactileSRGB(0x000000, opacity: 0.55))
        static let primaryAmbient = TactilePair(light: TactileSRGB(0x2450C8, opacity: 0.26), dark: TactileSRGB(0x000000, opacity: 0.45))
        static let dangerFace = TactilePair(light: TactileSRGB(0xD63A40), dark: TactileSRGB(0xC9343A))
        static let dangerSide = TactilePair(light: TactileSRGB(0x8E1E23), dark: TactileSRGB(0x6E161A))
        static let chosenFace = TactilePair(light: TactileSRGB(0xE2EAFD), dark: TactileSRGB(0x1C2A57))
        static let chosenInk = TactilePair(light: TactileSRGB(0x1F44A8), dark: TactileSRGB(0xAFC3FA))
        static let well = TactilePair(light: TactileSRGB(0xD8E1F1), dark: TactileSRGB(0x070A12))
        static let wellOnSheet = TactilePair(light: TactileSRGB(0xE5EBF6), dark: TactileSRGB(0x0C1019))
        static let wellShade = TactilePair(light: TactileSRGB(0x182C60, opacity: 0.26), dark: TactileSRGB(0x000000, opacity: 0.85))
        static let wellEdge = TactilePair(light: TactileSRGB(0x182C60, opacity: 0.08), dark: TactileSRGB(0x000000, opacity: 0.50))
        static let wellLip = TactilePair(light: TactileSRGB(0xFFFFFF, opacity: 0.85), dark: TactileSRGB(0xFFFFFF, opacity: 0.05))
        static let wellAccent = TactilePair(light: TactileSRGB(0xD2DFFB), dark: TactileSRGB(0x132353))
        static let wellAccentInk = TactilePair(light: TactileSRGB(0x1F44A8), dark: TactileSRGB(0x9DB6FA))
        static let wellWarn = TactilePair(light: TactileSRGB(0xF8E2B4), dark: TactileSRGB(0x33240A))
        static let wellWarnInk = TactilePair(light: TactileSRGB(0x7A4700), dark: TactileSRGB(0xF5C26B))
        static let wellDanger = TactilePair(light: TactileSRGB(0xF9D3D5), dark: TactileSRGB(0x3A1214))
        static let wellDangerInk = TactilePair(light: TactileSRGB(0xB0242B), dark: TactileSRGB(0xFF8A8E))
        static let boardEdge = TactilePair(light: TactileSRGB(0x5E7BB8), dark: TactileSRGB(0x2D4272))
        static let boardShadow = TactilePair(light: TactileSRGB(0x142864, opacity: 0.26), dark: TactileSRGB(0x000000, opacity: 0.55))
    }

    enum Board {
        static let lightSq = TactilePair(light: TactileSRGB(0xE4EBF5), dark: TactileSRGB(0x9DACC6))
        static let darkSq = TactilePair(light: TactileSRGB(0x7F9CC9), dark: TactileSRGB(0x566E99))
        static let lastLight = TactilePair(light: TactileSRGB(0xF3E2A6), dark: TactileSRGB(0xD9C78E))
        static let lastDark = TactilePair(light: TactileSRGB(0xD4B866), dark: TactileSRGB(0xA8904C))
        static let selLight = TactilePair(light: TactileSRGB(0xAFC4EE), dark: TactileSRGB(0x8DA6D8))
        static let selDark = TactilePair(light: TactileSRGB(0x4E73BD), dark: TactileSRGB(0x3E5E9E))
        static let grout = TactilePair(light: TactileSRGB(0xFFFFFF), dark: TactileSRGB(0xB7C2D4))
        static let moveDot = TactilePair(light: TactileSRGB(0x0A183C, opacity: 0.50), dark: TactileSRGB(0x000000, opacity: 0.50))
        static let check = TactilePair(light: TactileSRGB(0xE5484D), dark: TactileSRGB(0xF2555A))
        static let coordOnLight = TactilePair(light: TactileSRGB(0x7F9CC9), dark: TactileSRGB(0x566E99))
        static let coordOnDark = TactilePair(light: TactileSRGB(0xE4EBF5), dark: TactileSRGB(0x9DACC6))
        static let promoScrim = TactilePair(light: TactileSRGB(0x060C1E, opacity: 0.45), dark: TactileSRGB(0x000000, opacity: 0.55))
        enum Brown {
            static let lightSq = TactileSRGB(0xF0D9B5)
            static let darkSq = TactileSRGB(0xB58863)
            static let grout = TactileSRGB(0xFFFFFF)
        }
        enum Green {
            static let lightSq = TactileSRGB(0xEEEED2)
            static let darkSq = TactileSRGB(0x769656)
            static let grout = TactileSRGB(0xFFFFFF)
        }
        enum Grey {
            static let lightSq = TactileSRGB(0xDCDCDC)
            static let darkSq = TactileSRGB(0x9A9A9A)
            static let grout = TactileSRGB(0xFFFFFF)
        }
    }

    enum Geometry {
        static let inset: CGFloat = 8
        static let radius: CGFloat = 12
        static let tileGap: CGFloat = 1.6
        static let tileRadius: CGFloat = 4
        static let slabDepth: CGFloat = 5
        static let coordSize: CGFloat = 10
        static let moveDotRatio: CGFloat = 0.27
        static let captureRingRatio: CGFloat = 0.76
        enum LiftedPiece {
            static let translateY: CGFloat = -6
            static let scale: CGFloat = 1.08
        }
    }

    enum TypeScale {
        static let family = "Geist"
        static let postScriptName = "Geist-Regular"
        static let variableFontFile = "Geist-Variable.ttf"
        static let display = TactileType(size: 44, line: 1.0, weight: .medium, tracking: -0.03, relativeTo: .largeTitle)
        static let mode = TactileType(size: 40, line: 1.05, weight: .bold, tracking: -0.035, relativeTo: .largeTitle)
        static let result = TactileType(size: 36, line: 1.05, weight: .bold, tracking: -0.03, relativeTo: .largeTitle)
        static let pageTitle = TactileType(size: 34, line: 1.1, weight: .bold, tracking: -0.03, relativeTo: .largeTitle)
        static let title = TactileType(size: 22, line: 1.2, weight: .semibold, tracking: -0.02, relativeTo: .title2)
        static let headline = TactileType(size: 17, line: 1.3, weight: .semibold, tracking: -0.01, relativeTo: .headline)
        static let body = TactileType(size: 16, line: 1.4, weight: .regular, tracking: 0, relativeTo: .body)
        static let label = TactileType(size: 16, line: 1.0, weight: .medium, tracking: 0, relativeTo: .body)
        static let labelSmall = TactileType(size: 14, line: 1.0, weight: .medium, tracking: 0, relativeTo: .subheadline)
        static let caption = TactileType(size: 13, line: 1.35, weight: .regular, tracking: 0, relativeTo: .caption)
        static let overline = TactileType(size: 13, line: 1.2, weight: .medium, tracking: 0.01, relativeTo: .caption)
        static let clock = TactileType(size: 26, line: 1.0, weight: .semibold, tracking: -0.03, relativeTo: .title)
        static let move = TactileType(size: 15, line: 1.0, weight: .medium, tracking: 0, relativeTo: .subheadline)
        static let coord = TactileType(size: 10, line: 1.0, weight: .semibold, tracking: 0, relativeTo: .caption2)
    }

    enum Space {
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s5: CGFloat = 20
        static let s6: CGFloat = 24
        static let s8: CGFloat = 32
        static let s10: CGFloat = 40
        static let pageMargin: CGFloat = 20
        static let sectionGap: CGFloat = 24
        static let rowHeight: CGFloat = 64
        static let rowHeightCompact: CGFloat = 52
    }

    enum Radius {
        static let tile: CGFloat = 4
        static let field: CGFloat = 12
        static let clock: CGFloat = 12
        static let board: CGFloat = 12
        static let key: CGFloat = 14
        static let card: CGFloat = 16
        static let heroKey: CGFloat = 18
        static let pill: CGFloat = 18
        static let sheet: CGFloat = 24
        static let round: CGFloat = 999
    }

    enum Size {
        enum KeyLarge {
            static let height: CGFloat = 52
            static let radius: CGFloat = 14
            static let depth: CGFloat = 5
            static let label = TypeScale.label
        }
        enum KeyTile {
            static let height: CGFloat = 64
            static let radius: CGFloat = 14
            static let depth: CGFloat = 5
        }
        enum KeyHero {
            static let height: CGFloat = 84
            static let radius: CGFloat = 18
            static let depth: CGFloat = 5
            static let label = TypeScale.display
        }
        enum KeySmall {
            static let height: CGFloat = 36
            static let radius: CGFloat = 18
            static let depth: CGFloat = 4
            static let label = TypeScale.labelSmall
            static let minTouch: CGFloat = 44
        }
        enum KeyRound {
            static let large: CGFloat = 56
            static let small: CGFloat = 36
        }
        enum ActionKey {
            static let height: CGFloat = 64
            static let radius: CGFloat = 14
            static let depth: CGFloat = 5
            static let icon: CGFloat = 22
            static let label = TypeScale.caption
        }
        enum Field {
            static let height: CGFloat = 44
            static let radius: CGFloat = 12
        }
        enum Segmented {
            static let height: CGFloat = 36
            static let knobInset: CGFloat = 4
            static let knobDepth: CGFloat = 2
        }
        enum Switch {
            static let width: CGFloat = 46
            static let height: CGFloat = 28
            static let knob = CGSize(width: 24, height: 22)
        }
        enum Tag {
            static let height: CGFloat = 28
            static let radius: CGFloat = 14
        }
        enum Clock {
            static let height: CGFloat = 42
            static let minWidth: CGFloat = 92
            static let radius: CGFloat = 12
        }
        enum Avatar {
            static let small: CGFloat = 36
            static let row: CGFloat = 44
            static let player: CGFloat = 40
            static let friend: CGFloat = 56
            static let hero: CGFloat = 72
        }
        static let presenceDot: CGFloat = 12
        static let touchTargetMin: CGFloat = 44
        enum Phone {
            enum Ios {
                static let width: CGFloat = 393
                static let height: CGFloat = 852
                static let safeTop: CGFloat = 59
                static let safeBottom: CGFloat = 34
            }
            enum Android {
                static let width: CGFloat = 412
                static let height: CGFloat = 915
                static let safeTop: CGFloat = 32
                static let safeBottom: CGFloat = 24
            }
            enum Small {
                static let width: CGFloat = 375
                static let height: CGFloat = 667
                static let safeTop: CGFloat = 20
                static let safeBottom: CGFloat = 0
            }
        }
    }

    enum Depth {
        enum Key {
            static let large: CGFloat = 5
            static let small: CGFloat = 4
            static let knob: CGFloat = 2
            static let pressed: CGFloat = 1
        }
        enum Tier { case raised, sunk, flat }
        static func pressedOffset(_ d: CGFloat) -> CGFloat { d - 1 }
        static func keyUp(_ d: CGFloat, scheme: ColorScheme) -> [TactileLayer] {
            [
                .init(.inset, y: 1, color: Colors.keyHl(scheme)),
                .init(.outer, spread: 1, color: Colors.keyRing(scheme)),
                .init(.outer, y: d, color: Colors.keySide(scheme)),
                .init(.outer, y: d, spread: 1, color: Colors.keyRing(scheme)),
                .init(.outer, y: d + 2, blur: 3, color: Colors.keyContact(scheme)),
                .init(.outer, y: d + 6, blur: 14, color: Colors.keyAmbient(scheme))
            ]
        }
        static func keyDown(_ d: CGFloat, scheme: ColorScheme) -> [TactileLayer] {
            [
                .init(.inset, y: 1, color: Colors.keyHl(scheme)),
                .init(.outer, spread: 1, color: Colors.keyRing(scheme)),
                .init(.outer, y: 1, color: Colors.keySide(scheme)),
                .init(.outer, y: 1, spread: 1, color: Colors.keyRing(scheme)),
                .init(.outer, y: 2, blur: 2, color: Colors.keyContact(scheme))
            ]
        }
        static func primaryUp(_ d: CGFloat, scheme: ColorScheme) -> [TactileLayer] {
            [
                .init(.inset, y: 1, color: Colors.primaryHl(scheme)),
                .init(.outer, spread: 1, color: Colors.primaryRing(scheme)),
                .init(.outer, y: d, color: Colors.primarySide(scheme)),
                .init(.outer, y: d, spread: 1, color: Colors.primaryRing(scheme)),
                .init(.outer, y: d + 2, blur: 3, color: Colors.primaryContact(scheme)),
                .init(.outer, y: d + 6, blur: 14, color: Colors.primaryAmbient(scheme))
            ]
        }
        static func primaryDown(_ d: CGFloat, scheme: ColorScheme) -> [TactileLayer] {
            [
                .init(.inset, y: 1, color: Colors.primaryHl(scheme)),
                .init(.outer, spread: 1, color: Colors.primaryRing(scheme)),
                .init(.outer, y: 1, color: Colors.primarySide(scheme)),
                .init(.outer, y: 1, spread: 1, color: Colors.primaryRing(scheme)),
                .init(.outer, y: 2, blur: 2, color: Colors.primaryContact(scheme))
            ]
        }
        static func well(scheme: ColorScheme) -> [TactileLayer] {
            [
                .init(.inset, y: 3, blur: 7, color: Colors.wellShade(scheme)),
                .init(.inset, spread: 1, color: Colors.wellEdge(scheme)),
                .init(.outer, y: 1, color: Colors.wellLip(scheme))
            ]
        }
        static func wellDeep(scheme: ColorScheme) -> [TactileLayer] {
            [
                .init(.inset, y: 4, blur: 8, color: Colors.wellShade(scheme)),
                .init(.inset, spread: 1, color: Colors.wellEdge(scheme)),
                .init(.outer, y: 1, color: Colors.wellLip(scheme))
            ]
        }
        static func boardSlab(scheme: ColorScheme) -> [TactileLayer] {
            let slabDepth = Geometry.slabDepth
            return [
                .init(.slab, y: slabDepth, color: Colors.boardEdge(scheme)),
                .init(.outer, y: slabDepth + 4, blur: slabDepth * 3 + 8, color: Colors.boardShadow(scheme))
            ]
        }
        static func sheet(scheme: ColorScheme) -> [TactileLayer] {
            [
                .init(.outer, y: -1, color: Colors.line(scheme)),
                .init(.outer, y: -12, blur: 40, color: TactileSRGB(0x000000, opacity: 0.12).color)
            ]
        }
    }

    enum Motion {
        static let press = TactileTiming(milliseconds: 70, curve: .bezier(0.3, 0, 0.6, 1))
        static let release = TactileTiming(milliseconds: 140, curve: .bezier(0.2, 0.8, 0.2, 1))
        static let pieceMove = TactileTiming(milliseconds: 160, curve: .bezier(0.2, 0.8, 0.2, 1))
        static let pieceLift = TactileTiming(milliseconds: 90, curve: .easeOut)
        static let sheetIn = TactileTiming(milliseconds: 280, curve: .bezier(0.2, 0.8, 0.2, 1))
        static let sheetOut = TactileTiming(milliseconds: 200, curve: .bezier(0.4, 0, 1, 1))
        static let banner = TactileTiming(milliseconds: 240, curve: .bezier(0.2, 0.8, 0.2, 1))
        static let bannerAutoHideMilliseconds = 6000
        static let modeSwipe = TactileTiming(milliseconds: 300, curve: .bezier(0.2, 0.8, 0.2, 1))
        static let clockLowPulse = TactileTiming(milliseconds: 1000, curve: .linear)
        static let searchingBar = TactileTiming(milliseconds: 1400, curve: .linear)
        static let reducedFade = TactileTiming(milliseconds: 120, curve: .linear)
    }
}
