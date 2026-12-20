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

        let runningState = ProjectTimeTrackingState.running.rawValue
        let runningProjects = try modelContext.fetch(
            FetchDescriptor<Project>(predicate: #Predicate { $0.timeTrackingStateRawValue == runningState })
        )
        for owner in runningProjects where owner.id != project.id {
            closeRunningSessions(for: owner, endingAt: now)
            owner.timeTrackingState = .paused
        }

        let session = ProjectTimeSession(startedAt: now, project: project)
        modelContext.insert(session)
        project.projectTimeSessions.append(session)
        project.activeTimeSessionID = session.id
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
            if let session = runningSession(for: project), endDate < session.startedAt {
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
        for session in project.projectTimeSessions {
            modelContext.delete(session)
        }

        project.timeTrackingState = .idle
        project.activeTimeSessionID = nil
        project.timeSessionStops = nil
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
        let intervals = try project.projectTimeSessions.compactMap { session -> TimeIntervalRange? in
            guard !deletedIDs.contains(session.id) else { return nil }

            let edit = editsByID[session.id]
            let startedAt = edit?.startedAt ?? session.startedAt
            guard let endedAt = edit?.endedAt ?? effectiveEnd(for: session, in: project, at: .distantFuture)
            else { return nil }
            guard endedAt > startedAt else {
                if edit != nil { throw ProjectTimeTrackingError.invalidSessionDuration }
                return nil
            }

            return TimeIntervalRange(id: session.id, startedAt: startedAt, endedAt: endedAt)
        }

        for interval in intervals where editsByID[interval.id] != nil {
            let overlaps = intervals.contains { other in
                other.id != interval.id
                    && interval.startedAt < other.endedAt
                    && other.startedAt < interval.endedAt
            }
            guard !overlaps else { throw ProjectTimeTrackingError.overlappingSessions }
        }

        for edit in edits {
            edit.session.startedAt = edit.startedAt
            edit.session.endedAt = edit.endedAt
        }
        for session in deletedSessions {
            modelContext.delete(session)
        }

        if project.projectTimeSessions.allSatisfy({ deletedIDs.contains($0.id) }) {
            project.timeTrackingState = .idle
            project.activeTimeSessionID = nil
            project.timeSessionStops = nil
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
        let sessions = project.projectTimeSessions.sorted { $0.startedAt < $1.startedAt }
        var duration: TimeInterval = 0
        var countedThrough = Date.distantPast
        for session in sessions {
            guard let end = effectiveEnd(for: session, in: project, at: date) else { continue }
            let start = max(session.startedAt, countedThrough)
            if end > start {
                duration += end.timeIntervalSince(start)
                countedThrough = end
            }
        }
        return duration
    }

    func currentSessionDuration(
        for project: Project,
        at date: Date = .now
    ) -> TimeInterval? {
        guard let session = runningSession(for: project) else { return nil }
        return max(date.timeIntervalSince(session.startedAt), 0)
    }

    func completedEnd(for session: ProjectTimeSession, in project: Project) -> Date? {
        if let end = session.endedAt { return end }
        // The stop may arrive before the session or its own end date.
        return project.timeSessionStops?[session.id.uuidString].map { max($0, session.startedAt) }
    }

    private func effectiveEnd(for session: ProjectTimeSession, in project: Project, at date: Date) -> Date? {
        if let end = completedEnd(for: session, in: project) {
            return session.endedAt == nil ? min(end, date) : end
        }
        return isRunning(session, for: project) ? date : nil
    }

    private func isRunning(_ session: ProjectTimeSession, for project: Project) -> Bool {
        project.timeTrackingState == .running && completedEnd(for: session, in: project) == nil
    }

    private func runningSession(for project: Project) -> ProjectTimeSession? {
        project.projectTimeSessions
            .filter { isRunning($0, for: project) }
            .min { $0.startedAt < $1.startedAt }
    }

    private func closeRunningSessions(for project: Project, endingAt endDate: Date) {
        var stops = project.timeSessionStops ?? [:]
        if let activeID = project.activeTimeSessionID, stops[activeID.uuidString] == nil {
            stops[activeID.uuidString] = endDate
        }
        for session in project.projectTimeSessions where isRunning(session, for: project) {
            let end = max(endDate, session.startedAt)
            session.endedAt = end
            stops[session.id.uuidString] = end
        }
        project.timeSessionStops = stops
        project.activeTimeSessionID = nil
    }
}

private struct TimeIntervalRange {
    let id: UUID
    let startedAt: Date
    let endedAt: Date
}
