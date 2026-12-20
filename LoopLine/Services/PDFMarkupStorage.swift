import Foundation
import PencilKit

struct PDFMarkupStorage {
    let pdfURL: URL
    let projectFile: ProjectFile?

    init(pdfURL: URL, projectFile: ProjectFile? = nil) {
        self.pdfURL = pdfURL
        self.projectFile = projectFile
    }

    private var nativeFileURL: URL {
        pdfURL.appendingPathExtension("loopline-pdf-drawing")
    }

    private var legacyFileURL: URL {
        pdfURL
            .deletingPathExtension()
            .appendingPathExtension("loopline-markups.json")
    }

    func load() throws -> [Int: PKDrawing] {
        if let projectFile {
            return try projectFile.loadDrawings()
        }
        guard FileManager.default.fileExists(atPath: nativeFileURL.path) else {
            return [:]
        }

        let data = try Data(contentsOf: nativeFileURL)
        let archive = try JSONDecoder().decode(PDFMarkupDrawingArchive.self, from: data)
        guard archive.version == PDFMarkupDrawingArchive.currentVersion else {
            throw PDFMarkupStorageError.unsupportedVersion
        }

        var drawings = [Int: PKDrawing]()
        for page in archive.pages {
            drawings[page.pageIndex] = try PKDrawing(data: page.data)
        }
        return drawings
    }

    func save(_ drawings: [Int: PKDrawing]) throws {
        let archive = PDFMarkupDrawingArchive(
            version: PDFMarkupDrawingArchive.currentVersion,
            pages: drawings.keys.sorted().map { pageIndex in
                PDFMarkupDrawingPage(
                    pageIndex: pageIndex,
                    data: drawings[pageIndex, default: PKDrawing()].dataRepresentation()
                )
            }
        )
        let data = try JSONEncoder().encode(archive)
        try data.write(to: nativeFileURL, options: .atomic)
    }

    func delete() throws {
        let fileManager = FileManager.default
        for url in [nativeFileURL, legacyFileURL] {
            guard fileManager.fileExists(atPath: url.path) else { continue }
            try fileManager.removeItem(at: url)
        }
    }

    var nativeMarkupURL: URL {
        nativeFileURL
    }
}

enum PDFMarkupStorageError: Error {
    case unsupportedVersion
}

private struct PDFMarkupDrawingArchive: Codable {
    static let currentVersion = 1

    let version: Int
    let pages: [PDFMarkupDrawingPage]
}

private struct PDFMarkupDrawingPage: Codable {
    let pageIndex: Int
    let data: Data
}
