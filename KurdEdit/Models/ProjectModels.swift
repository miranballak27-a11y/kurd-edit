import Foundation
import SwiftUI
import AVFoundation

enum AspectRatioPreset: String, CaseIterable, Codable, Identifiable {
    case original = "Original"
    case portrait9x16 = "9:16"
    case square1x1 = "1:1"
    case portrait4x5 = "4:5"
    case landscape16x9 = "16:9"

    var id: String { rawValue }

    var ratio: CGFloat? {
        switch self {
        case .original: return nil
        case .portrait9x16: return 9.0 / 16.0
        case .square1x1: return 1.0
        case .portrait4x5: return 4.0 / 5.0
        case .landscape16x9: return 16.0 / 9.0
        }
    }

    func renderSize(baseHeight: CGFloat = 1080) -> CGSize {
        switch self {
        case .original, .portrait9x16:
            return CGSize(width: 1080, height: 1920)
        case .square1x1:
            return CGSize(width: 1080, height: 1080)
        case .portrait4x5:
            return CGSize(width: 1080, height: 1350)
        case .landscape16x9:
            return CGSize(width: 1920, height: 1080)
        }
    }
}

enum FilterPreset: String, CaseIterable, Codable, Identifiable {
    case none = "Original"
    case vivid = "Vivid"
    case noir = "Noir"
    case warm = "Warm"
    case cool = "Cool"
    case cinema = "Cinema"
    case chrome = "Chrome"
    case fade = "Fade"

    var id: String { rawValue }

    var ciFilterName: String? {
        switch self {
        case .none: return nil
        case .vivid: return "CIVibrance"
        case .noir: return "CIPhotoEffectNoir"
        case .warm: return "CIPhotoEffectTransfer"
        case .cool: return "CIPhotoEffectProcess"
        case .cinema: return "CIPhotoEffectInstant"
        case .chrome: return "CIPhotoEffectChrome"
        case .fade: return "CIPhotoEffectFade"
        }
    }
}

enum TransitionStyle: String, CaseIterable, Codable, Identifiable {
    case none = "None"
    case crossDissolve = "Dissolve"
    case slideLeft = "Slide"
    case zoomIn = "Zoom"

    var id: String { rawValue }
}

enum CanvasBackground: String, CaseIterable, Codable, Identifiable {
    case black = "Black"
    case white = "White"
    case blur = "Blur"
    case lime = "Kurd Lime"

    var id: String { rawValue }
}

struct ColorAdjustments: Codable, Equatable {
    var brightness: Double = 0.0    // -0.5 ... 0.5
    var contrast: Double = 1.0      // 0.5 ... 1.5
    var saturation: Double = 1.0    // 0.0 ... 2.0
    var warmth: Double = 0.0        // -1.0 ... 1.0
    var vignette: Double = 0.0      // 0.0 ... 1.0
}

struct VideoClipItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var fileName: String
    var sourceDuration: Double
    var trimStart: Double = 0.0
    var trimEnd: Double
    var speed: Double = 1.0
    var volume: Float = 1.0
    var isMuted: Bool = false
    var rotationDegrees: Int = 0
    var isFlipped: Bool = false
    var filter: FilterPreset = .none
    var adjustments: ColorAdjustments = ColorAdjustments()
    var transition: TransitionStyle = .none
    var transitionDuration: Double = 0.4

    var trimmedDuration: Double {
        max(0.1, (trimEnd - trimStart) / max(0.25, speed))
    }
}

struct AudioTrackItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var fileName: String
    var startTime: Double = 0.0
    var duration: Double
    var volume: Float = 0.85
    var fadeIn: Double = 0.0
    var fadeOut: Double = 0.0
    var isVoiceover: Bool = false
}

struct TextOverlayItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var text: String
    var fontName: String = "HelveticaNeue-Bold"
    var fontSize: CGFloat = 44
    var hexColor: String = "#E7F46B"
    var backgroundHex: String = "#00000080"
    var normalizedX: CGFloat = 0.5
    var normalizedY: CGFloat = 0.5
    var startTime: Double = 0.0
    var endTime: Double = 3.0
    var scale: CGFloat = 1.0
}

struct StickerOverlayItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var symbol: String // Emoji or SF Symbol name
    var isSFSymbol: Bool = false
    var normalizedX: CGFloat = 0.5
    var normalizedY: CGFloat = 0.35
    var startTime: Double = 0.0
    var endTime: Double = 3.0
    var size: CGFloat = 84
}

struct VideoProject: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String = "Untitled Edit"
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var aspectRatio: AspectRatioPreset = .portrait9x16
    var canvasBackground: CanvasBackground = .black
    var clips: [VideoClipItem] = []
    var audioTracks: [AudioTrackItem] = []
    var textOverlays: [TextOverlayItem] = []
    var stickers: [StickerOverlayItem] = []

    var totalDuration: Double {
        clips.reduce(0) { $0 + $1.trimmedDuration }
    }
}

enum ExportResolution: String, CaseIterable, Identifiable {
    case hd720 = "720p"
    case fhd1080 = "1080p"
    case uhd4k = "4K"

    var id: String { rawValue }

    var scaleFactor: CGFloat {
        switch self {
        case .hd720: return 720.0 / 1080.0
        case .fhd1080: return 1.0
        case .uhd4k: return 2.0
        }
    }
}
