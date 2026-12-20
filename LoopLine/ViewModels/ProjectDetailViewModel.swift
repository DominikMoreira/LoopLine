import Foundation
import Observation
import SwiftData

struct NoteDraft {
    var text = ""
    var rowNumberText = ""

    var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var rowNumber: Int? {
        let trimmedRow = rowNumberText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !trimmedRow.isEmpty, let rowNumber = Int(trimmedRow),
            rowNumber >= 0
        else {
            return nil
        }
        return rowNumber
    }

    var isValid: Bool {
        !trimmedText.isEmpty && hasValidRowNumber
    }

    init(text: String = "", rowNumberText: String = "") {
        self.text = text
        self.rowNumberText = rowNumberText
    }

    init(note: ProjectNote) {
        text = note.text
        rowNumberText = note.rowNumber.map(String.init) ?? ""
    }

    private var hasValidRowNumber: Bool {
        let trimmedRow = rowNumberText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        return trimmedRow.isEmpty || rowNumber != nil
    }
}

struct EditProjectDraft {
    var name: String
    var subtitleSize: String
    var subtitleNeedleSize: String
    var subtitleYarnType: String

    init(project: Project) {
        name = project.name
        subtitleSize = project.subtitleSize ?? ""
        subtitleNeedleSize = project.subtitleNeedleSize ?? ""
        subtitleYarnType = project.subtitleYarnType ?? ""
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedSubtitleSize: String {
        subtitleSize.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedSubtitleNeedleSize: String {
        subtitleNeedleSize.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedSubtitleYarnType: String {
        subtitleYarnType.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isValid: Bool {
        !trimmedName.isEmpty
    }
}

@MainActor
@Observable
final class ProjectDetailViewModel {
    var isShowingAddNote = false
    var isShowingDeleteConfirmation = false
    var isShowingEditProject = false
    var isShowingTextImport = false
    var projectTimeError: ProjectTimeTrackingError?

    private let timeTrackingService = ProjectTimeTrackingService()

    func totalRows(for project: Project) -> Int {
        project.rows.count
    }

    func progress(for project: Project) -> Double? {
        let totalRows = totalRows(for: project)
        guard totalRows > 0 else { return nil }
        let maxRowIndex = totalRows - 1
        let clampedRow = min(max(project.currentRow, 0), maxRowIndex)
        guard maxRowIndex > 0 else { return 1 }
        return Double(clampedRow) / Double(maxRowIndex)
    }

    func sourceMetaText(for project: Project) -> String {
        if let detailMeta = project.detailMeta, !detailMeta.isEmpty {
            return detailMeta
        }

        let totalRows = totalRows(for: project)
        return totalRows > 0
            ? String(localized: "\(totalRows) rows")
            : String(localized: project.sourceType.displayName)
    }

    func progressText(for project: Project) -> String {
        guard let progress = progress(for: project) else { return "--" }
        return progress.formatted(.percent.precision(.fractionLength(0)))
    }

    func repeatDisplayText(for project: Project) -> String {
        if let repeatTotal = project.repeatTotal {
            String(localized: "\(project.repeatCurrent) of \(repeatTotal)")
        } else {
            String(project.repeatCurrent)
        }
    }

    func rowDetailText(for project: Project) -> String? {
        let totalRows = totalRows(for: project)
        return totalRows > 0 ? String(localized: "of \(totalRows) rows") : nil
    }

    func canIncreaseRow(for project: Project) -> Bool {
        let totalRows = totalRows(for: project)
        return totalRows == 0 || project.currentRow < totalRows - 1
    }

    func canIncreaseRepeat(for project: Project) -> Bool {
        guard let repeatTotal = project.repeatTotal else { return true }
        return project.repeatCurrent < max(repeatTotal - 1, 0)
    }

    func incrementRow(for project: Project, in modelContext: ModelContext) {
        guard canIncreaseRow(for: project) else { return }
        project.currentRow += 1
        project.recordLastCounterChange(
            metric: .row,
            value: project.currentRow,
            direction: .increased
        )
        save(modelContext)
    }

    func decrementRow(for project: Project, in modelContext: ModelContext) {
        guard project.currentRow > 0 else { return }
        project.currentRow -= 1
        project.recordLastCounterChange(
            metric: .row,
            value: project.currentRow,
            direction: .decreased
        )
        save(modelContext)
    }

    func incrementRepeat(for project: Project, in modelContext: ModelContext) {
        guard canIncreaseRepeat(for: project) else { return }
        project.repeatCurrent += 1
        project.recordLastCounterChange(
            metric: .repeatCount,
            value: project.repeatCurrent,
            direction: .increased
        )
        save(modelContext)
    }

    func decrementRepeat(for project: Project, in modelContext: ModelContext) {
        guard project.repeatCurrent > 0 else { return }
        project.repeatCurrent -= 1
        project.recordLastCounterChange(
            metric: .repeatCount,
            value: project.repeatCurrent,
            direction: .decreased
        )
        save(modelContext)
    }

    func incrementRound(for project: Project, in modelContext: ModelContext) {
        project.currentRound += 1
        project.recordLastCounterChange(metric: .round, value: project.currentRound, direction: .increased)
        save(modelContext)
    }

    func decrementRound(for project: Project, in modelContext: ModelContext) {
        guard project.currentRound > 0 else { return }
        project.currentRound -= 1
        project.recordLastCounterChange(metric: .round, value: project.currentRound, direction: .decreased)
        save(modelContext)
    }

    func incrementStitch(for project: Project, in modelContext: ModelContext) {
        project.currentStitch += 1
        project.recordLastCounterChange(
            metric: .stitches,
            value: project.currentStitch,
            direction: .increased
        )
        save(modelContext)
    }

    func decrementStitch(for project: Project, in modelContext: ModelContext) {
        guard project.currentStitch > 0 else { return }
        project.currentStitch -= 1
        project.recordLastCounterChange(
            metric: .stitches,
            value: project.currentStitch,
            direction: .decreased
        )
        save(modelContext)
    }

    func addNote(
        from draft: NoteDraft,
        to project: Project,
        in modelContext: ModelContext
    ) {
        let note = ProjectNote(
            text: draft.trimmedText,
            rowNumber: draft.rowNumber
        )

        modelContext.insert(note)
        project.projectNotes.append(note)
        save(modelContext)
        isShowingAddNote = false
    }

    func updateNote(
        _ note: ProjectNote,
        from draft: NoteDraft,
        in modelContext: ModelContext
    ) {
        note.text = draft.trimmedText
        note.rowNumber = draft.rowNumber
        save(modelContext)
    }

    func deleteNote(_ note: ProjectNote, in modelContext: ModelContext) {
        modelContext.delete(note)
        save(modelContext)
    }

    func deleteProject(_ project: Project, in modelContext: ModelContext) {
        ProjectCleanupService.deleteImportedSource(for: project)
        modelContext.delete(project)
        save(modelContext)
    }

    func startProjectTime(
        for project: Project,
        in modelContext: ModelContext
    ) {
        performProjectTimeOperation {
            try timeTrackingService.start(project: project, in: modelContext)
        }
    }

    func pauseProjectTime(
        for project: Project,
        in modelContext: ModelContext
    ) {
        performProjectTimeOperation {
            try timeTrackingService.pause(project: project, in: modelContext)
        }
    }

    func finishProjectTime(
        for project: Project,
        endingAt endDate: Date = .now,
        in modelContext: ModelContext
    ) {
        performProjectTimeOperation {
            try timeTrackingService.finish(
                project: project,
                in: modelContext,
                endingAt: endDate
            )
        }
    }

    func resetProjectTime(
        for project: Project,
        in modelContext: ModelContext
    ) {
        performProjectTimeOperation {
            try timeTrackingService.reset(project: project, in: modelContext)
        }
    }

    func saveProjectTimeSessions(
        _ edits: [ProjectTimeSessionEdit],
        deleting deletedSessions: [ProjectTimeSession],
        for project: Project,
        in modelContext: ModelContext
    ) throws {
        try timeTrackingService.applyEdits(
            edits,
            deleting: deletedSessions,
            for: project,
            in: modelContext
        )
    }

    func totalProjectTime(
        for project: Project,
        at date: Date = .now
    ) -> TimeInterval {
        timeTrackingService.totalDuration(for: project, at: date)
    }

    func currentProjectSessionTime(
        for project: Project,
        at date: Date = .now
    ) -> TimeInterval? {
        timeTrackingService.currentSessionDuration(for: project, at: date)
    }

    func completedProjectTimeSessionEnd(
        for session: ProjectTimeSession,
        in project: Project
    ) -> Date? {
        timeTrackingService.completedEnd(for: session, in: project)
    }

    func importPastedText(
        _ text: String,
        into project: Project,
        in modelContext: ModelContext
    ) {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        ProjectCleanupService.deleteImportedSource(for: project)
        for file in project.files ?? [] {
            modelContext.delete(file)
        }
        project.sourceFileIDs = []
        project.coverFileID = nil
        project.imageFilePaths = []
        project.sourceType = .text
        project.sourceText = trimmedText
        project.sourceFilePath = nil
        project.coverImagePath = nil
        project.rows = PatternTextNormalizer.rows(from: trimmedText)
        project.currentRow = clampedCurrentRow(for: project)
        save(modelContext)
        isShowingTextImport = false
    }

    private func clampedCurrentRow(for project: Project) -> Int {
        guard !project.rows.isEmpty else { return 0 }
        return min(max(project.currentRow, 0), project.rows.count - 1)
    }

    private func save(_ modelContext: ModelContext) {
        try? modelContext.save()
    }

    private func performProjectTimeOperation(_ operation: () throws -> Void) {
        do {
            try operation()
        } catch {
            projectTimeError = ProjectTimeTrackingError.from(error)
        }
    }
}

@MainActor
@Observable
final class EditProjectViewModel {
    var draft: EditProjectDraft

    init(project: Project) {
        draft = EditProjectDraft(project: project)
    }

    func saveProject(_ project: Project, in modelContext: ModelContext) {
        project.name = draft.trimmedName
        project.subtitleSize =
            draft.trimmedSubtitleSize.isEmpty ? nil : draft.trimmedSubtitleSize
        project.subtitleNeedleSize =
            draft.trimmedSubtitleNeedleSize.isEmpty
            ? nil : draft.trimmedSubtitleNeedleSize
        project.subtitleYarnType =
            draft.trimmedSubtitleYarnType.isEmpty
            ? nil : draft.trimmedSubtitleYarnType
        try? modelContext.save()
    }
}

@MainActor
@Observable
final class AddNoteViewModel {
    var draft: NoteDraft
    var attachesToRow: Bool

    init(currentRow: Int) {
        draft = NoteDraft(text: "", rowNumberText: String(currentRow))
        attachesToRow = true
    }

    init(note: ProjectNote) {
        draft = NoteDraft(note: note)
        attachesToRow = note.rowNumber != nil
    }

    func setAttachesToRow(_ isAttached: Bool) {
        attachesToRow = isAttached
        if !isAttached {
            draft.rowNumberText = ""
        }
    }

    func adjustRow(by offset: Int) {
        let currentValue = draft.rowNumber ?? 0
        draft.rowNumberText = String(max(0, currentValue + offset))
    }
}
