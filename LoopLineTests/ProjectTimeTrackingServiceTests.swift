import SwiftData
import XCTest

@testable import LoopLine

final class ProjectTimeTrackingServiceTests: XCTestCase {
    @MainActor
    func testOverlappingSyncedSessionsCountElapsedTimeOnce() {
        let start = Date(timeIntervalSince1970: 10_000)
        let project = Project(name: "Scarf", sourceType: .text, timeSessions: [
            ProjectTimeSession(startedAt: start, endedAt: start.addingTimeInterval(60)),
            ProjectTimeSession(startedAt: start.addingTimeInterval(30), endedAt: start.addingTimeInterval(90))
        ])

        XCTAssertEqual(ProjectTimeTrackingService().totalDuration(for: project), 90)
    }

    @MainActor
    func testStartPauseResumeAndFinishPreservesAllSessionTime() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(name: "Scarf", sourceType: .text)
        context.insert(project)

        let service = ProjectTimeTrackingService()
        let start = Date(timeIntervalSinceReferenceDate: 10_000)

        try service.start(project: project, in: context, now: start)
        try service.pause(
            project: project,
            in: context,
            now: start.addingTimeInterval(10 * 60)
        )
        try service.start(
            project: project,
            in: context,
            now: start.addingTimeInterval(20 * 60)
        )
        try service.finish(
            project: project,
            in: context,
            endingAt: start.addingTimeInterval(30 * 60)
        )

        XCTAssertEqual(project.timeTrackingState, .finished)
        XCTAssertEqual(project.projectTimeSessions.count, 2)
        XCTAssertEqual(
            service.totalDuration(
                for: project,
                at: start.addingTimeInterval(31 * 60)
            ),
            20 * 60
        )
        XCTAssertTrue(project.projectTimeSessions.allSatisfy { $0.endedAt != nil })
    }

    @MainActor
    func testSessionLinkedAfterPausedStateStopsAtPersistedPause() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(name: "Scarf", sourceType: .text)
        context.insert(project)
        project.timeTrackingState = .running
        let lateSessionID = UUID()
        project.activeTimeSessionID = lateSessionID

        let service = ProjectTimeTrackingService()
        let start = Date(timeIntervalSinceReferenceDate: 10_000)
        let pause = start.addingTimeInterval(30 * 60)
        try service.pause(project: project, in: context, now: pause)

        let importContext = ModelContext(container)
        let importedProject = try XCTUnwrap(importContext.fetch(FetchDescriptor<Project>()).first)
        XCTAssertEqual(importedProject.timeTrackingState, .paused)
        XCTAssertEqual(importedProject.timeSessionStops?[lateSessionID.uuidString], pause)
        let lateSession = ProjectTimeSession(id: lateSessionID, startedAt: start, project: importedProject)
        importContext.insert(lateSession)
        try importContext.save()

        XCTAssertEqual(service.totalDuration(for: importedProject, at: start.addingTimeInterval(60 * 60)), 30 * 60)
        XCTAssertEqual(service.totalDuration(for: importedProject, at: start.addingTimeInterval(120 * 60)), 30 * 60)
        XCTAssertNil(service.currentSessionDuration(for: importedProject))
        XCTAssertNil(lateSession.endedAt)
        XCTAssertEqual(service.completedEnd(for: lateSession, in: importedProject), pause)

        lateSession.endedAt = start.addingTimeInterval(25 * 60)
        XCTAssertEqual(service.totalDuration(for: importedProject, at: start.addingTimeInterval(120 * 60)), 25 * 60)
    }

    @MainActor
    func testSessionLinkedAfterResumeDoesNotRunOrGetClosedAtNextPause() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(name: "Scarf", sourceType: .text)
        context.insert(project)
        project.timeTrackingState = .running
        let lateSessionID = UUID()
        project.activeTimeSessionID = lateSessionID

        let service = ProjectTimeTrackingService()
        let start = Date(timeIntervalSinceReferenceDate: 10_000)
        try service.pause(project: project, in: context, now: start.addingTimeInterval(30 * 60))
        try service.start(project: project, in: context, now: start.addingTimeInterval(60 * 60))
        let lateSession = ProjectTimeSession(id: lateSessionID, startedAt: start, project: project)
        context.insert(lateSession)
        try context.save()

        let later = start.addingTimeInterval(70 * 60)
        XCTAssertEqual(service.currentSessionDuration(for: project, at: later), 10 * 60)
        XCTAssertEqual(service.totalDuration(for: project, at: later), 40 * 60)
        try service.pause(project: project, in: context, now: later)
        XCTAssertNil(lateSession.endedAt)
        XCTAssertEqual(service.completedEnd(for: lateSession, in: project), start.addingTimeInterval(30 * 60))
        XCTAssertEqual(service.totalDuration(for: project, at: later), 40 * 60)
    }

    @MainActor
    func testLegacyPausedSessionWithoutStopDoesNotAccumulateTime() {
        let start = Date(timeIntervalSinceReferenceDate: 10_000)
        let project = Project(name: "Scarf", sourceType: .text, timeSessions: [
            ProjectTimeSession(startedAt: start)
        ])
        project.timeTrackingState = .paused
        let service = ProjectTimeTrackingService()

        XCTAssertEqual(service.totalDuration(for: project, at: start.addingTimeInterval(60 * 60)), 0)
        XCTAssertNil(service.currentSessionDuration(for: project))
    }

    @MainActor
    func testFinishingPausedProjectKeepsRecordedSessions() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(name: "Shawl", sourceType: .text)
        context.insert(project)

        let service = ProjectTimeTrackingService()
        let start = Date(timeIntervalSinceReferenceDate: 15_000)
        let pausedAt = start.addingTimeInterval(25 * 60)

        try service.start(project: project, in: context, now: start)
        try service.pause(project: project, in: context, now: pausedAt)
        try service.finish(
            project: project,
            in: context,
            endingAt: pausedAt.addingTimeInterval(60 * 60)
        )

        XCTAssertEqual(project.timeTrackingState, .finished)
        XCTAssertEqual(project.projectTimeSessions.count, 1)
        XCTAssertEqual(project.projectTimeSessions.first?.startedAt, start)
        XCTAssertEqual(project.projectTimeSessions.first?.endedAt, pausedAt)
        XCTAssertEqual(project.timeSessionStops?.values.first, pausedAt)
    }

    @MainActor
    func testStartingAnotherProjectAutomaticallyPausesPreviousProject()
        throws
    {
        let container = try makeContainer()
        let context = ModelContext(container)
        let firstProject = Project(name: "Scarf", sourceType: .text)
        let secondProject = Project(name: "Socks", sourceType: .text)
        context.insert(firstProject)
        context.insert(secondProject)

        let service = ProjectTimeTrackingService()
        let start = Date(timeIntervalSinceReferenceDate: 20_000)

        try service.start(project: firstProject, in: context, now: start)
        try service.start(
            project: secondProject,
            in: context,
            now: start.addingTimeInterval(15 * 60)
        )

        XCTAssertEqual(firstProject.timeTrackingState, .paused)
        XCTAssertEqual(secondProject.timeTrackingState, .running)
        XCTAssertEqual(firstProject.projectTimeSessions.count, 1)
        XCTAssertEqual(
            firstProject.projectTimeSessions.first?.endedAt,
            start.addingTimeInterval(15 * 60)
        )
        XCTAssertEqual(secondProject.projectTimeSessions.filter { $0.endedAt == nil }.count, 1)
    }

    @MainActor
    func testRunningSessionDurationRestoresFromPersistedStartTime() throws {
        let container = try makeContainer()
        let firstContext = ModelContext(container)
        let project = Project(name: "Cardigan", sourceType: .text)
        firstContext.insert(project)

        let service = ProjectTimeTrackingService()
        let start = Date(timeIntervalSinceReferenceDate: 30_000)
        try service.start(project: project, in: firstContext, now: start)

        let secondContext = ModelContext(container)
        let restoredProject = try XCTUnwrap(
            try secondContext.fetch(FetchDescriptor<Project>()).first
        )
        let reopenedAt = start.addingTimeInterval(42 * 60)

        XCTAssertEqual(restoredProject.timeTrackingState, .running)
        XCTAssertEqual(
            service.currentSessionDuration(for: restoredProject, at: reopenedAt),
            42 * 60
        )
        XCTAssertEqual(
            service.totalDuration(for: restoredProject, at: reopenedAt),
            42 * 60
        )
    }

    @MainActor
    func testResetDeletesAllSessionsAndReturnsToIdle() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let project = Project(name: "Hat", sourceType: .text)
        context.insert(project)

        let service = ProjectTimeTrackingService()
        let start = Date(timeIntervalSinceReferenceDate: 40_000)
        try service.start(project: project, in: context, now: start)
        try service.pause(
            project: project,
            in: context,
            now: start.addingTimeInterval(5 * 60)
        )
        try service.reset(project: project, in: context)

        XCTAssertEqual(project.timeTrackingState, .idle)
        XCTAssertTrue(project.projectTimeSessions.isEmpty)
        XCTAssertTrue(
            try context.fetch(FetchDescriptor<ProjectTimeSession>()).isEmpty
        )
    }

    @MainActor
    func testDeletingLastSessionReturnsProjectToIdle() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let start = Date(timeIntervalSinceReferenceDate: 45_000)
        let session = ProjectTimeSession(
            startedAt: start,
            endedAt: start.addingTimeInterval(10 * 60)
        )
        let project = Project(
            name: "Cowl",
            sourceType: .text,
            timeSessions: [session]
        )
        project.timeTrackingState = .finished
        context.insert(project)
        try context.save()

        let service = ProjectTimeTrackingService()
        try service.delete(session: session, in: context)

        XCTAssertEqual(project.timeTrackingState, .idle)
        XCTAssertTrue(project.projectTimeSessions.isEmpty)
        XCTAssertTrue(
            try context.fetch(FetchDescriptor<ProjectTimeSession>()).isEmpty
        )
    }

    @MainActor
    func testEditingSessionRejectsZeroDuration() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let start = Date(timeIntervalSinceReferenceDate: 50_000)
        let end = start.addingTimeInterval(10 * 60)
        let session = ProjectTimeSession(startedAt: start, endedAt: end)
        let project = Project(
            name: "Mittens",
            sourceType: .text,
            timeSessions: [session]
        )
        context.insert(project)
        try context.save()

        let service = ProjectTimeTrackingService()
        XCTAssertThrowsError(
            try service.update(
                session: session,
                startedAt: start,
                endedAt: start,
                in: context
            )
        ) { error in
            XCTAssertEqual(
                error as? ProjectTimeTrackingError,
                .invalidSessionDuration
            )
        }

        XCTAssertEqual(session.startedAt, start)
        XCTAssertEqual(session.endedAt, end)
    }

    @MainActor
    func testEditingSessionRejectsOverlappingSessions() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let start = Date(timeIntervalSinceReferenceDate: 55_000)
        let firstSession = ProjectTimeSession(
            startedAt: start,
            endedAt: start.addingTimeInterval(10 * 60)
        )
        let secondSession = ProjectTimeSession(
            startedAt: start.addingTimeInterval(20 * 60),
            endedAt: start.addingTimeInterval(30 * 60)
        )
        let project = Project(
            name: "Socks",
            sourceType: .text,
            timeSessions: [firstSession, secondSession]
        )
        context.insert(project)
        try context.save()

        let service = ProjectTimeTrackingService()
        XCTAssertThrowsError(
            try service.update(
                session: secondSession,
                startedAt: start.addingTimeInterval(5 * 60),
                endedAt: start.addingTimeInterval(15 * 60),
                in: context
            )
        ) { error in
            XCTAssertEqual(
                error as? ProjectTimeTrackingError,
                .overlappingSessions
            )
        }

        XCTAssertEqual(secondSession.startedAt, start.addingTimeInterval(20 * 60))
        XCTAssertEqual(secondSession.endedAt, start.addingTimeInterval(30 * 60))
    }

    @MainActor
    func testDeletingProjectCascadesToTimeSessions() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let start = Date(timeIntervalSinceReferenceDate: 60_000)
        let session = ProjectTimeSession(
            startedAt: start,
            endedAt: start.addingTimeInterval(10 * 60)
        )
        let project = Project(
            name: "Blanket",
            sourceType: .text,
            timeSessions: [session]
        )
        context.insert(project)
        try context.save()

        context.delete(project)
        try context.save()

        XCTAssertTrue(
            try context.fetch(FetchDescriptor<ProjectTimeSession>()).isEmpty
        )
    }

    @MainActor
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
}
