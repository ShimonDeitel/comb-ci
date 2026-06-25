import Foundation
import Vision
import UIKit

/// On-device OCR + privacy redaction. The full-resolution photo never leaves this function:
/// we recognise text locally with Apple Vision, redact long digit runs (account/card numbers) down
/// to the last two digits, and return ONLY that scrubbed text for the AI call.
enum StatementOCR {

    enum OCRError: Error, LocalizedError {
        case noText
        var errorDescription: String? { "No readable text was found on that image." }
    }

    /// Recognise text in an image, on device, and return digit-redacted plain text.
    static func recognizeRedacted(in image: UIImage) async throws -> String {
        let raw = try await recognize(in: image)
        let redacted = redact(raw)
        guard !redacted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OCRError.noText
        }
        return redacted
    }

    /// Run Vision text recognition and join the lines top-to-bottom.
    static func recognize(in image: UIImage) async throws -> String {
        guard let cg = image.cgImage else { throw OCRError.noText }

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                // Sort roughly top-to-bottom (Vision y-origin is bottom-left).
                let lines = observations
                    .sorted { $0.boundingBox.origin.y > $1.boundingBox.origin.y }
                    .compactMap { $0.topCandidates(1).first?.string }
                let text = lines.joined(separator: "\n")
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    continuation.resume(throwing: OCRError.noText)
                } else {
                    continuation.resume(returning: text)
                }
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cg, orientation: cgOrientation(image), options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Replace any run of 5+ consecutive digits (account / card numbers) with a redacted token that
    /// keeps only the last two digits, so the AI never receives sensitive identifiers. Money amounts
    /// (which are short and contain a decimal) are left intact.
    static func redact(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\\d{5,}", options: []) else { return text }
        let ns = text as NSString
        var result = text
        // Work from the end so ranges stay valid.
        let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        for match in matches.reversed() {
            let digits = ns.substring(with: match.range)
            let last2 = String(digits.suffix(2))
            let replacement = "[REDACTED••\(last2)]"
            result = (result as NSString).replacingCharacters(in: match.range, with: replacement)
        }
        return result
    }

    private static func cgOrientation(_ image: UIImage) -> CGImagePropertyOrientation {
        switch image.imageOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
