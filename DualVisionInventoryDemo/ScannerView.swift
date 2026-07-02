import SwiftUI
import VisionKit
import UIKit

/// Wraps a single DataScannerViewController session so live barcode/QR
/// detection and manual "no code, photograph it" capture share one
/// running camera feed — no session teardown/rebuild between modes.
struct ScannerView: UIViewControllerRepresentable {

    var onCodeRecognized: (String, ScanSource) -> Void
    var onManualCapture: (UIImage) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCodeRecognized: onCodeRecognized, onManualCapture: onManualCapture)
    }

    func makeUIViewController(context: Context) -> ScannerHostViewController {
        let host = ScannerHostViewController(coordinator: context.coordinator)
        context.coordinator.host = host
        return host
    }

    func updateUIViewController(_ uiViewController: ScannerHostViewController, context: Context) {
        // No dynamic updates needed for the MVP.
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCodeRecognized: (String, ScanSource) -> Void
        let onManualCapture: (UIImage) -> Void
        weak var host: ScannerHostViewController?

        init(onCodeRecognized: @escaping (String, ScanSource) -> Void,
             onManualCapture: @escaping (UIImage) -> Void) {
            self.onCodeRecognized = onCodeRecognized
            self.onManualCapture = onManualCapture
        }

        func dataScanner(_ dataScanner: DataScannerViewController,
                          didAdd addedItems: [RecognizedItem],
                          allItems: [RecognizedItem]) {
            for item in addedItems {
                guard case let .barcode(barcode) = item,
                      let payload = barcode.payloadStringValue else { continue }
                let source: ScanSource = (barcode.observation.symbology == .qr) ? .qr : .barcode
                onCodeRecognized(payload, source)
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController,
                          becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            print("Scanner unavailable: \(error.localizedDescription)")
        }
    }
}

/// Hosts the DataScannerViewController plus a custom overlay button for
/// manual photo capture (the "no barcode on this item" path).
final class ScannerHostViewController: UIViewController {

    private let coordinator: ScannerView.Coordinator
    private var scanner: DataScannerViewController?

    init(coordinator: ScannerView.Coordinator) {
        self.coordinator = coordinator
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        guard DataScannerViewController.isSupported, DataScannerViewController.isAvailable else {
            showUnsupportedMessage()
            return
        }

        let scanner = DataScannerViewController(
            recognizedDataTypes: [
                .barcode(symbologies: [.qr, .ean13, .ean8, .upce, .code128])
            ],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: true,
            isHighlightingEnabled: true
        )
        scanner.delegate = coordinator
        self.scanner = scanner

        addChild(scanner)
        view.addSubview(scanner.view)
        scanner.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scanner.view.topAnchor.constraint(equalTo: view.topAnchor),
            scanner.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scanner.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scanner.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        scanner.didMove(toParent: self)

        addManualCaptureButton()

        try? scanner.startScanning()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        scanner?.stopScanning()
    }

    private func addManualCaptureButton() {
        var config = UIButton.Configuration.filled()
        config.title = "No barcode — photograph it"
        config.image = UIImage(systemName: "camera.fill")
        config.imagePadding = 8
        config.baseBackgroundColor = .systemIndigo
        config.cornerStyle = .capsule

        let button = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in
            self?.captureForVisionAgent()
        })
        button.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(button)

        NSLayoutConstraint.activate([
            button.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            button.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
        ])
    }

    private func captureForVisionAgent() {
        guard let scanner else { return }
        Task {
            do {
                let photo = try await scanner.capturePhoto()
                coordinator.onManualCapture(photo)
            } catch {
                print("capturePhoto failed: \(error.localizedDescription)")
            }
        }
    }

    private func showUnsupportedMessage() {
        let label = UILabel()
        label.text = "This device doesn't support live data scanning.\n(Needs Neural Engine, iOS 16+, and a real device — not the Simulator.)"
        label.textColor = .white
        label.numberOfLines = 0
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32),
        ])
    }
}
