import AVFoundation
import AVKit
import UIKit

/// The trigger of the counter's scanner head (ADR-070): nothing is accepted until it is pulled, and one pull accepts
/// one code or gives up after `window`. Plain values, so it's testable without a camera.
struct ScanTrigger: Equatable, Sendable {
    static let window: TimeInterval = 2.5

    private(set) var armedUntil: TimeInterval?

    var isArmed: Bool { armedUntil != nil }

    mutating func pull(at now: TimeInterval) { armedUntil = now + Self.window }

    /// A code seen by the camera: taken only while the trigger is pulled, and then the trigger lets go.
    mutating func accept(at now: TimeInterval) -> Bool {
        guard let until = armedUntil, now <= until else { return false }
        armedUntil = nil
        return true
    }

    /// The pull ran out with nothing read.
    mutating func expire(at now: TimeInterval) -> Bool {
        guard let until = armedUntil, now >= until else { return false }
        armedUntil = nil
        return true
    }

    mutating func release() { armedUntil = nil }
}

/// Where the page's window is, in page pixels (`scan-head` open/move).
struct ScanHeadPlacement: Decodable, Equatable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var radius: Double?

    /// Nothing sensible to draw: a hidden or collapsed window.
    var isEmpty: Bool { width < 1 || height < 1 }

    var frame: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

/// The camera, its codes and its torch. The session is only touched from `queue` after configuration.
final class ScanHeadCamera: NSObject, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    let output = AVCaptureMetadataOutput()
    private let queue = DispatchQueue(label: "com.simpleworks.beans.scan-head")
    private var device: AVCaptureDevice?
    private var onCode: (@MainActor (String, AVMetadataObject.ObjectType) -> Void)?

    func configure(onCode: @escaping @MainActor (String, AVMetadataObject.ObjectType) -> Void) -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        guard session.canAddOutput(output) else { return false }
        session.addOutput(output)
        let supported = ScanSymbology.avObjectTypes.filter { output.availableMetadataObjectTypes.contains($0) }
        guard !supported.isEmpty else { return false }
        output.metadataObjectTypes = supported
        output.setMetadataObjectsDelegate(self, queue: .main)
        // Labels are read close up: focus near first.
        if (try? device.lockForConfiguration()) != nil {
            if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            device.unlockForConfiguration()
        }
        self.device = device
        self.onCode = onCode
        return true
    }

    func start(then ready: @escaping @Sendable () -> Void) {
        queue.async { [session] in
            session.startRunning()
            ready()
        }
    }

    func stop() {
        setTorch(false)
        queue.async { [session] in session.stopRunning() }
    }

    var hasTorch: Bool { device?.hasTorch ?? false }

    func setTorch(_ on: Bool) {
        guard let device, device.hasTorch, (try? device.lockForConfiguration()) != nil else { return }
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject, let value = object.stringValue else { return }
        let type = object.type
        MainActor.assumeIsolated { onCode?(value, type) }
    }
}

/// The counter's camera window (ADR-070), laid over the page's own window and scrolled with the page (it lives in the
/// web view's scroll view, at the window's page position). It draws what the page leaves to it: the picture, the
/// corners, the laser, a flash on a read, a torch and a close button. The trigger is a tap on the window, the page's
/// SCAN button (`trigger`) or, where iOS allows it (17.2+, with the camera running), the side buttons: volume and,
/// on iPhone 16, Camera Control.
@MainActor
final class ScanHeadView: UIView {
    enum Event {
        case ready
        case pressed
        case read(ScannedCode)
        case miss
        case closed
        case error(String)
    }

    var onEvent: ((Event) -> Void)?

    private let camera = ScanHeadCamera()
    private let previewLayer: AVCaptureVideoPreviewLayer
    private let laser = CALayer()
    private let corners = CAShapeLayer()
    private let flash = UIView()
    private let closeButton = UIButton(type: .system)
    private let torchButton = UIButton(type: .system)
    private var trigger = ScanTrigger()
    private var missTask: Task<Void, Never>?
    private var running = false
    private var torchOn = false

    private static let red = UIColor(red: 1, green: 0.231, blue: 0.188, alpha: 1)
    private static let green = UIColor(red: 0.204, green: 0.78, blue: 0.349, alpha: 1)

    init() {
        previewLayer = AVCaptureVideoPreviewLayer(session: camera.session)
        super.init(frame: .zero)
        build()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func build() {
        backgroundColor = .black
        clipsToBounds = true
        layer.cornerCurve = .continuous
        isAccessibilityElement = true
        accessibilityLabel = "Scanner. Tap to scan, or press a volume button."
        accessibilityTraits = .button

        previewLayer.videoGravity = .resizeAspectFill
        layer.addSublayer(previewLayer)

        corners.strokeColor = UIColor.white.withAlphaComponent(0.55).cgColor
        corners.fillColor = UIColor.clear.cgColor
        corners.lineWidth = 2
        corners.lineCap = .round
        layer.addSublayer(corners)

        laser.backgroundColor = Self.red.cgColor
        laser.cornerRadius = 1
        laser.shadowColor = Self.red.cgColor
        laser.shadowRadius = 5
        laser.shadowOpacity = 0.9
        laser.shadowOffset = .zero
        layer.addSublayer(laser)

        flash.isUserInteractionEnabled = false
        flash.alpha = 0
        addSubview(flash)

        style(closeButton, symbol: "xmark", label: "Close the scanner")
        closeButton.addAction(UIAction { [weak self] _ in self?.onEvent?(.closed) }, for: .touchUpInside)
        addSubview(closeButton)
        style(torchButton, symbol: "flashlight.off.fill", label: "Torch")
        torchButton.addAction(UIAction { [weak self] _ in self?.toggleTorch() }, for: .touchUpInside)
        torchButton.isHidden = true
        addSubview(torchButton)

        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))

        if #available(iOS 17.2, *) {
            // The side buttons work as a shutter only while this app's camera is running and this view is on screen.
            addInteraction(AVCaptureEventInteraction { [weak self] event in
                guard event.phase == .began else { return }
                MainActor.assumeIsolated { self?.pull(pressed: true) }
            })
        }
    }

    private func style(_ button: UIButton, symbol: String, label: String) {
        var configuration = UIButton.Configuration.filled()
        configuration.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold))
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = UIColor.black.withAlphaComponent(0.55)
        configuration.baseForegroundColor = .white
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
        button.configuration = configuration
        button.accessibilityLabel = label
    }

    // MARK: Placing

    func place(_ placement: ScanHeadPlacement) {
        isHidden = placement.isEmpty
        frame = placement.frame
        layer.cornerRadius = placement.radius ?? 24
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = bounds
        laser.frame = CGRect(x: 12, y: bounds.midY - 1, width: max(0, bounds.width - 24), height: 2)
        corners.path = cornerPath(in: bounds.insetBy(dx: 14, dy: 12)).cgPath
        CATransaction.commit()
        flash.frame = bounds
        closeButton.frame = CGRect(x: bounds.maxX - 44, y: 0, width: 44, height: 44)
        torchButton.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        aimAtTheLine()
    }

    private func cornerPath(in box: CGRect) -> UIBezierPath {
        let arm: CGFloat = 18
        let path = UIBezierPath()
        for (corner, dx, dy) in [(CGPoint(x: box.minX, y: box.minY), arm, arm), (CGPoint(x: box.maxX, y: box.minY), -arm, arm),
                                 (CGPoint(x: box.minX, y: box.maxY), arm, -arm), (CGPoint(x: box.maxX, y: box.maxY), -arm, -arm)] {
            path.move(to: CGPoint(x: corner.x + dx, y: corner.y))
            path.addLine(to: corner)
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + dy))
        }
        return path
    }

    /// Codes are read only from the band around the line, so a label beside the one aimed at isn't counted.
    private func aimAtTheLine() {
        guard running, bounds.height > 0 else { return }
        let band = bounds.insetBy(dx: 0, dy: bounds.height * 0.2)
        camera.output.rectOfInterest = previewLayer.metadataOutputRectConverted(fromLayerRect: band)
    }

    // MARK: Camera

    func start() {
        Task { @MainActor in
            var allowed = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                allowed = await AVCaptureDevice.requestAccess(for: .video)
            }
            guard allowed else {
                onEvent?(.error("camera_denied"))
                return
            }
            let configured = camera.configure { [weak self] raw, type in
                guard let symbology = ScanSymbology(av: type) else { return }
                self?.found(ScannedCode.normalized(code: raw, symbology: symbology))
            }
            guard configured else {
                onEvent?(.error("unavailable"))
                return
            }
            camera.start { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    self.running = true
                    self.torchButton.isHidden = !self.camera.hasTorch
                    self.aimAtTheLine()
                    self.onEvent?(.ready)
                }
            }
        }
    }

    func stop() {
        missTask?.cancel()
        trigger.release()
        running = false
        camera.stop()
    }

    private func toggleTorch() {
        torchOn.toggle()
        camera.setTorch(torchOn)
        torchButton.configuration?.image = UIImage(systemName: torchOn ? "flashlight.on.fill" : "flashlight.off.fill",
                                                   withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold))
    }

    // MARK: Trigger

    @objc private func tapped() { pull(pressed: true) }

    /// `pressed`: pulled here (a tap, a side button), so the page is told to show it. The page's own SCAN button
    /// sends `trigger` and already shows it.
    func pull(pressed: Bool) {
        guard running else { return }
        if pressed {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            onEvent?(.pressed)
        }
        trigger.pull(at: ProcessInfo.processInfo.systemUptime)
        showReading(true)
        missTask?.cancel()
        missTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(ScanTrigger.window))
            guard let self, !Task.isCancelled else { return }
            if self.trigger.expire(at: ProcessInfo.processInfo.systemUptime) {
                self.showReading(false)
                self.onEvent?(.miss)
            }
        }
    }

    private func found(_ scanned: ScannedCode) {
        guard trigger.accept(at: ProcessInfo.processInfo.systemUptime) else { return }
        missTask?.cancel()
        showReading(false)
        showRead()
        onEvent?(.read(scanned))
    }

    private func showReading(_ reading: Bool) {
        laser.removeAnimation(forKey: "reading")
        guard reading else { return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 0.45
        pulse.toValue = 1
        pulse.duration = 0.3
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        laser.add(pulse, forKey: "reading")
    }

    private func showRead() {
        laser.backgroundColor = Self.green.cgColor
        laser.shadowColor = Self.green.cgColor
        flash.backgroundColor = Self.green
        flash.alpha = 0.35
        UIView.animate(withDuration: 0.45, delay: 0.1) { self.flash.alpha = 0 }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(650))
            guard let self else { return }
            self.laser.backgroundColor = Self.red.cgColor
            self.laser.shadowColor = Self.red.cgColor
        }
    }
}
