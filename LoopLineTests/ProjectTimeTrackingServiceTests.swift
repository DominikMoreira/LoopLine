import SwiftData
import XCTest

@testable import LoopLine

final class ProjectTimeTrackingServiceTests: XCTestCase {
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
        XCTAssertEqual(project.timeSessions.count, 2)
        XCTAssertEqual(
            service.totalDuration(
                for: project,
                at: start.addingTimeInterval(31 * 60)
            ),
            20 * 60
        )
        XCTAssertTrue(project.timeSessions.allSatisfy { $0.endedAt != nil })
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
        XCTAssertEqual(project.timeSessions.count, 1)
        XCTAssertEqual(project.timeSessions.first?.startedAt, start)
        XCTAssertEqual(project.timeSessions.first?.endedAt, pausedAt)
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
        XCTAssertEqual(firstProject.timeSessions.count, 1)
        XCTAssertEqual(
            firstProject.timeSessions.first?.endedAt,
            start.addingTimeInterval(15 * 60)
        )
        XCTAssertEqual(secondProject.timeSessions.filter { $0.endedAt == nil }.count, 1)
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
        XCTAssertTrue(project.timeSessions.isEmpty)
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
        XCTAssertTrue(project.timeSessions.isEmpty)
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
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}
