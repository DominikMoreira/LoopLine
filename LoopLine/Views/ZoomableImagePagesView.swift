import PencilKit
import SwiftData
import SwiftUI
import UIKit

struct ZoomableImagePagesView: UIViewRepresentable {
    let imageReferences: [String]
    let projectFiles: [ProjectFile]
    let drawingRevisions: [UUID: [UUID: Date]]
    let isMarkupActive: Bool
    let onMarkupError: (String) -> Void
    let readingPosition: ImageReadingPosition
    let onReadingPositionChanged: (ImageReadingPosition, ImageReadingPosition) -> Void

    func makeUIView(context: Context) -> ImagePagesScrollView {
        ImagePagesScrollView(
            imageReferences: imageReferences,
            projectFiles: projectFiles,
            isMarkupActive: isMarkupActive,
            onMarkupError: onMarkupError,
            readingPosition: readingPosition,
            onReadingPositionChanged: onReadingPositionChanged
        )
    }

    func updateUIView(_ scrollView: ImagePagesScrollView, context: Context) {
        scrollView.update(
            imageReferences: imageReferences,
            projectFiles: projectFiles,
            isMarkupActive: isMarkupActive,
            onMarkupError: onMarkupError,
            readingPosition: readingPosition,
            onReadingPositionChanged: onReadingPositionChanged
        )
        scrollView.refreshDrawings(revisions: drawingRevisions)
    }

    static func dismantleUIView(_ scrollView: ImagePagesScrollView, coordinator: ()) {
        scrollView.teardown()
    }
}

final class ImagePagesScrollView: UIScrollView, UIScrollViewDelegate {
    private let contentView = UIView()
    private let pagesStack = UIStackView()
    private var imageReferences: [String] = []
    private var markupPages: [ImageMarkupPage] = []
    private let markupToolPicker = MarkupToolPickerController()
    private var onMarkupError: (String) -> Void
    private var positionSession: ReadingPositionSession<ImageReadingPosition>
    private var onReadingPositionChanged: (ImageReadingPosition, ImageReadingPosition) -> Void
    private var hasRestoredReadingPosition = false
    private var isRestoringReadingPosition = false
    private var isLayingOutPages = false

    init(
        imageReferences: [String],
        projectFiles: [ProjectFile],
        isMarkupActive: Bool,
        onMarkupError: @escaping (String) -> Void,
        readingPosition: ImageReadingPosition,
        onReadingPositionChanged: @escaping (ImageReadingPosition, ImageReadingPosition) -> Void
    ) {
        self.onReadingPositionChanged = onReadingPositionChanged
        self.onMarkupError = onMarkupError
        self.positionSession = ReadingPositionSession(position: readingPosition)
        super.init(frame: .zero)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 4
        bouncesZoom = true
        showsVerticalScrollIndicator = true
        showsHorizontalScrollIndicator = true
        backgroundColor = .clear
        NotificationCenter.default.addObserver(self, selector: #selector(saveBeforeAppResignsActive), name: UIApplication.willResignActiveNotification, object: nil)

        pagesStack.axis = .vertical
        pagesStack.spacing = 18
        pagesStack.alignment = .fill
        pagesStack.distribution = .fill

        contentView.translatesAutoresizingMaskIntoConstraints = false
        pagesStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(contentView)
        contentView.addSubview(pagesStack)

        NSLayoutConstraint.activate([
            contentView.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor),
            contentView.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            contentView.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: frameLayoutGuide.widthAnchor),
            pagesStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 18),
            pagesStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -18),
            pagesStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 18),
            pagesStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -18)
        ])

        update(
            imageReferences: imageReferences,
            projectFiles: projectFiles,
            isMarkupActive: isMarkupActive,
            onMarkupError: onMarkupError,
            readingPosition: readingPosition,
            onReadingPositionChanged: onReadingPositionChanged
        )
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        isLayingOutPages = true
        defer { isLayingOutPages = false }
        super.layoutSubviews()
        restoreReadingPositionIfNeeded()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        contentView
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard hasRestoredReadingPosition, !isRestoringReadingPosition, !isLayingOutPages else { return }
        positionSession.recordLocalNavigation()
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        scrollViewDidScroll(scrollView)
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        saveCurrentReadingPosition()
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        saveCurrentReadingPosition()
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            saveCurrentReadingPosition()
        }
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        saveCurrentReadingPosition()
    }

    func update(
        imageReferences: [String],
        projectFiles: [ProjectFile],
        isMarkupActive: Bool,
        onMarkupError: @escaping (String) -> Void,
        readingPosition: ImageReadingPosition,
        onReadingPositionChanged: @escaping (ImageReadingPosition, ImageReadingPosition) -> Void
    ) {
        self.onReadingPositionChanged = onReadingPositionChanged
        self.onMarkupError = onMarkupError
        setMarkupActive(isMarkupActive)

        guard self.imageReferences != imageReferences else {
            if positionSession.receive(readingPosition) {
                hasRestoredReadingPosition = false
                setNeedsLayout()
            }
            return
        }

        if !positionSession.receive(readingPosition) {
            saveCurrentReadingPosition()
        }
        saveMarkups()
        markupPages.forEach { markupToolPicker.unregister($0.canvas) }
        markupPages.removeAll()
        self.imageReferences = imageReferences
        hasRestoredReadingPosition = false
        pagesStack.arrangedSubviews.forEach {
            pagesStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        for (index, reference) in imageReferences.enumerated() {
            guard let fileURL = ImportedImageStorage.fileURL(for: reference),
                  let image = UIImage(contentsOfFile: fileURL.path),
                  image.size.width > 0 else {
                continue
            }

            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFit
            imageView.backgroundColor = .secondarySystemBackground
            imageView.isAccessibilityElement = true
            imageView.accessibilityLabel = String(localized: "Pattern page")
            imageView.translatesAutoresizingMaskIntoConstraints = false
            let file = projectFiles.indices.contains(index) ? projectFiles[index] : nil
            let page = ImageMarkupPage(imageView: imageView, imageURL: fileURL, projectFile: file) { [weak self] message in
                self?.reportMarkupError(message)
            }
            page.translatesAutoresizingMaskIntoConstraints = false
            pagesStack.addArrangedSubview(page)
            markupPages.append(page)
            markupToolPicker.register(page.canvas, canEdit: page.canSave)
            page.heightAnchor.constraint(
                equalTo: page.widthAnchor,
                multiplier: image.size.height / image.size.width
            ).isActive = true
        }

        isRestoringReadingPosition = true
        setZoomScale(minimumZoomScale, animated: false)
        setContentOffset(.zero, animated: false)
        isRestoringReadingPosition = false
        setNeedsLayout()
    }

    func refreshDrawings(revisions: [UUID: [UUID: Date]]) {
        for page in markupPages {
            page.refreshDrawing(revisions: revisions)
        }
    }

    func saveCurrentReadingPosition() {
        guard let change = positionSession.takeLocalChange(at: currentReadingPosition()) else { return }
        onReadingPositionChanged(change.position, change.previous)
    }

    private func restoreReadingPositionIfNeeded() {
        guard !hasRestoredReadingPosition,
              !markupPages.isEmpty,
              bounds.height > 0 else {
            return
        }

        hasRestoredReadingPosition = true
        isRestoringReadingPosition = true
        defer { isRestoringReadingPosition = false }
        let readingPosition = positionSession.storedPosition
        let pageIndex = min(max(readingPosition.pageIndex, 0), markupPages.count - 1)
        let page = markupPages[pageIndex]
        let target = CGPoint(x: page.bounds.midX, y: page.bounds.height * readingPosition.verticalPosition)
        let targetY = page.convert(target, to: self).y
        let maximumOffsetY = max(contentSize.height - bounds.height, 0)
        let offsetY = min(max(targetY - (bounds.height / 2), 0), maximumOffsetY)
        setContentOffset(CGPoint(x: contentOffset.x, y: offsetY), animated: false)
    }

    private func currentReadingPosition() -> ImageReadingPosition? {
        guard !markupPages.isEmpty else { return nil }

        let midpoint = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: pagesStack)
        guard let pageIndex = markupPages.indices.min(by: {
            abs(markupPages[$0].frame.midY - midpoint.y) < abs(markupPages[$1].frame.midY - midpoint.y)
        }) else {
            return nil
        }

        let page = markupPages[pageIndex]
        guard page.bounds.height > 0 else { return nil }
        let verticalPosition = min(max((midpoint.y - page.frame.minY) / page.bounds.height, 0), 1)
        return ImageReadingPosition(pageIndex: pageIndex, verticalPosition: verticalPosition)
    }
}

extension ImagePagesScrollView {
    private func setMarkupActive(_ active: Bool) {
        panGestureRecognizer.minimumNumberOfTouches = active ? 2 : 1
        markupToolPicker.setMarkupActive(active)

        if !active {
            saveMarkups()
        }
    }

    @objc private func saveBeforeAppResignsActive() {
        saveCurrentReadingPosition()
        saveMarkups()
    }

    private func saveMarkups() {
        markupPages.forEach { $0.saveIfNeeded() }
    }

    func teardown() {
        saveCurrentReadingPosition()
        saveMarkups()
        for page in markupPages {
            markupToolPicker.unregister(page.canvas)
        }
        NotificationCenter.default.removeObserver(self)
    }

    private func reportMarkupError(_ message: String) {
        DispatchQueue.main.async { [weak self] in self?.onMarkupError(message) }
    }
}

private final class ImageMarkupPage: UIView, PKCanvasViewDelegate {
    let canvas = LoopLineMarkupCanvas()
    private let storage: ImageMarkupStorage
    private let projectFile: ProjectFile?
    private let onError: (String) -> Void
    private(set) var canSave = true
    private var isDirty = false
    private var drawingRevision: [UUID: Date] = [:]
    private var saveWorkItem: DispatchWorkItem?
    private let canvasWidth: CGFloat = 1000
    private let aspectRatio: CGFloat

    init(imageView: UIImageView, imageURL: URL, projectFile: ProjectFile?, onError: @escaping (String) -> Void) {
        self.projectFile = projectFile
        storage = ImageMarkupStorage(imageURL: imageURL)
        self.onError = onError
        aspectRatio = (imageView.image?.size.height ?? 1) / (imageView.image?.size.width ?? 1)
        super.init(frame: .zero)

        addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.drawingPolicy = .anyInput
        canvas.tool = PKInkingTool(.marker, color: UIColor.systemYellow.withAlphaComponent(0.38), width: 14)
        do {
            if let projectFile {
                canvas.drawing = try projectFile.loadDrawings()[0] ?? PKDrawing()
                drawingRevision = projectFile.drawingRevision
            } else {
                canvas.drawing = try storage.load()
            }
        } catch {
            canSave = false
            onError(String(localized: "The image markup could not be loaded."))
        }
        canvas.delegate = self
        addSubview(canvas)
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        canvas.transform = .identity
        canvas.bounds = CGRect(x: 0, y: 0, width: canvasWidth, height: canvasWidth * aspectRatio)
        canvas.center = CGPoint(x: bounds.midX, y: bounds.midY)
        let scale = bounds.width / canvasWidth
        canvas.transform = CGAffineTransform(scaleX: scale, y: scale)
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard canSave else { return }
        isDirty = true
        saveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveIfNeeded() }
        saveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    func refreshDrawing(revisions: [UUID: [UUID: Date]]) {
        guard let projectFile, canSave, !isDirty,
              let revision = revisions[projectFile.id], revision != drawingRevision
        else { return }
        do {
            canvas.delegate = nil
            defer { canvas.delegate = self }
            canvas.drawing = try projectFile.loadDrawings()[0] ?? PKDrawing()
            drawingRevision = revision
        } catch {
            onError(String(localized: "The image markup could not be loaded."))
        }
    }

    func saveIfNeeded() {
        saveWorkItem?.cancel()
        guard canSave, isDirty else { return }
        do {
            if let projectFile {
                try projectFile.updateDrawings([0: canvas.drawing])
                try projectFile.modelContext?.save()
                drawingRevision = projectFile.drawingRevision
            } else {
                try storage.save(canvas.drawing)
            }
            isDirty = false
        } catch {
            onError(String(localized: "The image markup could not be saved."))
        }
    }
}
