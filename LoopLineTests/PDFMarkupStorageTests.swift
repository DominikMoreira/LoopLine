import Foundation
import PencilKit
import UIKit
import XCTest

@testable import LoopLine

final class PDFMarkupStorageTests: XCTestCase {
    func testNonEmptyDrawingRoundTripsThroughNativeStorage() throws {
        let pdfURL = temporaryPDFURL()
        let storage = PDFMarkupStorage(pdfURL: pdfURL)
        let drawing = makeDrawing()
        defer {
            try? FileManager.default.removeItem(at: pdfURL)
            try? storage.delete()
        }

        try storage.save([2: drawing])
        let loadedDrawings = try storage.load()

        XCTAssertTrue(FileManager.default.fileExists(atPath: storage.nativeMarkupURL.path))
        XCTAssertEqual(loadedDrawings[2]?.strokes.count, 1)
    }

    func testLegacyMarkupCanStillBeLoadedForMigration() throws {
        let pdfURL = temporaryPDFURL()
        let storage = PDFMarkupStorage(pdfURL: pdfURL)
        let stroke = PDFMarkupStroke(
            pageIndex: 1,
            points: [
                PDFMarkupPoint(CGPoint(x: 10, y: 10)),
                PDFMarkupPoint(CGPoint(x: 20, y: 25))
            ],
            color: PDFMarkupColor(UIColor.systemBlue),
            width: 6,
            isMarker: true
        )
        defer {
            try? FileManager.default.removeItem(at: pdfURL)
            try? storage.delete()
        }

        let legacyData = try JSONEncoder().encode([stroke])
        try legacyData.write(to: storage.legacyMarkupURL)

        let loadedStrokes = try storage.loadLegacyStrokes()

        XCTAssertEqual(loadedStrokes.count, 1)
        XCTAssertEqual(loadedStrokes[0].pageIndex, stroke.pageIndex)
        XCTAssertEqual(loadedStrokes[0].points.count, stroke.points.count)
        XCTAssertEqual(loadedStrokes[0].width, stroke.width)
        XCTAssertEqual(loadedStrokes[0].isMarker, stroke.isMarker)
    }

    func testLoadFailureLeavesExistingNativeMarkupUntouched() throws {
        let pdfURL = temporaryPDFURL()
        let storage = PDFMarkupStorage(pdfURL: pdfURL)
        let invalidData = Data("invalid".utf8)
        try invalidData.write(to: storage.nativeMarkupURL)
        defer {
            try? FileManager.default.removeItem(at: pdfURL)
            try? storage.delete()
        }

        XCTAssertThrowsError(try storage.load())
        XCTAssertEqual(try Data(contentsOf: storage.nativeMarkupURL), invalidData)
    }

    func testDeletingImportedPDFDeletesNativeAndLegacyMarkupFiles() throws {
        let pdfURL = temporaryPDFURL()
        try Data("pdf".utf8).write(to: pdfURL)
        let storage = PDFMarkupStorage(pdfURL: pdfURL)
        try storage.save([0: makeDrawing()])
        try Data("legacy".utf8).write(to: storage.legacyMarkupURL)
        defer {
            try? FileManager.default.removeItem(at: pdfURL)
            try? storage.delete()
        }

        ImportedPDFStorage.delete(storedReference: pdfURL.path)

        XCTAssertFalse(FileManager.default.fileExists(atPath: pdfURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: storage.nativeMarkupURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: storage.legacyMarkupURL.path))
    }

    private func temporaryPDFURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("pdf")
    }

    private func makeDrawing() -> PKDrawing {
        let point = PKStrokePoint(
            location: CGPoint(x: 20, y: 20),
            timeOffset: 0,
            size: CGSize(width: 4, height: 4),
            opacity: 1,
            force: 1,
            azimuth: 0,
            altitude: .pi / 2
        )
        let path = PKStrokePath(controlPoints: [point], creationDate: .now)
        let stroke = PKStroke(
            ink: PKInk(.pen, color: .black),
            path: path,
            transform: .identity,
            mask: nil
        )
        return PKDrawing(strokes: [stroke])
    }
}
