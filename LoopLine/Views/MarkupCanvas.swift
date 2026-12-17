import PencilKit
import UIKit

final class LoopLineMarkupCanvas: PKCanvasView {
    var onFocusRequested: (() -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()

        if window != nil {
            onFocusRequested?()
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        onFocusRequested?()
        super.touchesBegan(touches, with: event)
    }
}

final class MarkupToolPickerController {
    private let toolPicker: PKToolPicker
    private let defaultTool = PKInkingTool(
        .marker,
        color: UIColor.systemYellow.withAlphaComponent(0.38),
        width: 14
    )
    private var canvases = NSHashTable<LoopLineMarkupCanvas>.weakObjects()
    private var canEditByCanvas = [ObjectIdentifier: Bool]()
    private var registeredCanvasIdentifiers = Set<ObjectIdentifier>()
    private weak var preferredCanvas: LoopLineMarkupCanvas?
    private var isMarkupActive = false

    init() {
        if #available(iOS 18.0, *) {
            toolPicker = PKToolPicker(toolItems: [
                PKToolPickerInkingItem(type: .pen),
                PKToolPickerInkingItem(type: .marker),
                PKToolPickerInkingItem(type: .pencil),
                PKToolPickerEraserItem(type: .fixedWidthBitmap, width: 18)
            ])
        } else {
            toolPicker = PKToolPicker()
        }
        toolPicker.selectedTool = defaultTool
    }

    func register(
        _ canvas: LoopLineMarkupCanvas,
        canEdit: Bool = true,
        requestsFocus: Bool = true
    ) {
        let canvasIdentifier = ObjectIdentifier(canvas)
        canvases.add(canvas)
        canEditByCanvas[canvasIdentifier] = canEdit
        canvas.onFocusRequested = { [weak self, weak canvas] in
            guard let canvas else { return }
            self?.focus(canvas)
        }
        canvas.isUserInteractionEnabled = isMarkupActive && canEdit
        if registeredCanvasIdentifiers.insert(canvasIdentifier).inserted {
            toolPicker.addObserver(canvas)
        }
        toolPicker.setVisible(isMarkupActive, forFirstResponder: canvas)

        if requestsFocus {
            focus(canvas)
        }
    }

    func unregister(_ canvas: LoopLineMarkupCanvas) {
        toolPicker.setVisible(false, forFirstResponder: canvas)
        toolPicker.removeObserver(canvas)
        canvas.onFocusRequested = nil
        canvas.resignFirstResponder()
        canvases.remove(canvas)
        let canvasIdentifier = ObjectIdentifier(canvas)
        canEditByCanvas[canvasIdentifier] = nil
        registeredCanvasIdentifiers.remove(canvasIdentifier)

        if preferredCanvas === canvas {
            preferredCanvas = nil
        }
    }

    func setMarkupActive(_ active: Bool) {
        isMarkupActive = active

        for canvas in canvases.allObjects {
            canvas.isUserInteractionEnabled = active && canEditByCanvas[ObjectIdentifier(canvas), default: true]
            toolPicker.setVisible(active, forFirstResponder: canvas)

            if !active {
                canvas.resignFirstResponder()
            }
        }

        if active, let canvas = preferredCanvas ?? canvases.allObjects.first(where: { $0.window != nil }) {
            focus(canvas)
        }
    }

    func preferredCanvas(in canvases: [LoopLineMarkupCanvas]) -> LoopLineMarkupCanvas? {
        guard let preferredCanvas,
              canvases.contains(where: { $0 === preferredCanvas }) else {
            return nil
        }

        return preferredCanvas
    }

    func focus(_ canvas: LoopLineMarkupCanvas) {
        guard isMarkupActive, canvases.allObjects.contains(where: { $0 === canvas }) else {
            return
        }

        preferredCanvas = canvas
        canvas.isUserInteractionEnabled = canEditByCanvas[ObjectIdentifier(canvas), default: true]

        DispatchQueue.main.async { [weak self, weak canvas] in
            guard let self,
                  let canvas,
                  self.isMarkupActive,
                  canvas.window != nil,
                  self.canvases.allObjects.contains(where: { $0 === canvas }) else {
                return
            }

            self.toolPicker.setVisible(true, forFirstResponder: canvas)
            canvas.becomeFirstResponder()
        }
    }
}
