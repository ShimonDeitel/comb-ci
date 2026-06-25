import SwiftUI
import VisionKit
import PhotosUI

/// A thin wrapper around `VNDocumentCameraViewController` so SwiftUI can present the system
/// document camera. Returns the highest-quality captured page image. The image is handed straight
/// to on-device OCR and never written to disk.
struct DocumentCameraView: UIViewControllerRepresentable {
    var onScan: (UIImage) -> Void
    var onCancel: () -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentCameraView
        init(_ parent: DocumentCameraView) { self.parent = parent }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            // Use the first captured page.
            if scan.pageCount > 0 {
                let image = scan.imageOfPage(at: 0)
                parent.onScan(image)
            } else {
                parent.onCancel()
            }
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.onCancel()
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFailWithError error: Error) {
            parent.onCancel()
        }
    }
}

/// Convenience: is the document camera available on this device? (Simulator returns false.)
enum DocScanner {
    static var isCameraAvailable: Bool { VNDocumentCameraViewController.isSupported }
}
