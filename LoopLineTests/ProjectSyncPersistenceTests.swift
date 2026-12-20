import PencilKit
import SwiftData
import XCTest

@testable import LoopLine

final class ProjectSyncPersistenceTests: XCTestCase {
    @MainActor
    func testUpgradeKeepsProjectsNotesSessionsAndLocalSettings() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let projectURL = directory.appendingPathComponent("default.store")
        let settingsURL = directory.appendingPathComponent("Settings.store")
        try writePreviousStore(to: projectURL)

        let projects = ModelConfiguration(
            schema: LoopLineModelContainer.projectSchema, url: projectURL, cloudKitDatabase: .none
        )
        let settings = ModelConfiguration(
            schema: Schema([AppSettings.self]), url: settingsURL, cloudKitDatabase: .none
        )
        try LoopLineModelContainer.migrateSettings(from: projectURL, to: settings)
        try LoopLineModelContainer.migrateSettings(from: projectURL, to: settings)

        let container = try ModelContainer(for: LoopLineModelContainer.schema, configurations: projects, settings)
        let context = container.mainContext
        let project = try XCTUnwrap(context.fetch(FetchDescriptor<Project>()).first)
        XCTAssertEqual(project.name, "Legacy cardigan")
        XCTAssertEqual(project.subtitleSize, "M")
        XCTAssertEqual(project.rows, ["Knit"])
        XCTAssertEqual(project.projectNotes.map(\.text), ["Use a larger needle"])
        XCTAssertEqual(project.projectTimeSessions.count, 1)

        let preferences = try context.fetch(FetchDescriptor<AppSettings>())
        XCTAssertEqual(preferences.count, 1)
        XCTAssertEqual(preferences.first?.largeControls, true)
        XCTAssertEqual(preferences.first?.guideOpacity, 0.7)
    }

    @MainActor
    func testOrderedImagesAndDrawingSurviveSaveAndCascadeOnDeletion() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = directory.appendingPathComponent("first.jpg")
        let second = directory.appendingPathComponent("second.jpg")
        try Data([1]).write(to: first)
        try Data([2]).write(to: second)
        let stroke = PKStroke(
            ink: PKInk(.pen, color: .black),
            path: PKStrokePath(controlPoints: [
                PKStrokePoint(location: CGPoint(x: 10, y: 10), timeOffset: 0, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: 1),
                PKStrokePoint(location: CGPoint(x: 20, y: 20), timeOffset: 1, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: 1)
            ], creationDate: .now)
        )
        try ImageMarkupStorage(imageURL: second).save(PKDrawing(strokes: [stroke]))
        let schema = LoopLineModelContainer.projectSchema
        let configuration = ModelConfiguration(
            schema: schema, url: directory.appendingPathComponent("projects.store"), cloudKitDatabase: .none
        )
        let container = try ModelContainer(for: schema, configurations: configuration)
        let context = container.mainContext
        let project = Project(name: "Images", sourceType: .image, imageFilePaths: [first.path, second.path])
        context.insert(project)
        try context.save()

        ProjectFileStorage.migrateExistingFiles(in: container)
        ProjectFileStorage.migrateExistingFiles(in: container)

        let freshContext = ModelContext(container)
        let saved = try XCTUnwrap(freshContext.fetch(FetchDescriptor<Project>()).first)
        XCTAssertEqual(saved.orderedSourceFiles.map(\.data), [Data([1]), Data([2])])
        XCTAssertEqual(try saved.orderedSourceFiles.last?.loadDrawings()[0]?.strokes.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.path))
        XCTAssertEqual(try freshContext.fetchCount(FetchDescriptor<ProjectFile>()), 2)

        freshContext.delete(saved)
        try freshContext.save()
        XCTAssertEqual(try freshContext.fetchCount(FetchDescriptor<ProjectFile>()), 0)
        XCTAssertEqual(try freshContext.fetchCount(FetchDescriptor<ProjectDrawing>()), 0)
    }

    @MainActor
    func testMissingImageKeepsPageIndicesUntilFilesArrive() throws {
        let project = Project(name: "Images", sourceType: .image)
        let first = ProjectFile(fileName: "first.jpg", data: Data([1]))
        let second = ProjectFile(fileName: "second.jpg", data: Data([2]))
        project.sourceFileIDs = [first.id, second.id]
        project.lastImagePageIndex = 1
        project.files = [second]
        XCTAssertTrue(ImageReadingViewModel().imageReferences(for: project).isEmpty)

        project.files = [second, first]
        let references = ImageReadingViewModel().imageReferences(for: project)
        XCTAssertEqual(references.map { URL(fileURLWithPath: $0).lastPathComponent }, ["first.jpg", "second.jpg"])
        XCTAssertEqual(project.lastImagePageIndex, 1)
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @MainActor
    private func writePreviousStore(to url: URL) throws {
        let schema = Schema([
            PreviousLocalSchema.Project.self, PreviousLocalSchema.ProjectNote.self,
            PreviousLocalSchema.ProjectTimeSession.self, PreviousLocalSchema.AppSettings.self
        ])
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: configuration)
        let project = PreviousLocalSchema.Project(
            name: "Legacy cardigan", subtitleSize: "M", sourceType: .text, rows: ["Knit"],
            notes: [PreviousLocalSchema.ProjectNote(text: "Use a larger needle")],
            timeSessions: [PreviousLocalSchema.ProjectTimeSession(startedAt: .now)]
        )
        container.mainContext.insert(project)
        container.mainContext.insert(PreviousLocalSchema.AppSettings(largeControls: true, guideOpacity: 0.7))
        try container.mainContext.save()
    }
}

// This schema matches the local store shipped before iCloud sync.
private enum PreviousLocalSchema {
    @Model
    final class Project {
        var id: UUID
        var name: String
        @Attribute(originalName: "subtitle")
        var subtitleSize: String?
        var subtitleNeedleSize: String?
        var subtitleYarnType: String?
        var detailMeta: String?
        var sourceType: ImportSource
        var currentRow: Int
        var repeatCurrent: Int
        var currentStitch: Int = 0
        var repeatTotal: Int?
        var selectedTrackingMetricRawValue: String = ReadingTrackingMetric.row
            .rawValue
        var lastCounterMetricRawValue: String?
        var lastCounterValue: Int?
        var lastCounterChangeDirectionRawValue: String?
        var lastCounterChangedAt: Date?
        var lastPDFPageIndex: Int = 0
        var lastPDFPageVerticalPosition: Double = 0
        var lastImagePageIndex: Int = 0
        var lastImagePageVerticalPosition: Double = 0
        var rows: [String]
        var sourceText: String?
        var sourceFilePath: String?
        var imageFilePaths: [String] = []
        var coverImagePath: String?
        var timeTrackingStateRawValue: String = ProjectTimeTrackingState.idle.rawValue

        @Relationship(deleteRule: .cascade, inverse: \ProjectNote.project)
        var notes: [ProjectNote]

        @Relationship(deleteRule: .cascade, inverse: \ProjectTimeSession.project)
        var timeSessions: [ProjectTimeSession]

        init(
            id: UUID = UUID(),
            name: String,
            subtitleSize: String? = nil,
            subtitleNeedleSize: String? = nil,
            subtitleYarnType: String? = nil,
            detailMeta: String? = nil,
            sourceType: ImportSource,
            currentRow: Int = 0,
            repeatCurrent: Int = 0,
            currentStitch: Int = 0,
            repeatTotal: Int? = nil,
            rows: [String] = [],
            sourceText: String? = nil,
            sourceFilePath: String? = nil,
            imageFilePaths: [String] = [],
            coverImagePath: String? = nil,
            notes: [ProjectNote] = [],
            timeSessions: [ProjectTimeSession] = []
        ) {
            self.id = id
            self.name = name
            self.subtitleSize = subtitleSize
            self.subtitleNeedleSize = subtitleNeedleSize
            self.subtitleYarnType = subtitleYarnType
            self.detailMeta = detailMeta
            self.sourceType = sourceType
            self.currentRow = currentRow
            self.repeatCurrent = repeatCurrent
            self.currentStitch = currentStitch
            self.repeatTotal = repeatTotal
            self.rows = rows
            self.sourceText = sourceText
            self.sourceFilePath = sourceFilePath
            self.imageFilePaths = imageFilePaths
            self.coverImagePath = coverImagePath
            self.notes = notes
            self.timeSessions = timeSessions
        }

    }

    @Model
    final class ProjectNote {
        var id: UUID
        var text: String
        var rowNumber: Int?
        var project: Project?

        init(
            id: UUID = UUID(),
            text: String,
            rowNumber: Int? = nil,
            project: Project? = nil
        ) {
            self.id = id
            self.text = text
            self.rowNumber = rowNumber
            self.project = project
        }
    }

    @Model
    final class ProjectTimeSession {
        var id: UUID
        var startedAt: Date
        var endedAt: Date?
        var project: Project?

        init(
            id: UUID = UUID(),
            startedAt: Date,
            endedAt: Date? = nil,
            project: Project? = nil
        ) {
            self.id = id
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.project = project
        }
    }

    @Model
    final class AppSettings {
        var largeControls: Bool
        var guideOpacity: Double

        init(
            largeControls: Bool = false,
            guideOpacity: Double = 0.35
        ) {
            self.largeControls = largeControls
            self.guideOpacity = guideOpacity
        }
    }
}
