import Foundation
import SwiftData

enum ProjectTimeTrackingError: Error, Equatable, Identifiable {
    case invalidSessionDuration
    case overlappingSessions
    case persistenceFailed

    var id: Self { self }

    var title: LocalizedStringResource {
        "Could Not Save Project Time"
    }

    var message: LocalizedStringResource {
        switch self {
        case .invalidSessionDuration:
            "The end time must be after the start time."
        case .overlappingSessions:
            "Time sessions for a project cannot overlap."
        case .persistenceFailed:
            "Project time could not be saved. Please try again."
        }
    }

    static func from(_ error: Error) -> Self {
        error as? Self ?? .persistenceFailed
    }
}

struct ProjectTimeSessionEdit {
    let session: ProjectTimeSession
    let startedAt: Date
    let endedAt: Date
}

@MainActor
struct ProjectTimeTrackingService {
    func start(
        project: Project,
        in modelContext: ModelContext,
        now: Date = .now
    ) throws {
        guard project.timeTrackingState == .idle
            || project.timeTrackingState == .paused
        else {
            return
        }

        let runningSessions = try modelContext.fetch(
            FetchDescriptor<ProjectTimeSession>(
                predicate: #Predicate { $0.endedAt == nil }
            )
        )

        for session in runningSessions {
            session.endedAt = max(now, session.startedAt)

            if session.project?.id != project.id {
                session.project?.timeTrackingState = .paused
            }
        }

        let session = ProjectTimeSession(startedAt: now, project: project)
        modelContext.insert(session)
        project.timeSessions.append(session)
        project.timeTrackingState = .running

        try modelContext.save()
    }

    func pause(
        project: Project,
        in modelContext: ModelContext,
        now: Date = .now
    ) throws {
        guard project.timeTrackingState == .running else { return }

        closeRunningSessions(for: project, endingAt: now)
        project.timeTrackingState = .paused

        try modelContext.save()
    }

    func finish(
        project: Project,
        in modelContext: ModelContext,
        endingAt endDate: Date = .now
    ) throws {
        switch project.timeTrackingState {
        case .running:
            guard let session = runningSession(for: project),
                endDate >= session.startedAt
            else {
                return
            }
            closeRunningSessions(for: project, endingAt: endDate)
        case .paused:
            break
        case .idle, .finished:
            return
        }

        project.timeTrackingState = .finished
        try modelContext.save()
    }

    func reset(
        project: Project,
        in modelContext: ModelContext
    ) throws {
        for session in project.timeSessions {
            modelContext.delete(session)
        }

        project.timeTrackingState = .idle
        try modelContext.save()
    }

    func update(
        session: ProjectTimeSession,
        startedAt: Date,
        endedAt: Date,
        in modelContext: ModelContext
    ) throws {
        guard let project = session.project else {
            throw ProjectTimeTrackingError.persistenceFailed
        }

        try applyEdits(
            [
                ProjectTimeSessionEdit(
                    session: session,
                    startedAt: startedAt,
                    endedAt: endedAt
                )
            ],
            deleting: [],
            for: project,
            in: modelContext
        )
    }

    func delete(
        session: ProjectTimeSession,
        in modelContext: ModelContext
    ) throws {
        guard let project = session.project else {
            throw ProjectTimeTrackingError.persistenceFailed
        }

        try applyEdits(
            [],
            deleting: [session],
            for: project,
            in: modelContext
        )
    }

    func applyEdits(
        _ edits: [ProjectTimeSessionEdit],
        deleting deletedSessions: [ProjectTimeSession],
        for project: Project,
        in modelContext: ModelContext
    ) throws {
        guard edits.allSatisfy({ $0.session.project?.id == project.id }),
            deletedSessions.allSatisfy({ $0.project?.id == project.id })
        else {
            throw ProjectTimeTrackingError.persistenceFailed
        }

        let deletedIDs = Set(deletedSessions.map(\.id))
        let editsByID = Dictionary(
            uniqueKeysWithValues: edits.map { ($0.session.id, $0) }
        )
        let intervals = try project.timeSessions.compactMap { session -> TimeIntervalRange? in
            guard !deletedIDs.contains(session.id) else { return nil }

            let edit = editsByID[session.id]
            let startedAt = edit?.startedAt ?? session.startedAt
            let endedAt = edit?.endedAt ?? session.endedAt ?? .distantFuture
            guard endedAt > startedAt else {
                throw ProjectTimeTrackingError.invalidSessionDuration
            }

            return TimeIntervalRange(startedAt: startedAt, endedAt: endedAt)
        }

        let sortedIntervals = intervals.sorted { $0.startedAt < $1.startedAt }
        for (previous, current) in zip(sortedIntervals, sortedIntervals.dropFirst()) {
            guard current.startedAt >= previous.endedAt else {
                throw ProjectTimeTrackingError.overlappingSessions
            }
        }

        for edit in edits {
            edit.session.startedAt = edit.startedAt
            edit.session.endedAt = edit.endedAt
        }
        for session in deletedSessions {
            modelContext.delete(session)
        }

        if project.timeSessions.allSatisfy({ deletedIDs.contains($0.id) }) {
            project.timeTrackingState = .idle
        }

        do {
            try modelContext.save()
        } catch {
            throw ProjectTimeTrackingError.persistenceFailed
        }
    }

    func totalDuration(
        for project: Project,
        at date: Date = .now
    ) -> TimeInterval {
        project.timeSessions.reduce(into: 0) { duration, session in
            let endDate = session.endedAt ?? date
            duration += max(endDate.timeIntervalSince(session.startedAt), 0)
        }
    }

    func currentSessionDuration(
        for project: Project,
        at date: Date = .now
    ) -> TimeInterval? {
        guard let session = runningSession(for: project) else { return nil }
        return max(date.timeIntervalSince(session.startedAt), 0)
    }

    func lastCompletedSession(for project: Project) -> ProjectTimeSession? {
        project.timeSessions
            .filter { $0.endedAt != nil }
            .max { lhs, rhs in
                (lhs.endedAt ?? .distantPast) < (rhs.endedAt ?? .distantPast)
            }
    }

    private func runningSession(for project: Project) -> ProjectTimeSession? {
        project.timeSessions.first { $0.endedAt == nil }
    }

    private func closeRunningSessions(for project: Project, endingAt endDate: Date) {
        for session in project.timeSessions where session.endedAt == nil {
            session.endedAt = max(endDate, session.startedAt)
        }
    }
}

private struct TimeIntervalRange {
    let startedAt: Date
    let endedAt: Date
}
