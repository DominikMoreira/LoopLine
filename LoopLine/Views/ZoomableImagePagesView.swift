import PencilKit
import SwiftUI
import UIKit

struct ZoomableImagePagesView: UIViewRepresentable {
    let imageReferences: [String]
    let isMarkupActive: Bool
    let onMarkupError: (String) -> Void
    let readingPosition: ImageReadingPosition
    let onReadingPositionChanged: (ImageReadingPosition) -> Void

    func makeUIView(context: Context) -> ImagePagesScrollView {
        ImagePagesScrollView(
            imageReferences: imageReferences,
            isMarkupActive: isMarkupActive,
            onMarkupError: onMarkupError,
            readingPosition: readingPosition,
            onReadingPositionChanged: onReadingPositionChanged
        )
    }

    func updateUIView(_ scrollView: ImagePagesScrollView, context: Context) {
        scrollView.update(
            imageReferences: imageReferences,
            isMarkupActive: isMarkupActive,
            onMarkupError: onMarkupError,
            readingPosition: readingPosition,
            onReadingPositionChanged: onReadingPositionChanged
        )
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
    private let toolPicker = PKToolPicker()
    private var isMarkupActive = false
    private var onMarkupError: (String) -> Void
    private var readingPosition = ImageReadingPosition(pageIndex: 0, verticalPosition: 0)
    private var onReadingPositionChanged: (ImageReadingPosition) -> Void
    private var hasRestoredReadingPosition = false

    init(
        imageReferences: [String],
        isMarkupActive: Bool,
        onMarkupError: @escaping (String) -> Void,
        readingPosition: ImageReadingPosition,
        onReadingPositionChanged: @escaping (ImageReadingPosition) -> Void
    ) {
        self.onReadingPositionChanged = onReadingPositionChanged
        self.onMarkupError = onMarkupError
        self.readingPosition = readingPosition
        super.init(frame: .zero)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 4
        bouncesZoom = true
        showsVerticalScrollIndicator = true
        showsHorizontalScrollIndicator = true
        backgroundColor = .clear
        NotificationCenter.default.addObserver(self, selector: #selector(saveMarkups), name: UIApplication.willResignActiveNotification, object: nil)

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
        super.layoutSubviews()
        restoreReadingPositionIfNeeded()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        contentView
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
        isMarkupActive: Bool,
        onMarkupError: @escaping (String) -> Void,
        readingPosition: ImageReadingPosition,
        onReadingPositionChanged: @escaping (ImageReadingPosition) -> Void
    ) {
        self.onReadingPositionChanged = onReadingPositionChanged
        self.onMarkupError = onMarkupError
        setMarkupActive(isMarkupActive)

        guard self.imageReferences != imageReferences else { return }

        saveMarkups()
        markupPages.forEach { toolPicker.removeObserver($0.canvas) }
        markupPages.removeAll()
        self.imageReferences = imageReferences
        self.readingPosition = readingPosition
        hasRestoredReadingPosition = false
        pagesStack.arrangedSubviews.forEach {
            pagesStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        for reference in imageReferences {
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
            let page = ImageMarkupPage(imageView: imageView, imageURL: fileURL) { [weak self] message in
                self?.reportMarkupError(message)
            }
            page.translatesAutoresizingMaskIntoConstraints = false
            pagesStack.addArrangedSubview(page)
            markupPages.append(page)
            toolPicker.addObserver(page.canvas)
            toolPicker.setVisible(isMarkupActive, forFirstResponder: page.canvas)
            page.canvas.isUserInteractionEnabled = isMarkupActive && page.canSave
            page.heightAnchor.constraint(
                equalTo: page.widthAnchor,
                multiplier: image.size.height / image.size.width
            ).isActive = true
        }

        if isMarkupActive, let canvas = markupPages.first?.canvas {
            toolPicker.setVisible(true, forFirstResponder: canvas)
            canvas.becomeFirstResponder()
        }
        setZoomScale(minimumZoomScale, animated: false)
        setContentOffset(.zero, animated: false)
        setNeedsLayout()
    }

    func saveCurrentReadingPosition() {
        guard let position = currentReadingPosition() else { return }
        onReadingPositionChanged(position)
    }

    private func restoreReadingPositionIfNeeded() {
        guard !hasRestoredReadingPosition,
              !markupPages.isEmpty,
              bounds.height > 0 else {
            return
        }

        hasRestoredReadingPosition = true
        let pageIndex = min(max(readingPosition.pageIndex, 0), markupPages.count - 1)
        let page = markupPages[pageIndex]
        let targetY = page.frame.minY + (page.bounds.height * readingPosition.verticalPosition)
        let maximumOffsetY = max(contentSize.height - bounds.height, 0)
        let offsetY = min(max(targetY - (bounds.height / 2), 0), maximumOffsetY)
        setContentOffset(CGPoint(x: 0, y: offsetY), animated: false)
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
        guard isMarkupActive != active else { return }
        isMarkupActive = active
        panGestureRecognizer.minimumNumberOfTouches = active ? 2 : 1
        for page in markupPages {
            page.canvas.isUserInteractionEnabled = active && page.canSave
            toolPicker.setVisible(active, forFirstResponder: page.canvas)
            if !active {
                page.canvas.resignFirstResponder()
            }
        }
        if active, let canvas = markupPages.first?.canvas {
            toolPicker.setVisible(true, forFirstResponder: canvas)
            canvas.becomeFirstResponder()
        } else if !active {
            saveMarkups()
        }
    }

    @objc private func saveMarkups() {
        markupPages.forEach { $0.saveIfNeeded() }
    }

    func teardown() {
        saveCurrentReadingPosition()
        saveMarkups()
        for page in markupPages {
            toolPicker.setVisible(false, forFirstResponder: page.canvas)
            toolPicker.removeObserver(page.canvas)
        }
        NotificationCenter.default.removeObserver(self)
    }

    private func reportMarkupError(_ message: String) {
        DispatchQueue.main.async { [weak self] in self?.onMarkupError(message) }
    }
}

private final class MarkupCanvas: PKCanvasView {
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        becomeFirstResponder()
        super.touchesBegan(touches, with: event)
    }
}

private final class ImageMarkupPage: UIView, PKCanvasViewDelegate {
    let canvas = MarkupCanvas()
    private let storage: ImageMarkupStorage
    private let onError: (String) -> Void
    private(set) var canSave = true
    private var isDirty = false
    private var saveWorkItem: DispatchWorkItem?
    private let canvasWidth: CGFloat = 1000
    private let aspectRatio: CGFloat

    init(imageView: UIImageView, imageURL: URL, onError: @escaping (String) -> Void) {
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
            canvas.drawing = try storage.load()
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

    func saveIfNeeded() {
        saveWorkItem?.cancel()
        guard canSave, isDirty else { return }
        do {
            try storage.save(canvas.drawing)
            isDirty = false
        } catch {
            onError(String(localized: "The image markup could not be saved."))
        }
    }
}
