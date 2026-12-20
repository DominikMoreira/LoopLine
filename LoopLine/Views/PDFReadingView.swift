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
        let projectFile = project.orderedSourceFiles.first

        Group {
            if let pdfURL = viewModel.pdfURL(for: project) {
                VStack(spacing: 0) {
                    PDFKitView(
                        url: pdfURL,
                        projectFile: projectFile,
                        drawingRevision: projectFile?.drawingRevision ?? [:],
                        isMarkupActive: viewModel.isMarkupActive,
                        readingPosition: viewModel.restoreReadingPosition(for: project),
                        markupError: $viewModel.markupError,
                        isMarkupEditingDisabled: $viewModel.isMarkupEditingDisabled,
                        onReadingPositionChanged: { position, previous in
                            guard viewModel.restoreReadingPosition(for: project) == previous else { return }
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
                        description: project.isWaitingForSourceFiles
                            ? Text("Waiting for project files from iCloud.")
                            : Text("The imported PDF could not be found.")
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

    var onLocalReadingNavigation: (() -> Void)?
    private weak var observedScrollView: UIScrollView?
    private var scrollObservation: NSKeyValueObservation?
    private var isLayingOutDocument = false

    private var originalMinimumTouchesByPan = [ObjectIdentifier: Int]()
    private let markupTestingStatus = UILabel()

    override var canBecomeFirstResponder: Bool {
        true
    }

    override func layoutSubviews() {
        isLayingOutDocument = true
        defer { isLayingOutDocument = false }
        super.layoutSubviews()
        configurePDFNavigationForMarkup()
    }

    func configurePDFNavigationForMarkup() {
        configurePDFNavigationForMarkup(in: self)
        observeReadingScrollView()
    }

    private func observeReadingScrollView() {
        let scrollView = subviews.lazy.compactMap { self.readingScrollView(in: $0) }.first
        guard observedScrollView !== scrollView else { return }
        observedScrollView = scrollView
        scrollObservation = scrollView?.observe(\.contentOffset, options: [.old, .new]) { [weak self] _, change in
            guard let self, !self.isLayingOutDocument,
                  change.oldValue != change.newValue else { return }
            self.onLocalReadingNavigation?()
        }
    }

    private func readingScrollView(in view: UIView) -> UIScrollView? {
        if view is PKCanvasView { return nil }
        if let scrollView = view as? UIScrollView { return scrollView }
        return view.subviews.lazy.compactMap { self.readingScrollView(in: $0) }.first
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
    let projectFile: ProjectFile?
    let drawingRevision: [UUID: Date]
    let isMarkupActive: Bool
    let readingPosition: PDFReadingPosition
    @Binding var markupError: MarkupError?
    @Binding var isMarkupEditingDisabled: Bool
    let onReadingPositionChanged: (PDFReadingPosition, PDFReadingPosition) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            url: url,
            projectFile: projectFile,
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
            context.coordinator.reset(for: url, projectFile: projectFile)
            (pdfView as? PDFMarkupPDFView)?.onLocalReadingNavigation = nil
            pdfView.document = PDFDocument(url: url)
            pdfView.pageOverlayViewProvider = context.coordinator.overlayProvider
        }

        context.coordinator.configure(
            pdfView: pdfView,
            isMarkupActive: isMarkupActive,
            readingPosition: readingPosition,
            onReadingPositionChanged: onReadingPositionChanged
        )
        context.coordinator.overlayProvider.refreshDrawings(revision: drawingRevision)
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
        private var positionSession: ReadingPositionSession<PDFReadingPosition>
        private var onReadingPositionChanged: (PDFReadingPosition, PDFReadingPosition) -> Void
        private var hasRestoredReadingPosition = false
        private var isRestoringReadingPosition = false
        private let markupToolPicker = MarkupToolPickerController()
        let overlayProvider: PDFMarkupOverlayProvider
        private weak var pdfView: PDFView?

        init(
            url: URL,
            projectFile: ProjectFile?,
            markupError: Binding<MarkupError?>,
            isMarkupEditingDisabled: Binding<Bool>,
            readingPosition: PDFReadingPosition,
            onReadingPositionChanged: @escaping (PDFReadingPosition, PDFReadingPosition) -> Void
        ) {
            self.url = url
            self.markupError = markupError
            self.isMarkupEditingDisabled = isMarkupEditingDisabled
            self.positionSession = ReadingPositionSession(position: readingPosition)
            self.onReadingPositionChanged = onReadingPositionChanged
            self.overlayProvider = PDFMarkupOverlayProvider(
                storage: PDFMarkupStorage(pdfURL: url, projectFile: projectFile),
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
            (pdfView as? PDFMarkupPDFView)?.onLocalReadingNavigation = nil
            (pdfView as? PDFMarkupPDFView)?.isMarkupModeActive = false
            pdfView?.isInMarkupMode = false
        }

        @objc private func saveBeforeAppResignsActive() {
            saveCurrentReadingPosition()
            overlayProvider.saveIfNeeded()
        }

        func reset(for url: URL, projectFile: ProjectFile?) {
            saveCurrentReadingPosition()
            overlayProvider.saveIfNeeded()
            overlayProvider.setMarkupActive(false)
            overlayProvider.detachFromPDFView()
            self.url = url
            overlayProvider.reset(storage: PDFMarkupStorage(pdfURL: url, projectFile: projectFile))
            hasRestoredReadingPosition = false
            isMarkupEditingDisabled.wrappedValue = false
        }

        private func restoreReadingPositionIfNeeded(in pdfView: PDFView) {
            guard !hasRestoredReadingPosition, let document = pdfView.document else { return }

            DispatchQueue.main.async { [weak self, weak pdfView, weak document] in
                guard let self,
                      !self.hasRestoredReadingPosition,
                      let pdfView,
                      let currentPDFView = self.pdfView,
                      currentPDFView === pdfView,
                      let document,
                      pdfView.document === document,
                      document.pageCount > 0 else {
                    return
                }

                let position = self.positionSession.storedPosition
                let pageIndex = min(position.pageIndex, document.pageCount - 1)
                guard let page = document.page(at: pageIndex) else { return }
                let bounds = page.bounds(for: .cropBox)
                let destination = PDFDestination(
                    page: page,
                    at: CGPoint(
                        x: bounds.midX,
                        y: bounds.minY + (bounds.height * position.verticalPosition)
                    )
                )
                self.isRestoringReadingPosition = true
                defer { self.isRestoringReadingPosition = false }
                pdfView.go(to: destination)
                self.hasRestoredReadingPosition = true
            }
        }

        private func saveCurrentReadingPosition() {
            guard let change = positionSession.takeLocalChange(at: currentReadingPosition()) else { return }
            onReadingPositionChanged(change.position, change.previous)
        }

        private func currentReadingPosition() -> PDFReadingPosition? {
            guard let pdfView,
                  let document = pdfView.document else {
                return nil
            }

            let midpoint = CGPoint(x: pdfView.bounds.midX, y: pdfView.bounds.midY)
            guard let page = pdfView.page(for: midpoint, nearest: true) else {
                return nil
            }

            let pageIndex = document.index(for: page)
            let bounds = page.bounds(for: .cropBox)
            guard pageIndex >= 0, bounds.height > 0 else { return nil }

            let pagePoint = pdfView.convert(midpoint, to: page)
            let verticalPosition = min(max((pagePoint.y - bounds.minY) / bounds.height, 0), 1)
            return PDFReadingPosition(pageIndex: pageIndex, verticalPosition: verticalPosition)
        }

        func configure(
            pdfView: PDFView,
            isMarkupActive: Bool,
            readingPosition: PDFReadingPosition,
            onReadingPositionChanged: @escaping (PDFReadingPosition, PDFReadingPosition) -> Void
        ) {
            self.pdfView = pdfView
            if positionSession.receive(readingPosition) {
                hasRestoredReadingPosition = false
            }
            self.onReadingPositionChanged = onReadingPositionChanged
            (pdfView as? PDFMarkupPDFView)?.onLocalReadingNavigation = { [weak self] in
                guard let self, self.hasRestoredReadingPosition, !self.isRestoringReadingPosition else { return }
                self.positionSession.recordLocalNavigation()
            }
            restoreReadingPositionIfNeeded(in: pdfView)
            pdfView.pageOverlayViewProvider = overlayProvider
            overlayProvider.attach(to: pdfView)

            do {
                try overlayProvider.loadIfNeeded(for: pdfView.document)
            } catch {
                isMarkupEditingDisabled.wrappedValue = true
                markupError.wrappedValue = MarkupError(message: String(localized: "The PDF markup could not be loaded."))
            }

            guard !isMarkupEditingDisabled.wrappedValue else {
                overlayProvider.setMarkupActive(false)
                pdfView.isInMarkupMode = false
                (pdfView as? PDFMarkupPDFView)?.isMarkupModeActive = false
                return
            }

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
    private var changedPages: Set<Int> = []
    private var drawingRevision: [UUID: Date] = [:]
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
        changedPages.removeAll()
        drawingRevision = [:]
        hasLoadedMarkups = false
        self.storage = storage
    }

    func loadIfNeeded(for _: PDFDocument?) throws {
        guard !hasLoadedMarkups else { return }

        drawingsByPage = try storage.load()
        drawingRevision = storage.projectFile?.drawingRevision ?? [:]
        hasLoadedMarkups = true
    }

    func refreshDrawings(revision: [UUID: Date]) {
        guard hasLoadedMarkups, revision != drawingRevision else { return }
        do {
            let incoming = try storage.load()
            for page in Set(drawingsByPage.keys).union(incoming.keys) where !changedPages.contains(page) {
                let drawing = incoming[page] ?? PKDrawing()
                drawingsByPage[page] = incoming[page]
                if let overlay = overlaysByPage[page],
                   overlay.canvas.drawing.dataRepresentation() != drawing.dataRepresentation() {
                    overlay.canvas.delegate = nil
                    overlay.canvas.drawing = drawing
                    overlay.canvas.delegate = self
                    updateMarkupAccessibilityValue(for: overlay)
                }
            }
            drawingRevision = revision
        } catch {
            onError(String(localized: "The PDF markup could not be loaded."))
        }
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
        changedPages.insert(overlay.pageIndex)
        updateMarkupAccessibilityValue(for: overlay)
        scheduleSave()
    }

    func saveIfNeeded() {
        saveWorkItem?.cancel()
        guard hasLoadedMarkups else { return }
        do {
            try persist()
        } catch {
            onError(String(localized: "The PDF markup could not be saved."))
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
        if let file = storage.projectFile {
            guard !changedPages.isEmpty else { return }
            try file.updateDrawings(drawingsByPage.filter { changedPages.contains($0.key) })
            try file.modelContext?.save()
            changedPages.removeAll()
        } else {
            try storage.save(drawingsByPage)
        }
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
