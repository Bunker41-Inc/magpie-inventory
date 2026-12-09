package ca.bunker41.magpie.scanner

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Rect
import android.graphics.RectF
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import android.util.Size
import android.view.View
import android.widget.ImageButton
import android.widget.TextView
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.TorchState
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.mlkit.vision.MlKitAnalyzer
import androidx.camera.view.CameraController
import androidx.camera.view.LifecycleCameraController
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.isVisible
import androidx.core.view.updatePadding
import ca.bunker41.magpie.R
import ca.bunker41.magpie.haptics.Haptics
import com.google.android.material.button.MaterialButton
import com.google.mlkit.vision.barcode.BarcodeScanner
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode

/**
 * Full-screen native scanner: CameraX PreviewView + ML Kit barcode analyzer (bundled model).
 *
 * - Single-shot (`continuous: false`): closes after the first code (closest to the centre).
 * - Continuous: stays open, replies once per accepted code, ignores the same code within
 *   1.5 s ([ScanDebouncer]), plays a success haptic per accepted code, shows a running count.
 *   Only codes overlapping the on-screen guide frame are accepted, so neighbouring labels on a
 *   shelf aren't counted by accident.
 * - Torch toggle when the camera has a flash unit.
 * - Runtime CAMERA permission with a rationale panel and a denied panel linking to Settings.
 *
 * Results are delivered through [ScanSessions]; this activity has no inventory knowledge.
 */
class ScannerActivity : AppCompatActivity() {
    private enum class State { STARTING, RATIONALE, SCANNING, DENIED, UNAVAILABLE, FINISHED }

    private lateinit var sessionId: String
    private var continuous = false
    private var state = State.STARTING
    private var ended = false
    private var acceptedCount = 0
    private var torchOn = false

    private val debouncer = ScanDebouncer()
    private var controller: LifecycleCameraController? = null
    private var barcodeScanner: BarcodeScanner? = null

    private lateinit var previewView: PreviewView
    private lateinit var frame: View
    private lateinit var torchButton: ImageButton
    private lateinit var countView: TextView
    private lateinit var lastCodeView: TextView
    private lateinit var messagePanel: View

    private val permissionLauncher = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        when {
            granted -> startCamera()
            shouldShowRequestPermissionRationale(Manifest.permission.CAMERA) -> showRationale()
            else -> showDenied()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)

        val id = intent.getStringExtra(EXTRA_SESSION)
        if (id == null || !ScanSessions.isOpen(id)) {
            // The page that asked for the scan is gone (e.g. process death); nothing to reply to.
            ended = true
            finish()
            return
        }
        sessionId = id
        continuous = intent.getBooleanExtra(EXTRA_CONTINUOUS, false)

        setContentView(R.layout.activity_scanner)
        previewView = findViewById(R.id.preview)
        frame = findViewById(R.id.frame)
        torchButton = findViewById(R.id.torch)
        countView = findViewById(R.id.count)
        lastCodeView = findViewById(R.id.last_code)
        messagePanel = findViewById(R.id.message_panel)

        findViewById<TextView>(R.id.title).text =
            intent.getStringExtra(EXTRA_TITLE)?.takeIf { it.isNotBlank() } ?: getString(R.string.scanner_default_title)
        findViewById<View>(R.id.close).setOnClickListener { endSession(closeOutcome()) }
        findViewById<MaterialButton>(R.id.done).apply {
            isVisible = continuous
            setOnClickListener { endSession(ScanSessions.End.Cancelled) }
        }
        torchButton.setOnClickListener { controller?.enableTorch(!torchOn) }
        onBackPressedDispatcher.addCallback(this, object : androidx.activity.OnBackPressedCallback(true) {
            override fun handleOnBackPressed() = endSession(closeOutcome())
        })
        applyInsets()

        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)) {
            showUnavailable()
        } else {
            checkPermissionAndStart()
        }
    }

    override fun onResume() {
        super.onResume()
        // Returning from Settings after granting the permission.
        if (state == State.DENIED && hasCameraPermission()) startCamera()
    }

    override fun onDestroy() {
        super.onDestroy()
        barcodeScanner?.close()
        if (!isChangingConfigurations && !ended && ::sessionId.isInitialized) {
            ended = true
            ScanSessions.end(sessionId, closeOutcome())
        }
    }

    // ---- permission -----------------------------------------------------------

    private fun hasCameraPermission() =
        ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    private fun checkPermissionAndStart() {
        when {
            hasCameraPermission() -> startCamera()
            shouldShowRequestPermissionRationale(Manifest.permission.CAMERA) -> showRationale()
            // First request, or permanently denied (the system then answers "denied" immediately
            // without UI, and the callback shows the denied panel).
            else -> permissionLauncher.launch(Manifest.permission.CAMERA)
        }
    }

    private fun showRationale() {
        state = State.RATIONALE
        showMessage(
            title = R.string.scanner_permission_title,
            body = R.string.scanner_permission_rationale,
            primary = R.string.scanner_permission_continue,
        ) { permissionLauncher.launch(Manifest.permission.CAMERA) }
    }

    private fun showDenied() {
        state = State.DENIED
        showMessage(
            title = R.string.scanner_permission_denied_title,
            body = R.string.scanner_permission_denied_body,
            primary = R.string.scanner_open_settings,
        ) {
            startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        }
    }

    private fun showUnavailable() {
        state = State.UNAVAILABLE
        controller?.unbind()
        showMessage(
            title = R.string.scanner_unavailable_title,
            body = R.string.scanner_unavailable_body,
            primary = null,
        ) {}
    }

    private fun showMessage(title: Int, body: Int, primary: Int?, onPrimary: () -> Unit) {
        frame.isVisible = false
        findViewById<View>(R.id.bottom_bar).isVisible = false
        messagePanel.isVisible = true
        findViewById<TextView>(R.id.message_title).setText(title)
        findViewById<TextView>(R.id.message_body).setText(body)
        findViewById<MaterialButton>(R.id.message_primary).apply {
            isVisible = primary != null
            primary?.let { setText(it) }
            setOnClickListener { onPrimary() }
        }
        findViewById<View>(R.id.message_secondary).setOnClickListener { endSession(closeOutcome()) }
    }

    private fun hideMessage() {
        messagePanel.isVisible = false
        frame.isVisible = true
        findViewById<View>(R.id.bottom_bar).isVisible = true
    }

    // ---- camera ---------------------------------------------------------------

    private fun startCamera() {
        if (state == State.SCANNING) return
        state = State.SCANNING
        hideMessage()

        val scanner = BarcodeScanning.getClient(
            BarcodeScannerOptions.Builder()
                .setBarcodeFormats(Symbology.mlKitFormats.first(), *Symbology.mlKitFormats.drop(1).toIntArray())
                .build()
        )
        barcodeScanner = scanner
        val mainExecutor = ContextCompat.getMainExecutor(this)

        val cameraController = LifecycleCameraController(this).apply {
            setEnabledUseCases(CameraController.IMAGE_ANALYSIS)
            imageAnalysisBackpressureStrategy = ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST
            imageAnalysisResolutionSelector = ResolutionSelector.Builder()
                .setResolutionStrategy(
                    ResolutionStrategy(Size(1280, 720), ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER)
                )
                .build()
            setImageAnalysisAnalyzer(
                mainExecutor,
                MlKitAnalyzer(listOf(scanner), ImageAnalysis.COORDINATE_SYSTEM_VIEW_REFERENCED, mainExecutor) { result ->
                    result.getValue(scanner)?.let { onBarcodes(it) }
                },
            )
        }
        controller = cameraController
        previewView.controller = cameraController

        try {
            cameraController.bindToLifecycle(this)
        } catch (e: Exception) {
            Log.w(TAG, "Camera bind failed", e)
            showUnavailable()
            return
        }

        cameraController.initializationFuture.addListener({
            try {
                cameraController.initializationFuture.get()
                if (!cameraController.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA)) {
                    if (cameraController.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA)) {
                        cameraController.cameraSelector = CameraSelector.DEFAULT_FRONT_CAMERA
                    } else {
                        showUnavailable()
                        return@addListener
                    }
                }
                torchButton.visibility = if (cameraController.cameraInfo?.hasFlashUnit() == true) View.VISIBLE else View.INVISIBLE
            } catch (e: Exception) {
                Log.w(TAG, "Camera initialization failed", e)
                showUnavailable()
            }
        }, mainExecutor)

        cameraController.torchState.observe(this) { torch ->
            torchOn = torch == TorchState.ON
            torchButton.setImageResource(if (torchOn) R.drawable.ic_flash_on else R.drawable.ic_flash_off)
            torchButton.contentDescription = getString(if (torchOn) R.string.scanner_torch_off else R.string.scanner_torch_on)
        }
    }

    private fun onBarcodes(barcodes: List<Barcode>) {
        if (state != State.SCANNING || ended) return
        val reads = barcodes.mapNotNull { barcode ->
            val code = (barcode.rawValue ?: barcode.displayValue)?.trim()
            if (code.isNullOrEmpty()) null else Read(code, Symbology.fromMlKit(barcode.format), barcode.boundingBox)
        }
        if (reads.isEmpty()) return

        if (!continuous) {
            val best = reads.minByOrNull { it.distanceToCenter() } ?: return
            Haptics.perform(this, previewView, Haptics.Style.LIGHT)
            ScanSessions.deliver(sessionId, ScanSessions.ScanResult(best.code, best.symbology))
            endSession(ScanSessions.End.Completed)
            return
        }

        val guide = guideRect()
        val now = SystemClock.elapsedRealtime()
        reads.filter { read -> read.box == null || RectF(read.box).intersects(guide.left, guide.top, guide.right, guide.bottom) }
            .filter { debouncer.accept(it.code, now) }
            .forEach { read ->
                ScanSessions.deliver(sessionId, ScanSessions.ScanResult(read.code, read.symbology))
                acceptedCount++
                Haptics.perform(this, previewView, Haptics.Style.SUCCESS)
                showAccepted(read.code)
            }
    }

    private fun showAccepted(code: String) {
        countView.isVisible = true
        countView.text = resources.getQuantityString(R.plurals.scanner_count, acceptedCount, acceptedCount)
        lastCodeView.isVisible = true
        lastCodeView.text = code
        frame.setBackgroundResource(R.drawable.scanner_frame_accept)
        frame.removeCallbacks(resetFrame)
        frame.postDelayed(resetFrame, 300)
    }

    private val resetFrame = Runnable { frame.setBackgroundResource(R.drawable.scanner_frame) }

    /** The guide frame in PreviewView coordinates (both fill the same parent), slightly enlarged. */
    private fun guideRect(): RectF {
        val margin = 0.15f
        val w = frame.width * margin
        val h = frame.height * margin
        return RectF(frame.left - w, frame.top - h, frame.right + w, frame.bottom + h)
    }

    private data class Read(val code: String, val symbology: String, val box: Rect?)

    private fun Read.distanceToCenter(): Float {
        val b = box ?: return Float.MAX_VALUE
        val dx = b.exactCenterX() - previewView.width / 2f
        val dy = b.exactCenterY() - previewView.height / 2f
        return dx * dx + dy * dy
    }

    // ---- lifecycle helpers ---------------------------------------------------

    private fun closeOutcome(): ScanSessions.End = when (state) {
        State.DENIED, State.RATIONALE -> ScanSessions.End.Failed(ScanSessions.ERROR_CAMERA_DENIED)
        State.UNAVAILABLE -> ScanSessions.End.Failed(ScanSessions.ERROR_UNAVAILABLE)
        else -> ScanSessions.End.Cancelled
    }

    private fun endSession(end: ScanSessions.End) {
        if (!ended) {
            ended = true
            state = State.FINISHED
            controller?.clearImageAnalysisAnalyzer()
            ScanSessions.end(sessionId, end)
        }
        finish()
    }

    private fun applyInsets() {
        val topBar = findViewById<View>(R.id.top_bar)
        val bottomBar = findViewById<View>(R.id.bottom_bar)
        val topPad = topBar.paddingTop
        val bottomPad = bottomBar.paddingBottom
        ViewCompat.setOnApplyWindowInsetsListener(findViewById(R.id.scanner_root)) { _, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            topBar.updatePadding(top = topPad + bars.top, left = bars.left, right = bars.right)
            bottomBar.updatePadding(bottom = bottomPad + bars.bottom, left = bars.left, right = bars.right)
            insets
        }
    }

    companion object {
        private const val TAG = "MagpieScanner"
        private const val EXTRA_SESSION = "session"
        private const val EXTRA_MODE = "mode"
        private const val EXTRA_CONTINUOUS = "continuous"
        private const val EXTRA_TITLE = "title"

        fun intent(context: Context, sessionId: String, mode: String, continuous: Boolean, title: String?): Intent =
            Intent(context, ScannerActivity::class.java)
                .putExtra(EXTRA_SESSION, sessionId)
                .putExtra(EXTRA_MODE, mode)
                .putExtra(EXTRA_CONTINUOUS, continuous)
                .putExtra(EXTRA_TITLE, title)
    }
}
