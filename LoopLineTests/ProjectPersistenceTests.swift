//
//  LoopLineTests.swift
//  LoopLineTests
//
//  Created by Dominik de Jesus Moreira on 09.09.26.
//

import SwiftData
import Testing
import XCTest

@testable import LoopLine

final class ProjectPersistenceTests: XCTestCase {
    @MainActor
    func testPDFURLRequiresPDFSourceAndExistingFile() throws {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "LoopLine-PDF-Resolver-\(UUID().uuidString).pdf"
            )
        try Data().write(to: fileURL)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let pdfProject = Project(
            name: "PDF",
            sourceType: .pdf,
            sourceFilePath: fileURL.path
        )
        XCTAssertEqual(ImportedPDFStorage.fileURL(for: pdfProject), fileURL)

        let textProject = Project(
            name: "Text",
            sourceType: .text,
            sourceFilePath: fileURL.path
        )
        XCTAssertNil(ImportedPDFStorage.fileURL(for: textProject))

        let missingPDFProject = Project(name: "Missing PDF", sourceType: .pdf)
        XCTAssertNil(ImportedPDFStorage.fileURL(for: missingPDFProject))
    }

    @MainActor
    func testNewProjectTitleAndPatternValidation() {
        var draft = NewProjectDraft()
        XCTAssertFalse(draft.isValid)

        draft.name = "   \n"
        draft.setPastedText("Knit one row")
        XCTAssertFalse(draft.isValid)

        draft.name = "  Scarf  "
        XCTAssertTrue(draft.isValid)
        XCTAssertEqual(draft.trimmedName, "Scarf")
    }

    @MainActor
    func testCancelledPickersPreserveFormState() {
        let viewModel = CreateProjectViewModel()
        viewModel.draft.name = "Scarf"
        viewModel.draft.subtitleSize = "For Alex"

        viewModel.importPDF(from: .failure(CocoaError(.userCancelled)))
        viewModel.importImages(from: [])

        XCTAssertEqual(viewModel.draft.name, "Scarf")
        XCTAssertEqual(viewModel.draft.subtitleSize, "For Alex")
        XCTAssertNil(viewModel.errorMessage)
    }

    @MainActor
    func testCancellingTextEditingDoesNotReplaceSavedText() {
        let viewModel = CreateProjectViewModel()
        viewModel.savePatternText("Original pattern")
        viewModel.showTextEditor()

        XCTAssertEqual(viewModel.draft.sourceText, "Original pattern")
        XCTAssertEqual(viewModel.draft.sourceType, .text)
    }

    @MainActor
    func testPatternSourceTransitionsAndRemoval() {
        let viewModel = CreateProjectViewModel()

        viewModel.adoptPDF(path: "pattern.pdf", fileName: "Cable.pdf")
        XCTAssertEqual(viewModel.draft.sourceType, .pdf)
        XCTAssertEqual(viewModel.draft.sourceFileName, "Cable.pdf")

        viewModel.adoptImages(paths: ["first.jpg", "second.jpg"])
        XCTAssertEqual(viewModel.draft.sourceType, .image)
        XCTAssertEqual(
            viewModel.draft.imageFilePaths,
            ["first.jpg", "second.jpg"]
        )

        viewModel.savePatternText("Row 1: knit")
        XCTAssertEqual(viewModel.draft.sourceType, .text)
        XCTAssertEqual(viewModel.draft.sourceText, "Row 1: knit")

        viewModel.removeSelectedSource()
        XCTAssertNil(viewModel.draft.sourceType)
        XCTAssertFalse(viewModel.draft.isValid)
    }

    @MainActor
    func testCreateProjectPersistsTrimmedFormAndPattern() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let viewModel = ProjectListViewModel()
        var draft = NewProjectDraft()
        draft.name = "  Cable Hat  "
        draft.subtitleSize = "  Winter gift  "
        draft.subtitleNeedleSize = "  4 mm  "
        draft.subtitleYarnType = "  Merino wool  "
        draft.setPastedText("  Row 1: knit  ")

        try viewModel.createProject(from: draft, in: context)

        let savedProject = try XCTUnwrap(
            try context.fetch(FetchDescriptor<Project>()).first
        )
        XCTAssertEqual(savedProject.name, "Cable Hat")
        XCTAssertEqual(savedProject.subtitleSize, "Winter gift")
        XCTAssertEqual(savedProject.subtitleNeedleSize, "4 mm")
        XCTAssertEqual(savedProject.subtitleYarnType, "Merino wool")
        XCTAssertEqual(savedProject.sourceType, .text)
        XCTAssertEqual(savedProject.sourceText, "Row 1: knit")
        XCTAssertEqual(savedProject.rows, ["Row 1: knit"])
    }

    @MainActor
    func testEditingProjectPersistsTrimmedMaterialDetailsWithoutSubtitle()
        throws
    {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(name: "Scarf", sourceType: .text)
        context.insert(project)
        try context.save()

        let viewModel = EditProjectViewModel(project: project)
        viewModel.draft.subtitleNeedleSize = "  3.5 mm  "
        viewModel.draft.subtitleYarnType = "  Cotton  "
        viewModel.saveProject(project, in: context)

        let freshContext = ModelContext(container)
        let savedProject = try XCTUnwrap(
            try freshContext.fetch(FetchDescriptor<Project>()).first
        )
        XCTAssertNil(savedProject.subtitleSize)
        XCTAssertEqual(savedProject.subtitleNeedleSize, "3.5 mm")
        XCTAssertEqual(savedProject.subtitleYarnType, "Cotton")
    }

    @MainActor
    func testFailedPersistenceKeepsDraftAndShowsError() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let listViewModel = ProjectListViewModel()
        let createViewModel = CreateProjectViewModel()
        createViewModel.draft.name = "Scarf"
        createViewModel.draft.subtitleSize = "Blue"
        createViewModel.savePatternText("Knit every row")

        createViewModel.createProject { draft in
            try listViewModel.createProject(from: draft, in: context) { _ in
                throw TestError.saveFailed
            }
        }

        XCTAssertEqual(createViewModel.draft.name, "Scarf")
        XCTAssertEqual(createViewModel.draft.subtitleSize, "Blue")
        XCTAssertEqual(createViewModel.draft.sourceText, "Knit every row")
        XCTAssertNotNil(createViewModel.errorMessage)
        XCTAssertFalse(createViewModel.didCreateProject)
        XCTAssertTrue(try context.fetch(FetchDescriptor<Project>()).isEmpty)
    }

    @MainActor
    func testProjectPreservesTrackingValuesAfterSaveAndFetch() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(
            name: "Aran Cable Sweater",
            sourceType: .text,
            currentRow: 12,
            currentRound: 7,
            repeatCurrent: 3,
            currentStitch: 48,
            rows: ["Knit the cable pattern."],
            sourceText: "Knit the cable pattern."
        )
        context.insert(project)
        try context.save()

        let freshContext = ModelContext(container)
        let projects = try freshContext.fetch(FetchDescriptor<Project>())

        XCTAssertEqual(projects.count, 1)
        let savedProject = try XCTUnwrap(projects.first)
        XCTAssertEqual(savedProject.id, project.id)
        XCTAssertEqual(savedProject.name, "Aran Cable Sweater")
        XCTAssertEqual(savedProject.sourceType, .text)
        XCTAssertEqual(savedProject.rows, ["Knit the cable pattern."])
        XCTAssertEqual(savedProject.sourceText, "Knit the cable pattern.")
        XCTAssertTrue(savedProject.projectNotes.isEmpty)
        XCTAssertEqual(savedProject.currentRow, 12)
        XCTAssertEqual(savedProject.currentRound, 7)
        XCTAssertEqual(savedProject.currentStitch, 48)
        XCTAssertEqual(savedProject.repeatCurrent, 3)
    }

    @MainActor
    func testEditingNotePersistsTextAndRow() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let note = ProjectNote(text: "Original", rowNumber: 2)
        let project = Project(name: "Scarf", sourceType: .text, notes: [note])
        context.insert(project)
        try context.save()

        let draft = NoteDraft(text: "  Updated note  ", rowNumberText: "5")
        ProjectDetailViewModel().updateNote(note, from: draft, in: context)

        let savedNote = try XCTUnwrap(
            try context.fetch(FetchDescriptor<ProjectNote>()).first
        )
        XCTAssertEqual(savedNote.text, "Updated note")
        XCTAssertEqual(savedNote.rowNumber, 5)
    }

    @MainActor
    func testDeletingNoteRemovesItFromPersistence() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let note = ProjectNote(text: "Remove me")
        let project = Project(name: "Scarf", sourceType: .text, notes: [note])
        context.insert(project)
        try context.save()

        ProjectDetailViewModel().deleteNote(note, in: context)

        XCTAssertTrue(try context.fetch(FetchDescriptor<ProjectNote>()).isEmpty)
    }

    @MainActor
    func testRoundCounterAcrossReadingAndProjectViews() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(name: "Hat", sourceType: .pdf)
        context.insert(project)
        let reading = PDFReadingViewModel()
        reading.selectMetric(.round, for: project, in: context)
        reading.incrementSelectedMetric(for: project, in: context)
        XCTAssertEqual(project.currentRound, 1)
        XCTAssertEqual(project.lastCounterChange?.metric, .round)
        XCTAssertEqual(project.lastCounterChange?.direction, .increased)
        let restored = PDFReadingViewModel()
        restored.restoreSelectedMetric(for: project)
        XCTAssertEqual(restored.selectedMetric, .round)
        let detail = ProjectDetailViewModel()
        detail.incrementRound(for: project, in: context)
        reading.decrementSelectedMetric(for: project, in: context)
        detail.decrementRound(for: project, in: context)
        detail.decrementRound(for: project, in: context)
        XCTAssertEqual(project.currentRound, 0)
        XCTAssertEqual(project.lastCounterChange?.direction, .decreased)
        reading.incrementSelectedMetric(for: project, in: context)
        ReadingModeViewModel().resetCounters(for: project, in: context)
        XCTAssertEqual(project.currentRound, 0)
        XCTAssertNil(project.lastCounterChange)
        let saved = try XCTUnwrap(try ModelContext(container).fetch(FetchDescriptor<Project>()).first)
        XCTAssertEqual(saved.currentRound, 0)
    }

    @MainActor
    func testResettingIndividualCountersPersistsAndDoesNotChangeOthers() throws {
        for metric in ReadingTrackingMetric.allCases {
            let container = try makeContainer()
            let context = ModelContext(container)
            let project = Project(name: "Hat", sourceType: .text, currentRow: 4, currentRound: 3, repeatCurrent: 2, currentStitch: 5)
            context.insert(project)
            try context.save()

            project.resetCounter(metric, in: context)
            XCTAssertEqual(project.lastCounterChange?.metric, metric)
            XCTAssertEqual(project.lastCounterChange?.value, 0)
            XCTAssertEqual(project.lastCounterChange?.direction, .set)
            let previousChange = project.lastCounterChange
            project.resetCounter(metric, in: context)
            XCTAssertEqual(project.lastCounterChange, previousChange)

            let saved = try XCTUnwrap(try ModelContext(container).fetch(FetchDescriptor<Project>()).first)
            XCTAssertEqual(saved.currentRow, metric == .row ? 0 : 4, "Reset: \(metric)")
            XCTAssertEqual(saved.currentRound, metric == .round ? 0 : 3, "Reset: \(metric)")
            XCTAssertEqual(saved.repeatCurrent, metric == .repeatCount ? 0 : 2, "Reset: \(metric)")
            XCTAssertEqual(saved.currentStitch, metric == .stitches ? 0 : 5, "Reset: \(metric)")
        }
    }

    @MainActor
    func testCounterChangesRecordMetricValueDirectionAndTimestamp() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(name: "Scarf", sourceType: .pdf)
        let viewModel = PDFReadingViewModel()

        viewModel.incrementSelectedMetric(for: project, in: context)

        let change = try XCTUnwrap(project.lastCounterChange)
        XCTAssertEqual(change.metric, .row)
        XCTAssertEqual(change.value, 1)
        XCTAssertEqual(change.direction, .increased)
        XCTAssertNotNil(project.lastCounterChangedAt)
    }

    @MainActor
    func testNewCounterChangeReplacesThePreviousChange() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(name: "Scarf", sourceType: .pdf)
        let viewModel = PDFReadingViewModel()

        viewModel.incrementSelectedMetric(for: project, in: context)
        viewModel.selectMetric(.stitches, for: project, in: context)
        viewModel.incrementSelectedMetric(for: project, in: context)

        let change = try XCTUnwrap(project.lastCounterChange)
        XCTAssertEqual(change.metric, .stitches)
        XCTAssertEqual(change.value, 1)
        XCTAssertEqual(change.direction, .increased)
    }

    @MainActor
    func testIneffectiveDecrementDoesNotReplaceTheLastCounterChange() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(name: "Scarf", sourceType: .pdf)
        let timestamp = Date(timeIntervalSinceReferenceDate: 12_345)
        project.recordLastCounterChange(
            metric: .repeatCount,
            value: 2,
            direction: .decreased,
            timestamp: timestamp
        )
        let viewModel = PDFReadingViewModel()

        viewModel.decrementSelectedMetric(for: project, in: context)

        let change = try XCTUnwrap(project.lastCounterChange)
        XCTAssertEqual(change.metric, .repeatCount)
        XCTAssertEqual(change.value, 2)
        XCTAssertEqual(change.direction, .decreased)
        XCTAssertEqual(change.timestamp, timestamp)
    }

    @MainActor
    func testSelectingAnotherMetricDoesNotChangeTheLastCounterChange() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(name: "Scarf", sourceType: .pdf)
        let timestamp = Date(timeIntervalSinceReferenceDate: 12_345)
        project.recordLastCounterChange(
            metric: .row,
            value: 4,
            direction: .increased,
            timestamp: timestamp
        )
        let viewModel = PDFReadingViewModel()

        viewModel.selectMetric(.repeatCount, for: project, in: context)

        XCTAssertEqual(viewModel.selectedMetric, .repeatCount)
        XCTAssertEqual(project.lastCounterChange?.metric, .row)
        XCTAssertEqual(project.lastCounterChange?.value, 4)
        XCTAssertEqual(project.lastCounterChange?.timestamp, timestamp)
    }

    @MainActor
    func testDirectRowSelectionRecordsANeutralCounterChange() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(
            name: "Scarf",
            sourceType: .text,
            rows: ["Row 1", "Row 2", "Row 3"]
        )
        let viewModel = ReadingModeViewModel()

        viewModel.selectRow(at: 2, in: project, modelContext: context)

        let change = try XCTUnwrap(project.lastCounterChange)
        XCTAssertEqual(change.metric, .row)
        XCTAssertEqual(change.value, 2)
        XCTAssertEqual(change.direction, .set)
    }

    @MainActor
    func testLastCounterChangePersistsAndProjectsRemainIndependent() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let firstProject = Project(name: "Scarf", sourceType: .text)
        let secondProject = Project(name: "Socks", sourceType: .text)
        firstProject.recordLastCounterChange(
            metric: .stitches,
            value: 24,
            direction: .increased
        )
        context.insert(firstProject)
        context.insert(secondProject)
        try context.save()

        let freshContext = ModelContext(container)
        let savedProjects = try freshContext.fetch(FetchDescriptor<Project>())
        let savedFirstProject = try XCTUnwrap(
            savedProjects.first { $0.id == firstProject.id }
        )
        let savedSecondProject = try XCTUnwrap(
            savedProjects.first { $0.id == secondProject.id }
        )

        XCTAssertEqual(savedFirstProject.lastCounterChange?.metric, .stitches)
        XCTAssertEqual(savedFirstProject.lastCounterChange?.value, 24)
        XCTAssertEqual(
            savedFirstProject.lastCounterChange?.direction,
            .increased
        )
        XCTAssertNotNil(savedFirstProject.lastCounterChange?.timestamp)
        XCTAssertNil(savedSecondProject.lastCounterChange)
    }

    func testLastCounterChangeTimestampUsesTimeTodayAndDateForOlderChanges() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let locale = Locale(identifier: "en_US")
        let now =
            calendar.date(
                from: DateComponents(
                    year: 2026,
                    month: 10,
                    day: 18,
                    hour: 17,
                    minute: 48
                )
            ) ?? .now
        let today = calendar.date(byAdding: .minute, value: -1, to: now) ?? now
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now

        let todayText = LastCounterChangeFormatter.timestampText(
            for: today,
            now: now,
            calendar: calendar,
            locale: locale
        )
        let olderText = LastCounterChangeFormatter.timestampText(
            for: yesterday,
            now: now,
            calendar: calendar,
            locale: locale
        )

        XCTAssertFalse(todayText.contains("2026"))
        XCTAssertTrue(olderText.contains("2026"))
    }

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: Project.self,
            ProjectNote.self,
            ProjectTimeSession.self,
            ProjectFile.self,
            ProjectDrawing.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    private enum TestError: Error {
        case saveFailed
    }
}

@Suite("PDF Reading State Persistence")
struct PDFReadingStatePersistenceTests {
    @Test @MainActor
    func persistsReadingPositionAndSelectedMetric() throws {
        let container = try ModelContainer(
            for: Project.self,
            ProjectNote.self,
            ProjectTimeSession.self,
            ProjectFile.self,
            ProjectDrawing.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let project = Project(name: "Cable Chart", sourceType: .pdf)
        project.lastPDFPageIndex = 4
        project.lastPDFPageVerticalPosition = 0.375
        project.selectedTrackingMetricRawValue =
            ReadingTrackingMetric.stitches.rawValue
        context.insert(project)
        try context.save()

        let freshContext = ModelContext(container)
        let savedProject = try #require(
            try freshContext.fetch(FetchDescriptor<Project>()).first
        )

        #expect(savedProject.lastPDFPageIndex == 4)
        #expect(savedProject.lastPDFPageVerticalPosition == 0.375)
        #expect(
            savedProject.selectedTrackingMetricRawValue
                == ReadingTrackingMetric.stitches.rawValue
        )
    }

    @Test @MainActor
    func fallsBackToRowForAnUnknownSavedMetric() {
        let project = Project(name: "Cable Chart", sourceType: .pdf)
        project.selectedTrackingMetricRawValue = "unknown"
        let viewModel = PDFReadingViewModel()

        viewModel.restoreSelectedMetric(for: project)

        #expect(viewModel.selectedMetric == .row)
    }
}

@Suite("Image Reading State Persistence")
struct ImageReadingStatePersistenceTests {
    @Test @MainActor
    func persistsReadingPosition() throws {
        let container = try ModelContainer(
            for: Project.self,
            ProjectNote.self,
            ProjectTimeSession.self,
            ProjectFile.self,
            ProjectDrawing.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let project = Project(name: "Printed Pattern", sourceType: .image)
        project.lastImagePageIndex = 2
        project.lastImagePageVerticalPosition = 0.625
        context.insert(project)
        try context.save()

        let freshContext = ModelContext(container)
        let savedProject = try #require(
            try freshContext.fetch(FetchDescriptor<Project>()).first
        )

        #expect(savedProject.lastImagePageIndex == 2)
        #expect(savedProject.lastImagePageVerticalPosition == 0.625)
    }

    @Test @MainActor
    func clampsInvalidReadingPosition() {
        let project = Project(name: "Printed Pattern", sourceType: .image)
        project.lastImagePageIndex = -4
        project.lastImagePageVerticalPosition = 1.5
        let viewModel = ImageReadingViewModel()

        let position = viewModel.restoreReadingPosition(for: project)

        #expect(position.pageIndex == 0)
        #expect(position.verticalPosition == 1)
    }
}
