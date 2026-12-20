import Observation
import PDFKit
import PencilKit
import SwiftData
import SwiftUI

struct PDFReadingView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var project: Project
    let usesCompactLayout: Bool
    @State private var viewModel = PDFReadingViewModel()

    var body: some View {
        @Bindable var viewModel = viewModel

        Group {
            if let pdfURL = viewModel.pdfURL(for: project) {
                VStack(spacing: 0) {
                    PDFKitView(
                        url: pdfURL,
                        isMarkupActive: viewModel.isMarkupActive,
                        readingPosition: viewModel.restoreReadingPosition(for: project),
                        markupError: $viewModel.markupError,
                        isMarkupEditingDisabled: $viewModel.isMarkupEditingDisabled,
                        onReadingPositionChanged: { position in
                            viewModel.saveReadingPosition(position, for: project, in: modelContext)
                        }
                    )
                    .background(LoopLineTheme.surface, in: RoundedRectangle(cornerRadius: LoopLineTheme.cornerRadius, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: LoopLineTheme.cornerRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: LoopLineTheme.cornerRadius, style: .continuous)
                            .stroke(
                                viewModel.isMarkupActive ? LoopLineTheme.readingGuide.opacity(0.9) : LoopLineTheme.readingStroke,
                                lineWidth: viewModel.isMarkupActive ? 2 : 1
                            )
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)

                    if !usesCompactLayout {
                        Label(viewModel.markupHintText, systemImage: viewModel.isMarkupActive ? "pencil.tip.crop.circle.fill" : "hand.draw")
                            .font(.caption.monospaced())
                            .foregroundStyle(LoopLineTheme.readingSecondaryText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                LoopLineTheme.mediaHintBackground,
                                in: RoundedRectangle(cornerRadius: LoopLineTheme.compactCornerRadius, style: .continuous)
                            )
                            .padding(.bottom, 16)
                            .accessibilityIdentifier("mediaReadingHint")
                    }
                }
                .background(LoopLineTheme.readingBackground.ignoresSafeArea())
            } else {
                VStack(spacing: 0) {
                    ContentUnavailableView(
                        "PDF Unavailable",
                        systemImage: "doc.richtext",
                        description: Text("The imported PDF could not be found.")
                    )
                    .foregroundStyle(LoopLineTheme.primaryText, LoopLineTheme.accent, LoopLineTheme.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .background(LoopLineTheme.readingBackground.ignoresSafeArea())
            }
        }
        .accessibilityIdentifier("pdfReadingMode")
        .toolbar {
            Button {
                viewModel.isMarkupActive.toggle()
            } label: {
                Label("Markup", systemImage: viewModel.isMarkupActive ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle")
            }
            .disabled(viewModel.isMarkupEditingDisabled)
            .accessibilityIdentifier(viewModel.isMarkupActive ? "pdfMarkupOn" : "pdfMarkupOff")
            .accessibilityLabel(
                viewModel.isMarkupEditingDisabled
                    ? "Markup Unavailable"
                    : (viewModel.isMarkupActive ? "Turn Markup Off" : "Turn Markup On")
            )
        }
        .alert(item: $viewModel.markupError) { error in
            Alert(
                title: Text("Markup Not Saved"),
                message: Text(error.message),
                dismissButton: .default(Text("OK"))
            )
        }
    }
}

private final class PDFMarkupPDFView: PDFView {
    var isMarkupModeActive = false {
        didSet {
            configurePDFNavigationForMarkup()
        }
    }

    private var originalMinimumTouchesByPan = [ObjectIdentifier: Int]()
    private let markupTestingStatus = UILabel()

    override var canBecomeFirstResponder: Bool {
        true
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        configurePDFNavigationForMarkup()
    }

    func configurePDFNavigationForMarkup() {
        configurePDFNavigationForMarkup(in: self)
    }

    func updateMarkupTestingStatus(pageIndex: Int, strokeCount: Int) {
        guard CommandLine.arguments.contains("-uiTesting") else { return }

        if markupTestingStatus.superview == nil {
            markupTestingStatus.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
            markupTestingStatus.alpha = 0.01
            markupTestingStatus.isAccessibilityElement = true
            markupTestingStatus.accessibilityIdentifier = "pdfMarkupTestStatus"
            addSubview(markupTestingStatus)
        }

        markupTestingStatus.accessibilityValue = "\(pageIndex):\(strokeCount)"
    }

    private func configurePDFNavigationForMarkup(in view: UIView) {
        if view is PKCanvasView {
            return
        }

        if let scrollView = view as? UIScrollView {
            let panGesture = scrollView.panGestureRecognizer
            let gestureID = ObjectIdentifier(panGesture)

            if originalMinimumTouchesByPan[gestureID] == nil {
                originalMinimumTouchesByPan[gestureID] = panGesture.minimumNumberOfTouches
            }

            if isMarkupModeActive {
                panGesture.minimumNumberOfTouches = max(panGesture.minimumNumberOfTouches, 2)
            } else if let originalMinimumTouches = originalMinimumTouchesByPan[gestureID] {
                panGesture.minimumNumberOfTouches = originalMinimumTouches
            }
        }

        view.subviews.forEach { configurePDFNavigationForMarkup(in: $0) }
    }
}

private struct PDFKitView: UIViewRepresentable {
    let url: URL
    let isMarkupActive: Bool
    let readingPosition: PDFReadingPosition
    @Binding var markupError: MarkupError?
    @Binding var isMarkupEditingDisabled: Bool
    let onReadingPositionChanged: (PDFReadingPosition) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            url: url,
            markupError: $markupError,
            isMarkupEditingDisabled: $isMarkupEditingDisabled,
            readingPosition: readingPosition,
            onReadingPositionChanged: onReadingPositionChanged
        )
    }

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFMarkupPDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = .clear
        pdfView.pageOverlayViewProvider = context.coordinator.overlayProvider
        pdfView.document = PDFDocument(url: url)

        context.coordinator.configure(
            pdfView: pdfView,
            isMarkupActive: isMarkupActive,
            readingPosition: readingPosition,
            onReadingPositionChanged: onReadingPositionChanged
        )
        return pdfView
    }

    func updateUIView(_ pdfView: PDFView, context: Context) {
        if context.coordinator.url != url || pdfView.document == nil {
            context.coordinator.reset(for: url)
            pdfView.document = PDFDocument(url: url)
            pdfView.pageOverlayViewProvider = context.coordinator.overlayProvider
        }

        context.coordinator.configure(
            pdfView: pdfView,
            isMarkupActive: isMarkupActive,
            readingPosition: readingPosition,
            onReadingPositionChanged: onReadingPositionChanged
        )
    }

    static func dismantleUIView(_ pdfView: PDFView, coordinator: Coordinator) {
        coordinator.teardown()
        pdfView.pageOverlayViewProvider = nil
    }

    final class Coordinator: NSObject {
        var url: URL

        private var isMarkupActive = false
        private var markupError: Binding<MarkupError?>
        private var isMarkupEditingDisabled: Binding<Bool>
        private var readingPosition: PDFReadingPosition
        private var onReadingPositionChanged: (PDFReadingPosition) -> Void
        private var hasRestoredReadingPosition = false
        private let markupToolPicker = MarkupToolPickerController()
        let overlayProvider: PDFMarkupOverlayProvider
        private weak var pdfView: PDFView?

        init(
            url: URL,
            markupError: Binding<MarkupError?>,
            isMarkupEditingDisabled: Binding<Bool>,
            readingPosition: PDFReadingPosition,
            onReadingPositionChanged: @escaping (PDFReadingPosition) -> Void
        ) {
            self.url = url
            self.markupError = markupError
            self.isMarkupEditingDisabled = isMarkupEditingDisabled
            self.readingPosition = readingPosition
            self.onReadingPositionChanged = onReadingPositionChanged
            self.overlayProvider = PDFMarkupOverlayProvider(
                storage: PDFMarkupStorage(pdfURL: url),
                markupToolPicker: markupToolPicker,
                onError: { message in
                    markupError.wrappedValue = MarkupError(message: message)
                }
            )
            super.init()

            NotificationCenter.default.addObserver(
                self,
                selector: #selector(saveBeforeAppResignsActive),
                name: UIApplication.willResignActiveNotification,
                object: nil
            )
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

        func teardown() {
            saveCurrentReadingPosition()
            overlayProvider.saveIfNeeded()
            overlayProvider.setMarkupActive(false)
            overlayProvider.detachFromPDFView()
            (pdfView as? PDFMarkupPDFView)?.isMarkupModeActive = false
            pdfView?.isInMarkupMode = false
        }

        @objc private func saveBeforeAppResignsActive() {
            saveCurrentReadingPosition()
            overlayProvider.saveIfNeeded()
        }

        func reset(for url: URL) {
            saveCurrentReadingPosition()
            overlayProvider.saveIfNeeded()
            overlayProvider.setMarkupActive(false)
            overlayProvider.detachFromPDFView()
            self.url = url
            overlayProvider.reset(storage: PDFMarkupStorage(pdfURL: url))
            hasRestoredReadingPosition = false
            isMarkupEditingDisabled.wrappedValue = false
        }

        private func restoreReadingPositionIfNeeded(in pdfView: PDFView) {
            guard !hasRestoredReadingPosition else { return }
            hasRestoredReadingPosition = true

            DispatchQueue.main.async { [weak self, weak pdfView] in
                guard let self,
                      let pdfView,
                      let currentPDFView = self.pdfView,
                      currentPDFView === pdfView,
                      let document = pdfView.document,
                      self.readingPosition.pageIndex < document.pageCount,
                      let page = document.page(at: self.readingPosition.pageIndex) else {
                    return
                }

                let bounds = page.bounds(for: .cropBox)
                let destination = PDFDestination(
                    page: page,
                    at: CGPoint(
                        x: bounds.midX,
                        y: bounds.minY + (bounds.height * self.readingPosition.verticalPosition)
                    )
                )
                pdfView.go(to: destination)
            }
        }

        private func saveCurrentReadingPosition() {
            guard let pdfView,
                  let document = pdfView.document else {
                return
            }

            let midpoint = CGPoint(x: pdfView.bounds.midX, y: pdfView.bounds.midY)
            guard let page = pdfView.page(for: midpoint, nearest: true) else {
                return
            }

            let pageIndex = document.index(for: page)
            let bounds = page.bounds(for: .cropBox)
            guard pageIndex >= 0, bounds.height > 0 else { return }

            let pagePoint = pdfView.convert(midpoint, to: page)
            let verticalPosition = min(max((pagePoint.y - bounds.minY) / bounds.height, 0), 1)
            onReadingPositionChanged(
                PDFReadingPosition(pageIndex: pageIndex, verticalPosition: verticalPosition)
            )
        }

        func configure(
            pdfView: PDFView,
            isMarkupActive: Bool,
            readingPosition: PDFReadingPosition,
            onReadingPositionChanged: @escaping (PDFReadingPosition) -> Void
        ) {
            self.pdfView = pdfView
            self.readingPosition = readingPosition
            self.onReadingPositionChanged = onReadingPositionChanged
            pdfView.pageOverlayViewProvider = overlayProvider
            overlayProvider.attach(to: pdfView)

            do {
                try overlayProvider.loadIfNeeded(for: pdfView.document)
            } catch {
                isMarkupEditingDisabled.wrappedValue = true
                markupError.wrappedValue = MarkupError(message: "The PDF markup could not be loaded.")
            }

            guard !isMarkupEditingDisabled.wrappedValue else {
                overlayProvider.setMarkupActive(false)
                pdfView.isInMarkupMode = false
                (pdfView as? PDFMarkupPDFView)?.isMarkupModeActive = false
                return
            }

            restoreReadingPositionIfNeeded(in: pdfView)
            let effectiveMarkupActive = isMarkupActive
            pdfView.isInMarkupMode = effectiveMarkupActive
            (pdfView as? PDFMarkupPDFView)?.isMarkupModeActive = effectiveMarkupActive
            overlayProvider.setMarkupActive(effectiveMarkupActive)

            guard self.isMarkupActive != effectiveMarkupActive else { return }

            self.isMarkupActive = effectiveMarkupActive
            pdfView.clearSelection()
        }
    }
}

private final class PDFMarkupOverlayProvider: NSObject, PDFPageOverlayViewProvider, PKCanvasViewDelegate {
    private let markupToolPicker: MarkupToolPickerController
    private let onError: (String) -> Void
    private var storage: PDFMarkupStorage
    private var drawingsByPage = [Int: PKDrawing]()
    private var overlaysByPage = [Int: PDFMarkupPageOverlay]()
    private var hasLoadedMarkups = false
    private var isMarkupActive = false
    private var saveWorkItem: DispatchWorkItem?
    private weak var pdfView: PDFView?
    private var pdfViewNotificationObservers = [NSObjectProtocol]()
    private var isVisibleCanvasFocusScheduled = false

    init(
        storage: PDFMarkupStorage,
        markupToolPicker: MarkupToolPickerController,
        onError: @escaping (String) -> Void
    ) {
        self.storage = storage
        self.markupToolPicker = markupToolPicker
        self.onError = onError
        super.init()
    }

    func reset(storage: PDFMarkupStorage) {
        saveWorkItem?.cancel()
        isVisibleCanvasFocusScheduled = false
        overlaysByPage.values.forEach { markupToolPicker.unregister($0.canvas) }
        overlaysByPage.removeAll()
        drawingsByPage.removeAll()
        hasLoadedMarkups = false
        self.storage = storage
    }

    func loadIfNeeded(for _: PDFDocument?) throws {
        guard !hasLoadedMarkups else { return }

        drawingsByPage = try storage.load()
        hasLoadedMarkups = true
    }

    func setMarkupActive(_ active: Bool) {
        isMarkupActive = active
        markupToolPicker.setMarkupActive(active)

        if active {
            scheduleVisibleCanvasFocus()
        } else {
            saveIfNeeded()
        }
    }

    func attach(to pdfView: PDFView) {
        guard self.pdfView !== pdfView else { return }

        detachFromPDFView()
        self.pdfView = pdfView

        let notificationCenter = NotificationCenter.default
        pdfViewNotificationObservers = [
            notificationCenter.addObserver(
                forName: .PDFViewScaleChanged,
                object: pdfView,
                queue: .main
            ) { [weak self] _ in
                self?.scheduleVisibleCanvasFocus()
            },
            notificationCenter.addObserver(
                forName: .PDFViewVisiblePagesChanged,
                object: pdfView,
                queue: .main
            ) { [weak self] _ in
                self?.scheduleVisibleCanvasFocus()
            }
        ]
    }

    func detachFromPDFView() {
        let notificationCenter = NotificationCenter.default
        pdfViewNotificationObservers.forEach(notificationCenter.removeObserver)
        pdfViewNotificationObservers.removeAll()
        pdfView = nil
        isVisibleCanvasFocusScheduled = false
    }

    func pdfView(_ pdfView: PDFView, overlayViewFor page: PDFPage) -> UIView? {
        guard let pageIndex = pdfView.document?.index(for: page) else { return nil }
        if let existingOverlay = overlaysByPage[pageIndex] {
            return existingOverlay
        }

        let overlay = PDFMarkupPageOverlay(
            pageIndex: pageIndex,
            pageBounds: page.bounds(for: .cropBox),
            drawing: drawingsByPage[pageIndex] ?? PKDrawing()
        )
        overlay.canvas.delegate = self
        overlay.canvas.isUserInteractionEnabled = isMarkupActive
        overlaysByPage[pageIndex] = overlay
        return overlay
    }

    func pdfView(_ pdfView: PDFView, willDisplayOverlayView overlayView: UIView, for page: PDFPage) {
        guard let overlay = overlayView as? PDFMarkupPageOverlay else { return }
        markupToolPicker.register(overlay.canvas, requestsFocus: false)
        updateMarkupAccessibilityValue(for: overlay)
        scheduleVisibleCanvasFocus()
    }

    func pdfView(_ pdfView: PDFView, willEndDisplayingOverlayView overlayView: UIView, for page: PDFPage) {
        guard let overlay = overlayView as? PDFMarkupPageOverlay else { return }
        drawingsByPage[overlay.pageIndex] = overlay.canvas.drawing
        markupToolPicker.unregister(overlay.canvas)
        scheduleSave()
        scheduleVisibleCanvasFocus()
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard let overlay = overlaysByPage.values.first(where: { $0.canvas === canvasView }) else { return }
        drawingsByPage[overlay.pageIndex] = canvasView.drawing
        updateMarkupAccessibilityValue(for: overlay)
        scheduleSave()
    }

    func saveIfNeeded() {
        saveWorkItem?.cancel()
        guard hasLoadedMarkups else { return }
        do {
            try persist()
        } catch {
            onError("The PDF markup could not be saved.")
        }
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.saveIfNeeded()
        }
        saveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: workItem)
    }

    private func updateMarkupAccessibilityValue(for overlay: PDFMarkupPageOverlay) {
        guard CommandLine.arguments.contains("-uiTesting") else { return }
        (pdfView as? PDFMarkupPDFView)?.updateMarkupTestingStatus(
            pageIndex: overlay.pageIndex,
            strokeCount: overlay.canvas.drawing.strokes.count
        )
    }

    private func scheduleVisibleCanvasFocus() {
        guard isMarkupActive, !isVisibleCanvasFocusScheduled else { return }
        isVisibleCanvasFocusScheduled = true

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isVisibleCanvasFocusScheduled = false
            self.focusVisibleCanvas()
        }
    }

    private func focusVisibleCanvas() {
        guard isMarkupActive,
              let pdfView,
              let document = pdfView.document else {
            return
        }

        let visiblePageIndexes = pdfView.visiblePages.compactMap { page -> Int? in
            let pageIndex = document.index(for: page)
            return pageIndex >= 0 ? pageIndex : nil
        }

        let visibleCanvases = visiblePageIndexes
            .compactMap { overlaysByPage[$0]?.canvas }
            .filter { $0.window != nil }

        guard let canvas = visibleCanvases.first(where: \.isFirstResponder)
            ?? markupToolPicker.preferredCanvas(in: visibleCanvases)
            ?? visibleCanvases.first else {
            return
        }

        guard !canvas.isFirstResponder else { return }
        markupToolPicker.register(canvas, requestsFocus: false)
        markupToolPicker.focus(canvas)
    }

    private func persist() throws {
        for overlay in overlaysByPage.values {
            drawingsByPage[overlay.pageIndex] = overlay.canvas.drawing
        }
        try storage.save(drawingsByPage)
    }

}

private final class PDFMarkupPageOverlay: UIView {
    let pageIndex: Int
    let canvas: LoopLineMarkupCanvas
    private let pageAspectRatio: CGFloat
    private let canvasWidth: CGFloat = 1000

    init(pageIndex: Int, pageBounds: CGRect, drawing: PKDrawing) {
        self.pageIndex = pageIndex
        self.canvas = LoopLineMarkupCanvas()
        self.pageAspectRatio = max(pageBounds.height / max(pageBounds.width, 1), 0.01)
        super.init(frame: .zero)

        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = true

        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.drawingPolicy = .anyInput
        canvas.tool = PKInkingTool(.marker, color: UIColor.systemYellow.withAlphaComponent(0.38), width: 14)
        canvas.drawing = drawing
        addSubview(canvas)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }

        canvas.transform = .identity
        let canvasHeight = canvasWidth * pageAspectRatio
        canvas.bounds = CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)
        canvas.center = CGPoint(x: bounds.midX, y: bounds.midY)
        canvas.transform = CGAffineTransform(
            scaleX: bounds.width / canvasWidth,
            y: bounds.height / canvasHeight
        )
    }
}

#Preview("PDF Missing") {
    NavigationStack {
        PDFReadingView(project: Project(
            name: "PDF Pattern",
            sourceType: .pdf,
            sourceFilePath: "/missing/pattern.pdf"
        ), usesCompactLayout: false)
    }
}
