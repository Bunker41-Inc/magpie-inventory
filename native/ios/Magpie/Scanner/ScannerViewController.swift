import AVFoundation
import UIKit
import VisionKit

/// Full-screen scanner. VisionKit DataScanner when supported and available, otherwise AVFoundation.
@MainActor
final class ScannerViewController: UIViewController {
    struct Options {
        let title: String
        let continuous: Bool
    }

    enum Failure: String {
        case cameraDenied = "camera_denied"
        case unavailable
    }

    var onCode: ((ScannedCode) -> Void)?
    var onCancel: (() -> Void)?
    var onFailure: ((Failure) -> Void)?

    private let options: Options
    private var debouncer = ScanDebouncer()
    private var finished = false
    private var didPrepare = false

    private var dataScanner: DataScannerViewController?
    private var avScanner: AVScanSession?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private let torchButton = UIButton(type: .system)
    private var torchOn = false
    private var deniedView: UIView?

    init(options: Options) {
        self.options = options
        super.init(nibName: nil, bundle: nil)
        isModalInPresentation = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        buildControls()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didPrepare else { return }
        didPrepare = true
        Task { await prepare() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override var prefersStatusBarHidden: Bool { true }

    // MARK: Setup

    private func buildControls() {
        var close = UIButton.Configuration.filled()
        close.image = UIImage(systemName: "xmark")
        close.cornerStyle = .capsule
        close.baseBackgroundColor = UIColor.black.withAlphaComponent(0.55)
        close.baseForegroundColor = .white
        let closeButton = UIButton(configuration: close, primaryAction: UIAction { [weak self] _ in self?.cancel() })
        closeButton.accessibilityLabel = "Close scanner"

        var torch = UIButton.Configuration.filled()
        torch.image = UIImage(systemName: "flashlight.off.fill")
        torch.cornerStyle = .capsule
        torch.baseBackgroundColor = UIColor.black.withAlphaComponent(0.55)
        torch.baseForegroundColor = .white
        torchButton.configuration = torch
        torchButton.addAction(UIAction { [weak self] _ in self?.toggleTorch() }, for: .touchUpInside)
        torchButton.accessibilityLabel = "Torch"
        torchButton.isHidden = !Torch.isAvailable

        let titleLabel = UILabel()
        titleLabel.text = options.title
        titleLabel.textColor = .white
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        titleLabel.adjustsFontForContentSizeCategory = true

        for v in [closeButton, torchButton, titleLabel] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            closeButton.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            closeButton.topAnchor.constraint(equalTo: guide.topAnchor, constant: 12),
            closeButton.widthAnchor.constraint(equalToConstant: 44),
            closeButton.heightAnchor.constraint(equalToConstant: 44),
            titleLabel.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
            titleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            torchButton.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -20),
            torchButton.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -24),
            torchButton.widthAnchor.constraint(equalToConstant: 56),
            torchButton.heightAnchor.constraint(equalToConstant: 56),
        ])
    }

    private func prepare() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startBackend()
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            granted ? startBackend() : showDenied()
        default:
            showDenied()
        }
    }

    private func startBackend() {
        guard AVCaptureDevice.default(for: .video) != nil else {
            fail(.unavailable)
            return
        }
        if DataScannerViewController.isSupported, DataScannerViewController.isAvailable, startDataScanner() { return }
        startAVFallback()
    }

    private func startDataScanner() -> Bool {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: ScanSymbology.visionSymbologies)],
            qualityLevel: .accurate,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = self
        addChild(scanner)
        scanner.view.frame = view.bounds
        scanner.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.insertSubview(scanner.view, at: 0)
        scanner.didMove(toParent: self)
        do {
            try scanner.startScanning()
            dataScanner = scanner
            return true
        } catch {
            scanner.willMove(toParent: nil)
            scanner.view.removeFromSuperview()
            scanner.removeFromParent()
            return false
        }
    }

    private func startAVFallback() {
        let session = AVScanSession()
        guard session.configure(onCode: { [weak self] raw, type in
            guard let self, let symbology = ScanSymbology(av: type) else { return }
            self.handle(raw: raw, symbology: symbology)
        }) else {
            fail(.unavailable)
            return
        }
        let layer = AVCaptureVideoPreviewLayer(session: session.session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.insertSublayer(layer, at: 0)
        previewLayer = layer
        avScanner = session
        session.start()
    }

    // MARK: Results

    fileprivate func handle(raw: String, symbology: ScanSymbology) {
        guard !finished else { return }
        guard debouncer.shouldAccept(raw, at: ProcessInfo.processInfo.systemUptime) else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let scanned = ScannedCode.normalized(code: raw, symbology: symbology)
        if options.continuous {
            onCode?(scanned)
        } else {
            // Close first: whatever the code opens (the web scan page is a modal)
            // can't be presented while the scanner is still on screen.
            let onCode = onCode
            close { onCode?(scanned) }
        }
    }

    private func cancel() {
        close(then: onCancel)
    }

    private func fail(_ failure: Failure) {
        guard !finished else { return }
        onFailure?(failure)
        if failure == .unavailable { close(then: nil) }
    }

    private func close(then completion: (() -> Void)?) {
        guard !finished else { return }
        finished = true
        stopCapture()
        dismiss(animated: true) { completion?() }
    }

    private func stopCapture() {
        dataScanner?.stopScanning()
        avScanner?.stop()
        if torchOn { Torch.set(false); torchOn = false }
    }

    // MARK: Torch

    private func toggleTorch() {
        torchOn.toggle()
        Torch.set(torchOn)
        torchButton.configuration?.image = UIImage(systemName: torchOn ? "flashlight.on.fill" : "flashlight.off.fill")
        torchButton.accessibilityValue = torchOn ? "On" : "Off"
    }

    // MARK: Denied state

    private func showDenied() {
        guard deniedView == nil else { return }
        let label = UILabel()
        label.text = "Camera access is off. Allow it in Settings to scan barcodes."
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true

        var config = UIButton.Configuration.borderedProminent()
        config.title = "Open Settings"
        let button = UIButton(configuration: config, primaryAction: UIAction { _ in
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        })

        let stack = UIStackView(arrangedSubviews: [label, button])
        stack.axis = .vertical
        stack.spacing = 20
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor, constant: -16),
        ])
        deniedView = stack
        torchButton.isHidden = true
        fail(.cameraDenied)
    }
}

extension ScannerViewController: DataScannerViewControllerDelegate {
    func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        for item in addedItems {
            guard case .barcode(let barcode) = item,
                  let value = barcode.payloadStringValue,
                  let symbology = ScanSymbology(vision: barcode.observation.symbology) else { continue }
            handle(raw: value, symbology: symbology)
        }
    }
}

enum Torch {
    static var isAvailable: Bool { AVCaptureDevice.default(for: .video)?.hasTorch == true }

    static func set(_ on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
        } catch {}
    }
}

/// AVFoundation fallback. The session is only touched from `queue` after configuration.
final class AVScanSession: NSObject, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "ca.bunker41.magpieinventory.scanner-session")
    private var onCode: (@MainActor (String, AVMetadataObject.ObjectType) -> Void)?

    func configure(onCode: @escaping @MainActor (String, AVMetadataObject.ObjectType) -> Void) -> Bool {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return false }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return false }
        session.addOutput(output)
        let supported = ScanSymbology.avObjectTypes.filter { output.availableMetadataObjectTypes.contains($0) }
        guard !supported.isEmpty else { return false }
        output.metadataObjectTypes = supported
        output.setMetadataObjectsDelegate(self, queue: .main)
        self.onCode = onCode
        return true
    }

    func start() { queue.async { [session] in session.startRunning() } }
    func stop() { queue.async { [session] in session.stopRunning() } }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue else { return }
        let type = object.type
        MainActor.assumeIsolated { onCode?(value, type) }
    }
}
