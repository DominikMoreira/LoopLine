import Foundation
import UIKit
import XCTest

@testable import LoopLine

final class PDFMarkupStorageTests: XCTestCase {
    func testLoadFailureLeavesExistingMarkupFileUntouched() throws {
        let pdfURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("pdf")
        let markupURL = pdfURL
            .deletingPathExtension()
            .appendingPathExtension("loopline-markups.json")
        let invalidData = Data("invalid".utf8)
        try invalidData.write(to: markupURL)
        defer {
            try? FileManager.default.removeItem(at: markupURL)
        }

        XCTAssertThrowsError(try PDFMarkupStorage(pdfURL: pdfURL).load())
        XCTAssertEqual(try Data(contentsOf: markupURL), invalidData)
    }

    func testDeletingImportedPDFAlsoDeletesItsMarkupFile() throws {
        let pdfURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("pdf")
        try Data("pdf".utf8).write(to: pdfURL)
        let storage = PDFMarkupStorage(pdfURL: pdfURL)
        try storage.save([
            PDFMarkupStroke(
                pageIndex: 0,
                points: [
                    PDFMarkupPoint(CGPoint(x: 10, y: 10)),
                    PDFMarkupPoint(CGPoint(x: 20, y: 20))
                ],
                color: PDFMarkupColor(UIColor.systemYellow),
                width: 4,
                isMarker: false
            )
        ])
        let markupURL = pdfURL
            .deletingPathExtension()
            .appendingPathExtension("loopline-markups.json")
        defer {
            try? FileManager.default.removeItem(at: pdfURL)
            try? FileManager.default.removeItem(at: markupURL)
        }

        ImportedPDFStorage.delete(storedReference: pdfURL.path)

        XCTAssertFalse(FileManager.default.fileExists(atPath: pdfURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: markupURL.path))
    }

    func testSupportedPDFMarkupStrokeFormatRoundTrips() throws {
        let pdfURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("pdf")
        let storage = PDFMarkupStorage(pdfURL: pdfURL)
        let stroke = PDFMarkupStroke(
            pageIndex: 2,
            points: [
                PDFMarkupPoint(CGPoint(x: 10, y: 10)),
                PDFMarkupPoint(CGPoint(x: 20, y: 25))
            ],
            color: PDFMarkupColor(UIColor.systemBlue),
            width: 6,
            isMarker: true
        )
        defer {
            try? FileManager.default.removeItem(at: pdfURL
                .deletingPathExtension()
                .appendingPathExtension("loopline-markups.json"))
        }

        try storage.save([stroke])
        let loaded = try storage.load()

        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].pageIndex, stroke.pageIndex)
        XCTAssertEqual(loaded[0].points.count, stroke.points.count)
        XCTAssertEqual(loaded[0].width, stroke.width)
        XCTAssertEqual(loaded[0].isMarker, stroke.isMarker)
    }
}
