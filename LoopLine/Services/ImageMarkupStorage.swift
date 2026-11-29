import Foundation
import PencilKit

struct ImageMarkupStorage {
    let imageURL: URL

    private var fileURL: URL {
        imageURL.appendingPathExtension("loopline-drawing")
    }

    func load() throws -> PKDrawing {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return PKDrawing()
        }
        return try PKDrawing(data: Data(contentsOf: fileURL))
    }

    func save(_ drawing: PKDrawing) throws {
        try drawing.dataRepresentation().write(to: fileURL, options: .atomic)
    }

    func delete() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }
}
