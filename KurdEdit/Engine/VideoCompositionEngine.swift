import Foundation
import AVFoundation
import CoreImage
import UIKit

enum KurdEditError: LocalizedError {
    case emptyProject
    case exportSessionCreationFailed
    case exportFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyProject: return "Add at least one video clip before exporting."
        case .exportSessionCreationFailed: return "Could not create AVAssetExportSession."
        case .exportFailed(let reason): return reason
        }
    }
}

final class VideoCompositionEngine {
    static let shared = VideoCompositionEngine()
    private let ciContext = CIContext()

    func buildComposition(for project: VideoProject, resolution: ExportResolution = .fhd1080) async throws -> (AVComposition, AVVideoComposition, AVAudioMix) {
        guard !project.clips.isEmpty else { throw KurdEditError.emptyProject }

        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw KurdEditError.exportSessionCreationFailed
        }

        let baseSize = project.aspectRatio.renderSize()
        let renderSize = CGSize(
            width: baseSize.width * resolution.scaleFactor,
            height: baseSize.height * resolution.scaleFactor
        )

        var cursor = CMTime.zero
        var audioInputParams: [AVMutableAudioMixInputParameters] = []
        var clipRanges: [(range: CMTimeRange, clip: VideoClipItem)] = []

        for clip in project.clips {
            let assetURL = DraftStore.shared.url(for: clip.fileName)
            let asset = AVURLAsset(url: assetURL)
            let sourceVideoTracks = try await asset.loadTracks(withMediaType: .video)
            guard let srcVideo = sourceVideoTracks.first else { continue }

            let start = CMTime(seconds: clip.trimStart, preferredTimescale: 600)
            let rawDuration = CMTime(seconds: max(0.1, clip.trimEnd - clip.trimStart), preferredTimescale: 600)
            let timeRange = CMTimeRange(start: start, duration: rawDuration)

            try videoTrack.insertTimeRange(timeRange, of: srcVideo, at: cursor)
            let scaledDuration = CMTime(seconds: clip.trimmedDuration, preferredTimescale: 600)
            if abs(clip.speed - 1.0) > 0.01 {
                videoTrack.scaleTimeRange(CMTimeRange(start: cursor, duration: rawDuration), toDuration: scaledDuration)
            }

            if !clip.isMuted, clip.volume > 0.01,
               let srcAudio = try await asset.loadTracks(withMediaType: .audio).first,
               let clipAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                try clipAudioTrack.insertTimeRange(timeRange, of: srcAudio, at: cursor)
                if abs(clip.speed - 1.0) > 0.01 {
                    clipAudioTrack.scaleTimeRange(CMTimeRange(start: cursor, duration: rawDuration), toDuration: scaledDuration)
                }
                let params = AVMutableAudioMixInputParameters(track: clipAudioTrack)
                params.setVolume(clip.volume, at: cursor)
                audioInputParams.append(params)
            }

            let insertedRange = CMTimeRange(start: cursor, duration: scaledDuration)
            clipRanges.append((insertedRange, clip))
            cursor = cursor + scaledDuration
        }

        // Additional music / voiceover audio tracks
        for audioItem in project.audioTracks {
            let url = DraftStore.shared.url(for: audioItem.fileName)
            let asset = AVURLAsset(url: url)
            if let srcAudio = try await asset.loadTracks(withMediaType: .audio).first,
               let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let assetDur = try await asset.load(.duration)
                let insertAt = CMTime(seconds: audioItem.startTime, preferredTimescale: 600)
                let maxDur = min(assetDur, CMTime(seconds: max(0.1, project.totalDuration - audioItem.startTime), preferredTimescale: 600))
                if maxDur.seconds > 0.05 {
                    try track.insertTimeRange(CMTimeRange(start: .zero, duration: maxDur), of: srcAudio, at: insertAt)
                    let params = AVMutableAudioMixInputParameters(track: track)
                    params.setVolume(audioItem.volume, at: insertAt)
                    audioInputParams.append(params)
                }
            }
        }

        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = audioInputParams

        let videoComposition = AVMutableVideoComposition(asset: composition) { request in
            let t = request.compositionTime.seconds
            let activeClip = clipRanges.first(where: { $0.range.containsTime(request.compositionTime) })?.clip
            var image = request.sourceImage.clampedToExtent()

            if let clip = activeClip {
                image = Self.applyFilterAndAdjustments(to: image, clip: clip)
            }

            // Fit into target renderSize with canvas background
            let sourceRect = request.sourceImage.extent
            let fitted = Self.fitImage(image.cropped(to: sourceRect), into: renderSize, background: project.canvasBackground, blurSource: image)

            // Composite text & stickers active at time t
            var composed = fitted
            for textItem in project.textOverlays where t >= textItem.startTime && t <= textItem.endTime {
                if let textCI = Self.renderTextOverlay(textItem, canvasSize: renderSize) {
                    composed = textCI.composited(over: composed)
                }
            }
            for sticker in project.stickers where t >= sticker.startTime && t <= sticker.endTime {
                if let stickerCI = Self.renderStickerOverlay(sticker, canvasSize: renderSize) {
                    composed = stickerCI.composited(over: composed)
                }
            }

            request.finish(with: composed.cropped(to: CGRect(origin: .zero, size: renderSize)), context: nil)
        }

        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)

        return (composition, videoComposition, audioMix)
    }

    func exportVideo(
        project: VideoProject,
        resolution: ExportResolution = .fhd1080,
        progressHandler: @escaping (Double) -> Void
    ) async throws -> URL {
        let (composition, videoComposition, audioMix) = try await buildComposition(for: project, resolution: resolution)
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("KurdEdit_\(UUID().uuidString).mp4")

        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw KurdEditError.exportSessionCreationFailed
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = .mp4
        exporter.videoComposition = videoComposition
        exporter.audioMix = audioMix
        exporter.shouldOptimizeForNetworkUse = true

        let timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
            Task { @MainActor in
                progressHandler(Double(exporter.progress))
            }
        }
        defer { timer.invalidate() }

        await exporter.export()
        if let err = exporter.error {
            throw KurdEditError.exportFailed(err.localizedDescription)
        }
        progressHandler(1.0)
        return outputURL
    }

    // MARK: - CoreImage Pipeline

    static func applyFilterAndAdjustments(to image: CIImage, clip: VideoClipItem) -> CIImage {
        var out = image

        if let filterName = clip.filter.ciFilterName, let filter = CIFilter(name: filterName) {
            filter.setValue(out, forKey: kCIInputImageKey)
            if filterName == "CIVibrance" {
                filter.setValue(0.8, forKey: "inputAmount")
            }
            if let filtered = filter.outputImage {
                out = filtered
            }
        }

        let adj = clip.adjustments
        if abs(adj.brightness) > 0.001 || abs(adj.contrast - 1.0) > 0.001 || abs(adj.saturation - 1.0) > 0.001 {
            if let colorControls = CIFilter(name: "CIColorControls") {
                colorControls.setValue(out, forKey: kCIInputImageKey)
                colorControls.setValue(adj.brightness, forKey: kCIInputBrightnessKey)
                colorControls.setValue(adj.contrast, forKey: kCIInputContrastKey)
                colorControls.setValue(adj.saturation, forKey: kCIInputSaturationKey)
                if let result = colorControls.outputImage {
                    out = result
                }
            }
        }

        if abs(adj.warmth) > 0.01, let tempFilter = CIFilter(name: "CITemperatureAndTint") {
            tempFilter.setValue(out, forKey: kCIInputImageKey)
            let neutral = CIVector(x: 6500 + CGFloat(adj.warmth) * 2500, y: 0)
            tempFilter.setValue(neutral, forKey: "inputNeutral")
            if let result = tempFilter.outputImage {
                out = result
            }
        }

        if adj.vignette > 0.01, let vigFilter = CIFilter(name: "CIVignette") {
            vigFilter.setValue(out, forKey: kCIInputImageKey)
            vigFilter.setValue(adj.vignette * 2.0, forKey: kCIInputIntensityKey)
            if let result = vigFilter.outputImage {
                out = result
            }
        }

        return out
    }

    private static func fitImage(_ image: CIImage, into targetSize: CGSize, background: CanvasBackground, blurSource: CIImage) -> CIImage {
        let canvasRect = CGRect(origin: .zero, size: targetSize)
        let bgImage: CIImage

        switch background {
        case .black:
            bgImage = CIImage(color: CIColor(red: 0.05, green: 0.05, blue: 0.06)).cropped(to: canvasRect)
        case .white:
            bgImage = CIImage(color: .white).cropped(to: canvasRect)
        case .lime:
            bgImage = CIImage(color: CIColor(red: 0.906, green: 0.957, blue: 0.420)).cropped(to: canvasRect)
        case .blur:
            let fillScale = max(targetSize.width / max(1, image.extent.width), targetSize.height / max(1, image.extent.height))
            let scaledBG = blurSource
                .transformed(by: CGAffineTransform(scaleX: fillScale, y: fillScale))
                .clampedToExtent()
                .applyingGaussianBlur(sigma: 28)
                .cropped(to: canvasRect)
            bgImage = scaledBG
        }

        let scale = min(targetSize.width / max(1, image.extent.width), targetSize.height / max(1, image.extent.height))
        let scaledW = image.extent.width * scale
        let scaledH = image.extent.height * scale
        let tx = (targetSize.width - scaledW) / 2.0 - image.extent.origin.x * scale
        let ty = (targetSize.height - scaledH) / 2.0 - image.extent.origin.y * scale

        let fg = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: tx / scale, y: ty / scale))
        return fg.composited(over: bgImage)
    }

    private static func renderTextOverlay(_ item: TextOverlayItem, canvasSize: CGSize) -> CIImage? {
        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        let uiImage = renderer.image { _ in
            let font = UIFont(name: item.fontName, size: item.fontSize * item.scale) ?? UIFont.boldSystemFont(ofSize: item.fontSize * item.scale)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: UIColor(hex: item.hexColor) ?? .white
            ]
            let textSize = (item.text as NSString).size(withAttributes: attrs)
            let padX: CGFloat = 18
            let padY: CGFloat = 10
            let boxSize = CGSize(width: textSize.width + padX * 2, height: textSize.height + padY * 2)
            let origin = CGPoint(
                x: item.normalizedX * canvasSize.width - boxSize.width / 2,
                y: item.normalizedY * canvasSize.height - boxSize.height / 2
            )
            let boxRect = CGRect(origin: origin, size: boxSize)
            if let bg = UIColor(hex: item.backgroundHex) {
                bg.setFill()
                UIBezierPath(roundedRect: boxRect, cornerRadius: 12).fill()
            }
            (item.text as NSString).draw(at: CGPoint(x: origin.x + padX, y: origin.y + padY), withAttributes: attrs)
        }
        return CIImage(image: uiImage)
    }

    private static func renderStickerOverlay(_ item: StickerOverlayItem, canvasSize: CGSize) -> CIImage? {
        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        let uiImage = renderer.image { _ in
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: item.size)]
            let sz = (item.symbol as NSString).size(withAttributes: attrs)
            let origin = CGPoint(
                x: item.normalizedX * canvasSize.width - sz.width / 2,
                y: item.normalizedY * canvasSize.height - sz.height / 2
            )
            (item.symbol as NSString).draw(at: origin, withAttributes: attrs)
        }
        return CIImage(image: uiImage)
    }
}

extension UIColor {
    convenience init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        var rgba: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&rgba) else { return nil }
        if cleaned.count == 6 {
            let r = CGFloat((rgba & 0xFF0000) >> 16) / 255
            let g = CGFloat((rgba & 0x00FF00) >> 8) / 255
            let b = CGFloat(rgba & 0x0000FF) / 255
            self.init(red: r, green: g, blue: b, alpha: 1)
        } else if cleaned.count == 8 {
            let r = CGFloat((rgba & 0xFF000000) >> 24) / 255
            let g = CGFloat((rgba & 0x00FF0000) >> 16) / 255
            let b = CGFloat((rgba & 0x0000FF00) >> 8) / 255
            let a = CGFloat(rgba & 0x000000FF) / 255
            self.init(red: r, green: g, blue: b, alpha: a)
        } else {
            return nil
        }
    }
}
