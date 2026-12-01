import Foundation
import SwiftData
import SwiftUI

struct ProjectTimeSection: View {
    @Environment(\.modelContext) private var modelContext

    let project: Project
    let viewModel: ProjectDetailViewModel

    @State private var isShowingResetConfirmation = false
    @State private var isShowingFinishSheet = false
    @State private var isShowingSessionEditor = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if project.timeTrackingState == .running {
                TimelineView(.everyMinute) { context in
                    ProjectTimeCard(
                        state: project.timeTrackingState,
                        totalDuration: viewModel.totalProjectTime(
                            for: project,
                            at: context.date
                        ),
                        currentSessionDuration: viewModel.currentProjectSessionTime(
                            for: project,
                            at: context.date
                        ),
                        sessionCount: project.timeSessions.count,
                        lastSessionDuration: nil,
                        startAction: {},
                        pauseAction: {
                            viewModel.pauseProjectTime(
                                for: project,
                                in: modelContext
                            )
                        },
                        finishAction: {
                            isShowingFinishSheet = true
                        },
                        resumeAction: {},
                        editAction: {},
                        resetAction: {
                            isShowingResetConfirmation = true
                        }
                    )
                }
            } else {
                ProjectTimeCard(
                    state: project.timeTrackingState,
                    totalDuration: viewModel.totalProjectTime(for: project),
                    currentSessionDuration: nil,
                    sessionCount: project.timeSessions.count,
                    lastSessionDuration: viewModel.lastProjectTimeSession(
                        for: project
                    ).flatMap { session in
                        guard let endedAt = session.endedAt else { return nil }
                        return endedAt.timeIntervalSince(session.startedAt)
                    },
                    startAction: {
                        viewModel.startProjectTime(
                            for: project,
                            in: modelContext
                        )
                    },
                    pauseAction: {},
                    finishAction: {
                        viewModel.finishProjectTime(
                            for: project,
                            in: modelContext
                        )
                    },
                    resumeAction: {
                        viewModel.startProjectTime(
                            for: project,
                            in: modelContext
                        )
                    },
                    editAction: {
                        isShowingSessionEditor = true
                    },
                    resetAction: {
                        isShowingResetConfirmation = true
                    }
                )
            }
        }
        .alert("Reset Project Time?", isPresented: $isShowingResetConfirmation) {
            Button("Reset", role: .destructive) {
                viewModel.resetProjectTime(for: project, in: modelContext)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This will permanently delete all recorded time sessions for this project."
            )
        }
        .sheet(isPresented: $isShowingFinishSheet) {
            if let session = project.timeSessions.first(where: { $0.endedAt == nil }) {
                ProjectTimeFinishSheet(startedAt: session.startedAt) { endDate in
                    viewModel.finishProjectTime(
                        for: project,
                        endingAt: endDate,
                        in: modelContext
                    )
                }
            }
        }
        .sheet(isPresented: $isShowingSessionEditor) {
            ProjectTimeSessionEditor(
                sessions: project.timeSessions
                    .filter { $0.endedAt != nil }
                    .sorted { $0.startedAt < $1.startedAt }
            ) { session, startedAt, endedAt in
                viewModel.updateProjectTimeSession(
                    session,
                    startedAt: startedAt,
                    endedAt: endedAt,
                    in: modelContext
                )
            }
        }
    }
}

private struct ProjectTimeCard: View {
    let state: ProjectTimeTrackingState
    let totalDuration: TimeInterval
    let currentSessionDuration: TimeInterval?
    let sessionCount: Int
    let lastSessionDuration: TimeInterval?
    let startAction: () -> Void
    let pauseAction: () -> Void
    let finishAction: () -> Void
    let resumeAction: () -> Void
    let editAction: () -> Void
    let resetAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Project Time")
                    .font(.headline)
                    .foregroundStyle(LoopLineTheme.primaryText)

                Text(ProjectTimeTextFormatter.string(from: totalDuration))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(LoopLineTheme.primaryText)

                if let currentSessionDuration {
                    Text(
                        "This session \(ProjectTimeTextFormatter.string(from: currentSessionDuration))"
                    )
                    .font(.subheadline)
                    .foregroundStyle(LoopLineTheme.secondaryText)
                } else if state == .finished {
                    Text(
                        "\(sessionCount) sessions · Last session \(ProjectTimeTextFormatter.string(from: lastSessionDuration ?? 0))"
                    )
                    .font(.subheadline)
                    .foregroundStyle(LoopLineTheme.secondaryText)
                }
            }

            actionControls
        }
        .padding(16)
        .background(
            LoopLineTheme.surface,
            in: RoundedRectangle(
                cornerRadius: LoopLineTheme.cornerRadius,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: LoopLineTheme.cornerRadius,
                style: .continuous
            )
            .stroke(LoopLineTheme.subtleStroke, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var actionControls: some View {
        switch state {
        case .idle:
            Button("Start", action: startAction)
                .buttonStyle(LoopLineSecondaryButtonStyle())
        case .running:
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Button("Pause", action: pauseAction)
                        .buttonStyle(LoopLineSecondaryButtonStyle())

                    Button("Finish", action: finishAction)
                        .buttonStyle(LoopLineSecondaryButtonStyle())
                }

                VStack(spacing: 12) {
                    Button("Pause", action: pauseAction)
                        .buttonStyle(LoopLineSecondaryButtonStyle())

                    Button("Finish", action: finishAction)
                        .buttonStyle(LoopLineSecondaryButtonStyle())
                }
            }
            Menu {
                Button("Reset", role: .destructive, action: resetAction)
            } label: {
                Label("More time options", systemImage: "ellipsis.circle")
            }
            .accessibilityLabel("More time options")
        case .paused:
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Button("Resume", action: resumeAction)
                        .buttonStyle(LoopLineSecondaryButtonStyle())

                    Button("Finish", action: finishAction)
                        .buttonStyle(LoopLineSecondaryButtonStyle())
                }

                VStack(spacing: 12) {
                    Button("Resume", action: resumeAction)
                        .buttonStyle(LoopLineSecondaryButtonStyle())

                    Button("Finish", action: finishAction)
                        .buttonStyle(LoopLineSecondaryButtonStyle())
                }
            }
            Menu {
                Button("Reset", role: .destructive, action: resetAction)
            } label: {
                Label("More time options", systemImage: "ellipsis.circle")
            }
            .accessibilityLabel("More time options")
        case .finished:
            HStack(spacing: 12) {
                Button("Edit Time", action: editAction)
                    .buttonStyle(LoopLineSecondaryButtonStyle())

                Button("Reset", role: .destructive, action: resetAction)
                    .buttonStyle(LoopLineDangerButtonStyle())
            }
        }
    }
}

private struct ProjectTimeFinishSheet: View {
    @Environment(\.dismiss) private var dismiss

    let startedAt: Date
    let onFinish: (Date) -> Void

    @State private var endDate: Date

    init(startedAt: Date, onFinish: @escaping (Date) -> Void) {
        self.startedAt = startedAt
        self.onFinish = onFinish
        _endDate = State(initialValue: .now)
    }

    private var sessionDuration: TimeInterval {
        max(endDate.timeIntervalSince(startedAt), 0)
    }

    private var needsLongSessionWarning: Bool {
        sessionDuration > 24 * 60 * 60
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(
                        "End Time",
                        selection: $endDate,
                        in: startedAt...Date.now,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                }

                if needsLongSessionWarning {
                    Section {
                        Label(
                            "This session is longer than 24 hours. Check the end time before saving.",
                            systemImage: "exclamationmark.triangle"
                        )
                        .foregroundStyle(.orange)
                    }
                }
            }
            .navigationTitle("Finish Project Time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Finish") {
                        onFinish(endDate)
                        dismiss()
                    }
                }
            }
        }
    }
}

@MainActor
private struct ProjectTimeSessionEditor: View {
    @Environment(\.dismiss) private var dismiss

    let saveSession: (ProjectTimeSession, Date, Date) -> Void

    @State private var drafts: [ProjectTimeSessionDraft]

    init(
        sessions: [ProjectTimeSession],
        saveSession: @escaping (ProjectTimeSession, Date, Date) -> Void
    ) {
        self.saveSession = saveSession
        _drafts = State(
            initialValue: sessions.map(ProjectTimeSessionDraft.init(session:))
        )
    }

    private var hasValidDates: Bool {
        drafts.allSatisfy { $0.endedAt >= $0.startedAt }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach($drafts) { $draft in
                    Section("Session") {
                        DatePicker(
                            "Start Time",
                            selection: $draft.startedAt,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        DatePicker(
                            "End Time",
                            selection: $draft.endedAt,
                            displayedComponents: [.date, .hourAndMinute]
                        )

                        if draft.endedAt < draft.startedAt {
                            Label(
                                "The end time must be after the start time.",
                                systemImage: "exclamationmark.triangle"
                            )
                            .foregroundStyle(.red)
                        }
                    }
                }
            }
            .navigationTitle("Edit Project Time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        for draft in drafts {
                            saveSession(
                                draft.session,
                                draft.startedAt,
                                draft.endedAt
                            )
                        }
                        dismiss()
                    }
                    .disabled(!hasValidDates)
                }
            }
        }
    }
}

@MainActor
private struct ProjectTimeSessionDraft: Identifiable {
    let session: ProjectTimeSession
    let id: UUID
    var startedAt: Date
    var endedAt: Date

    init(session: ProjectTimeSession) {
        self.session = session
        id = session.id
        startedAt = session.startedAt
        endedAt = session.endedAt ?? session.startedAt
    }
}

private enum ProjectTimeTextFormatter {
    static func string(from duration: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.unitsStyle = .abbreviated
        formatter.zeroFormattingBehavior = [.dropLeading]

        return formatter.string(from: max(duration, 0))
            ?? String(localized: "0 min")
    }
}
