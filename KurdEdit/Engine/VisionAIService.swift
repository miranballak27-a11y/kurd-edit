import Foundation
import UIKit
import Vision
import CoreImage
import Speech

@MainActor
final class VisionAIService: ObservableObject {
    static let shared = VisionAIService()

    private let ciContext = CIContext()

    /// Removes the background of an image on-device using Apple Vision.
    func removeBackground(from image: UIImage) async throws -> UIImage {
        guard let cgImage = image.cgImage else { return image }
        let ciImage = CIImage(cgImage: cgImage)

        if #available(iOS 17.0, *) {
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try handler.perform([request])
            if let result = request.results?.first {
                let maskedBuffer = try result.generateMaskedImage(
                    ofInstances: result.allInstances,
                    from: handler,
                    croppedToInstancesExtent: false
                )
                let outputCI = CIImage(cvPixelBuffer: maskedBuffer)
                if let outCG = ciContext.createCGImage(outputCI, from: outputCI.extent) {
                    return UIImage(cgImage: outCG, scale: image.scale, orientation: image.imageOrientation)
                }
            }
        }

        // Fallback for iOS 16: Person segmentation matte
        let personReq = VNGeneratePersonSegmentationRequest()
        personReq.qualityLevel = .accurate
        personReq.outputPixelFormat = kCVPixelFormatType_OneComponent8
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([personReq])

        guard let maskBuffer = personReq.results?.first?.pixelBuffer else {
            return image
        }
        var maskCI = CIImage(cvPixelBuffer: maskBuffer)
        let scaleX = ciImage.extent.width / maskCI.extent.width
        let scaleY = ciImage.extent.height / maskCI.extent.height
        maskCI = maskCI.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))

        let clearBG = CIImage(color: .clear).cropped(to: ciImage.extent)
        let blend = CIFilter(name: "CIBlendWithMask")
        blend?.setValue(ciImage, forKey: kCIInputImageKey)
        blend?.setValue(clearBG, forKey: kCIInputBackgroundImageKey)
        blend?.setValue(maskCI, forKey: kCIInputMaskImageKey)

        guard let output = blend?.outputImage,
              let outCG = ciContext.createCGImage(output, from: ciImage.extent) else {
            return image
        }
        return UIImage(cgImage: outCG, scale: image.scale, orientation: image.imageOrientation)
    }

    /// Generates timed captions from a video/audio file using on-device Speech recognition.
    func generateAutoCaptions(from mediaURL: URL, localeIdentifier: String = "en-US") async throws -> [TextOverlayItem] {
        let authStatus = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status)
            }
        }
        guard authStatus == .authorized else {
            throw NSError(domain: "KurdEdit.AI", code: 1, userInfo: [NSLocalizedDescriptionKey: "Speech recognition permission was denied."])
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier)),
              recognizer.isAvailable else {
            throw NSError(domain: "KurdEdit.AI", code: 2, userInfo: [NSLocalizedDescriptionKey: "Speech recognizer is unavailable for \(localeIdentifier)."])
        }

        let request = SFSpeechURLRecognitionRequest(url: mediaURL)
        request.shouldReportPartialResults = false

        let result: SFSpeechRecognitionResult = try await withCheckedThrowingContinuation { cont in
            recognizer.recognitionTask(with: request) { res, err in
                if let err {
                    cont.resume(throwing: err)
                    return
                }
                if let res, res.isFinal {
                    cont.resume(returning: res)
                }
            }
        }

        // Group segments into short 3-4 word caption phrases
        let segments = result.bestTranscription.segments
        var captions: [TextOverlayItem] = []
        var bucket: [SFTranscriptionSegment] = []

        for seg in segments {
            bucket.append(seg)
            if bucket.count >= 4 || seg == segments.last {
                let text = bucket.map(\.substring).joined(separator: " ")
                let start = bucket.first?.timestamp ?? 0
                let last = bucket.last
                let end = (last?.timestamp ?? start) + max(0.6, last?.duration ?? 0.6)
                captions.append(TextOverlayItem(
                    text: text,
                    fontSize: 38,
                    hexColor: "#E7F46B",
                    backgroundHex: "#0D0F12CC",
                    normalizedX: 0.5,
                    normalizedY: 0.82,
                    startTime: start,
                    endTime: end
                ))
                bucket.removeAll()
            }
        }
        return captions
    }
}
