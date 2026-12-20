import Foundation
import SwiftData

@Model
final class Project {
    var id: UUID = UUID()
    var name: String = ""
    @Attribute(originalName: "subtitle")
    var subtitleSize: String?
    var subtitleNeedleSize: String?
    var subtitleYarnType: String?
    var detailMeta: String?
    var sourceType: ImportSource = ImportSource.text
    var currentRow: Int = 0
    var currentRound: Int = 0
    var repeatCurrent: Int = 0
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
    var rows: [String] = []
    var sourceText: String?
    var sourceFilePath: String?
    var imageFilePaths: [String] = []
    var coverImagePath: String?
    var sourceFileIDs: [UUID]?
    var coverFileID: UUID?

    @Relationship(deleteRule: .cascade, inverse: \ProjectFile.project)
    var files: [ProjectFile]?
    var timeTrackingStateRawValue: String = ProjectTimeTrackingState.idle.rawValue
    var activeTimeSessionID: UUID?
    var timeSessionStops: [String: Date]?

    @Relationship(deleteRule: .cascade, inverse: \ProjectNote.project)
    var notes: [ProjectNote]?

    @Relationship(deleteRule: .cascade, inverse: \ProjectTimeSession.project)
    var timeSessions: [ProjectTimeSession]?

    init(
        id: UUID = UUID(),
        name: String,
        subtitleSize: String? = nil,
        subtitleNeedleSize: String? = nil,
        subtitleYarnType: String? = nil,
        detailMeta: String? = nil,
        sourceType: ImportSource,
        currentRow: Int = 0,
        currentRound: Int = 0,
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
        self.currentRound = currentRound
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

    var projectNotes: [ProjectNote] {
        get { notes ?? [] }
        set { notes = newValue }
    }

    var projectTimeSessions: [ProjectTimeSession] {
        get { timeSessions ?? [] }
        set { timeSessions = newValue }
    }

    var timeTrackingState: ProjectTimeTrackingState {
        get {
            ProjectTimeTrackingState(rawValue: timeTrackingStateRawValue) ?? .idle
        }
        set {
            timeTrackingStateRawValue = newValue.rawValue
        }
    }

    var imageReferences: [String] {
        guard sourceType == .image else { return [] }

        if !imageFilePaths.isEmpty {
            return imageFilePaths
        }

        return sourceFilePath.map { [$0] } ?? []
    }
}
