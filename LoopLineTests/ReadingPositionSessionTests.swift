import XCTest

@testable import LoopLine

final class ReadingPositionSessionTests: XCTestCase {
    func testOpenPDFAdoptsSyncedPositionWithoutSavingOnClose() {
        let initial = PDFReadingPosition(pageIndex: 1, verticalPosition: 0.3)
        let synced = PDFReadingPosition(pageIndex: 4, verticalPosition: 0.7)
        var reader = ReadingPositionSession(position: initial)

        XCTAssertTrue(reader.receive(synced))
        XCTAssertEqual(reader.storedPosition, synced)
        XCTAssertNil(reader.takeLocalChange(at: initial))
    }

    func testOpenImageReaderAdoptsSyncedPositionWithoutSavingInBackground() {
        let initial = ImageReadingPosition(pageIndex: 0, verticalPosition: 0.2)
        let synced = ImageReadingPosition(pageIndex: 2, verticalPosition: 0.8)
        var reader = ReadingPositionSession(position: initial)

        XCTAssertTrue(reader.receive(synced))
        XCTAssertFalse(reader.receive(synced))
        XCTAssertNil(reader.takeLocalChange(at: initial))
    }

    func testIncomingPositionDiscardsEarlierLocalNavigation() {
        var reader = ReadingPositionSession(position: 0)
        reader.recordLocalNavigation()

        XCTAssertTrue(reader.receive(2))
        XCTAssertNil(reader.takeLocalChange(at: 1))
        XCTAssertEqual(reader.storedPosition, 2)
    }

    func testNavigationAfterIncomingPositionSavesOnceWithNewBaseline() {
        var reader = ReadingPositionSession(position: 0)
        XCTAssertTrue(reader.receive(2))
        reader.recordLocalNavigation()
        XCTAssertFalse(reader.receive(2))

        let change = reader.takeLocalChange(at: 3)
        XCTAssertEqual(change?.position, 3)
        XCTAssertEqual(change?.previous, 2)
        XCTAssertNil(reader.takeLocalChange(at: 3))
    }

    func testUnchangedReaderDoesNotCalculatePosition() {
        var reader = ReadingPositionSession(position: 0)

        func calculatePosition() -> Int? {
            XCTFail("Position should only be calculated after navigation")
            return nil
        }

        XCTAssertNil(reader.takeLocalChange(at: calculatePosition()))
    }
}
