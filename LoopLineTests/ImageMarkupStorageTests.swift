import Foundation
import PencilKit
import XCTest

@testable import LoopLine

final class ImageMarkupStorageTests: XCTestCase {
    func testNonEmptyDrawingRoundTripsThroughStorage() throws {
        let imageURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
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
        let drawing = PKDrawing(strokes: [stroke])
        let storage = ImageMarkupStorage(imageURL: imageURL)

        try storage.save(drawing)
        let loadedDrawing = try storage.load()

        XCTAssertEqual(loadedDrawing.strokes.count, 1)
        try? storage.delete()
    }

    func testDrawingsAreStoredSeparatelyAndDeletedWithImage() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let first = directory.appendingPathComponent("first.jpg")
        let second = directory.appendingPathComponent("second.jpg")
        try Data().write(to: first)
        try Data().write(to: second)
        let firstStorage = ImageMarkupStorage(imageURL: first)
        let secondStorage = ImageMarkupStorage(imageURL: second)

        try firstStorage.save(PKDrawing())
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.appendingPathExtension("loopline-drawing").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: second.appendingPathExtension("loopline-drawing").path))
        XCTAssertTrue(try firstStorage.load().strokes.isEmpty)
        XCTAssertTrue(try secondStorage.load().strokes.isEmpty)

        ImportedImageStorage.delete(storedReference: first.path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.appendingPathExtension("loopline-drawing").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.path))
    }

    func testCorruptDrawingThrowsWithoutOverwritingData() throws {
        let imageURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let markupURL = imageURL.appendingPathExtension("loopline-drawing")
        let invalidData = Data("invalid".utf8)
        try invalidData.write(to: markupURL)
        defer { try? FileManager.default.removeItem(at: markupURL) }

        XCTAssertThrowsError(try ImageMarkupStorage(imageURL: imageURL).load())
        XCTAssertEqual(try Data(contentsOf: markupURL), invalidData)
    }

    func testSaveFailureIsReported() throws {
        let imageURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("missing.jpg")
        XCTAssertThrowsError(try ImageMarkupStorage(imageURL: imageURL).save(PKDrawing()))
    }
}
