import Foundation
import SwiftData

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
        guard endedAt >= startedAt else { return }

        session.startedAt = startedAt
        session.endedAt = endedAt
        try modelContext.save()
    }

    func delete(
        session: ProjectTimeSession,
        in modelContext: ModelContext
    ) throws {
        let project = session.project
        let removesLastSession = project?.timeSessions.allSatisfy {
            $0.id == session.id
        } ?? false

        modelContext.delete(session)

        if removesLastSession {
            project?.timeTrackingState = .idle
        }

        try modelContext.save()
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
