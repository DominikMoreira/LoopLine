import Observation
import SwiftData
import SwiftUI

struct ProjectDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Bindable var project: Project
    @State private var viewModel = ProjectDetailViewModel()
    @State private var noteToEdit: ProjectNote?
    @State private var notePendingDeletion: ProjectNote?
    @ScaledMetric(relativeTo: .caption) private var statMinimumWidth: CGFloat = 95

    var body: some View {
        @Bindable var viewModel = viewModel

        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                mediaHeader
                titleBlock
                statsRow
                readingActions
                notesSection
                ProjectTimeSection(project: project, viewModel: viewModel)
                trackingSection
                secondaryActions
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 36)
        }
        .background(LoopLineTheme.appBackground.ignoresSafeArea())
        .navigationTitle("Project")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Edit") {
                viewModel.isShowingEditProject = true
            }
        }
        .sheet(isPresented: $viewModel.isShowingAddNote) {
            AddNoteView(currentRow: project.currentRow) { draft in
                viewModel.addNote(from: draft, to: project, in: modelContext)
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(item: $noteToEdit) { note in
            AddNoteView(note: note) { draft in
                viewModel.updateNote(note, from: draft, in: modelContext)
                noteToEdit = nil
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
        }
        .alert("Delete Note?", isPresented: deleteNoteConfirmationBinding) {
            Button("Delete Note", role: .destructive) {
                if let notePendingDeletion {
                    viewModel.deleteNote(notePendingDeletion, in: modelContext)
                }
                notePendingDeletion = nil
            }
            Button("Cancel", role: .cancel) {
                notePendingDeletion = nil
            }
        } message: {
            Text(
                "This will permanently delete this note. This cannot be undone."
            )
        }
        .alert(
            "Delete Project?",
            isPresented: $viewModel.isShowingDeleteConfirmation
        ) {
            Button("Delete Project", role: .destructive) {
                viewModel.deleteProject(project, in: modelContext)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This will permanently delete \(project.name), its notes, and its recorded time. This cannot be undone."
            )
        }
        .sheet(isPresented: $viewModel.isShowingEditProject) {
            EditProjectView(project: project)
        }
        .sheet(isPresented: $viewModel.isShowingTextImport) {
            PastedTextImportView(initialText: project.sourceText ?? "") {
                text in
                viewModel.importPastedText(
                    text,
                    into: project,
                    in: modelContext
                )
            }
        }
    }

    private var mediaHeader: some View {
        Group {
            if project.sourceType == .pdf,
                let sourceFilePath = project.sourceFilePath
            {
                if ImportedPDFStorage.fileURL(for: project) != nil {
                    NavigationLink {
                        ProjectReadingView(project: project)
                    } label: {
                        pdfPreview(storedReference: sourceFilePath)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open PDF instructions")
                    .accessibilityIdentifier("openPDFPreview")
                } else {
                    pdfPreview(storedReference: sourceFilePath)
                }
            } else if project.sourceType == .image,
                let sourceFilePath = project.sourceFilePath
            {
                if ImportedImageStorage.fileURL(for: sourceFilePath) != nil {
                    NavigationLink {
                        ProjectReadingView(project: project)
                    } label: {
                        imagePreview(storedReference: sourceFilePath)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open image instructions")
                    .accessibilityIdentifier("openImagePreview")
                } else {
                    imagePreview(storedReference: sourceFilePath)
                }
            } else {
                NavigationLink {
                    ProjectReadingView(project: project)
                } label: {
                    LoopLineSourcePlaceholder(
                        sourceType: project.sourceType,
                        label: "Cover Image"
                    )
                    .frame(height: 190)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open text instructions")
            }
        }
    }

    private func pdfPreview(storedReference: String) -> some View {
        StoredPDFPreview(storedReference: storedReference, height: 190)
            .clipShape(
                RoundedRectangle(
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
    }

    private func imagePreview(storedReference: String) -> some View {
        StoredImagePreview(storedReference: storedReference, height: 190)
            .clipShape(
                RoundedRectangle(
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
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(project.name)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(LoopLineTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)

                Spacer(minLength: 8)

                LoopLineSourceBadge(sourceType: project.sourceType)
            }

            if project.subtitleSize?.isEmpty ?? true {
                Text(viewModel.sourceMetaText(for: project))
                    .font(.subheadline)
                    .foregroundStyle(LoopLineTheme.secondaryText)
                    .lineLimit(1)
            }

            ProjectMaterialDetails(
                size: project.subtitleSize,
                needleSize: project.subtitleNeedleSize,
                yarnType: project.subtitleYarnType
            )
        }
    }

    private var statsRow: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: statMinimumWidth), spacing: 0)], spacing: 0) {
            LoopLineStatTile(
                value: project.currentRow.formatted(),
                label: "Row"
            )
            LoopLineStatTile(
                value: project.currentRound.formatted(),
                label: "Round"
            )
            LoopLineStatTile(
                value: viewModel.repeatDisplayText(for: project),
                label: "Repeat"
            )
            LoopLineStatTile(
                value: project.currentStitch.formatted(),
                label: "Stitches"
            )
            LoopLineStatTile(
                value: viewModel.progressText(for: project),
                label: "Progress"
            )
        }
        .frame(maxWidth: .infinity)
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
        .shadow(color: LoopLineTheme.shadow, radius: 14, x: 0, y: 8)
    }

    private var readingActions: some View {
        VStack(spacing: 12) {
            NavigationLink {
                ProjectReadingView(project: project)
            } label: {
                Text("Open Reading Mode")
            }
            .buttonStyle(LoopLinePrimaryButtonStyle())
            .accessibilityIdentifier("openReadingModeButton")

            if project.sourceType == .text {
                Button("Import Pasted Text") {
                    viewModel.isShowingTextImport = true
                }
                .buttonStyle(LoopLineSecondaryButtonStyle())
            }
        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            LoopLineSectionHeader(
                title: "Notes & Reminders",
                actionTitle: "+ Add"
            ) {
                viewModel.isShowingAddNote = true
            }

            if project.notes.isEmpty {
                Text(
                    "No notes yet. Add a reminder for a specific row or a general note."
                )
                .font(.body)
                .foregroundStyle(LoopLineTheme.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(
                    LoopLineTheme.surface,
                    in: RoundedRectangle(
                        cornerRadius: LoopLineTheme.cornerRadius,
                        style: .continuous
                    )
                )
                .contentShape(RoundedRectangle(cornerRadius: LoopLineTheme.cornerRadius, style: .continuous))
                .onTapGesture {
                    viewModel.isShowingAddNote = true
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("addNoteFromNotesSection")
            } else {
                VStack(spacing: 0) {
                    ForEach(project.notes) { note in
                        NoteRow(
                            note: note,
                            editAction: { noteToEdit = note },
                            deleteAction: { notePendingDeletion = note }
                        )
                        if note.id != project.notes.last?.id {
                            Divider()
                                .padding(.leading, 46)
                                .overlay(LoopLineTheme.separator)
                        }
                    }
                }
                .padding(.horizontal, 14)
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
                .contentShape(RoundedRectangle(cornerRadius: LoopLineTheme.cornerRadius, style: .continuous))
                .onTapGesture {
                    viewModel.isShowingAddNote = true
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("addNoteFromNotesSection")
            }
        }
    }

    private var deleteNoteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { notePendingDeletion != nil },
            set: { isPresented in
                if !isPresented {
                    notePendingDeletion = nil
                }
            }
        )
    }

    private var trackingSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            LoopLineSectionHeader(title: "Tracking")

            VStack(spacing: 0) {
                CounterControlRow(
                    title: "Row",
                    value: project.currentRow.formatted(),
                    detail: viewModel.rowDetailText(for: project),
                    canDecrease: project.currentRow > 0,
                    canIncrease: viewModel.canIncreaseRow(for: project),
                    resetAction: { project.resetCounter(.row, in: modelContext) },
                    decreaseAction: {
                        viewModel.decrementRow(for: project, in: modelContext)
                    },
                    increaseAction: {
                        viewModel.incrementRow(for: project, in: modelContext)
                    }
                )

                Divider()

                CounterControlRow(
                    title: "Round",
                    value: project.currentRound.formatted(),
                    detail: nil,
                    canDecrease: project.currentRound > 0,
                    canIncrease: true,
                    resetAction: { project.resetCounter(.round, in: modelContext) },
                    decreaseAction: { viewModel.decrementRound(for: project, in: modelContext) },
                    increaseAction: { viewModel.incrementRound(for: project, in: modelContext) }
                )

                Divider()

                CounterControlRow(
                    title: "Repeat",
                    value: viewModel.repeatDisplayText(for: project),
                    detail: nil,
                    canDecrease: project.repeatCurrent > 0,
                    canIncrease: viewModel.canIncreaseRepeat(for: project),
                    resetAction: { project.resetCounter(.repeatCount, in: modelContext) },
                    decreaseAction: {
                        viewModel.decrementRepeat(
                            for: project,
                            in: modelContext
                        )
                    },
                    increaseAction: {
                        viewModel.incrementRepeat(
                            for: project,
                            in: modelContext
                        )
                    }
                )

                Divider()

                CounterControlRow(
                    title: "Stitches",
                    value: project.currentStitch.formatted(),
                    detail: nil,
                    canDecrease: project.currentStitch > 0,
                    canIncrease: true,
                    resetAction: { project.resetCounter(.stitches, in: modelContext) },
                    decreaseAction: {
                        viewModel.decrementStitch(
                            for: project,
                            in: modelContext
                        )
                    },
                    increaseAction: {
                        viewModel.incrementStitch(
                            for: project,
                            in: modelContext
                        )
                    }
                )
            }
            .padding(.horizontal, 16)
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
        }
    }

    private var secondaryActions: some View {
        HStack(spacing: 16) {
            Button("Edit Project") {
                viewModel.isShowingEditProject = true
            }
            .buttonStyle(LoopLineSecondaryButtonStyle())

            Button {
                viewModel.isShowingDeleteConfirmation = true
            } label: {
                Label("Delete Project", systemImage: "trash")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(LoopLineDangerButtonStyle())
        }
    }
}

private struct ProjectMaterialDetails: View {
    let size: String?
    let needleSize: String?
    let yarnType: String?

    var body: some View {
        if size != nil || needleSize != nil || yarnType != nil {
            VStack(alignment: .leading, spacing: 4) {
                if let size, !size.isEmpty {
                    LabeledContent("Size") {
                        Text(size)
                    }
                }

                if let needleSize, !needleSize.isEmpty {
                    LabeledContent("Needle Size") {
                        Text(needleSize)
                    }
                }

                if let yarnType, !yarnType.isEmpty {
                    LabeledContent("Yarn Type") {
                        Text(yarnType)
                    }
                }
            }
            .font(.subheadline)
            .foregroundStyle(LoopLineTheme.secondaryText)
        }
    }
}

struct PastedTextImportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text: String

    let onImport: (String) -> Void

    init(initialText: String, onImport: @escaping (String) -> Void) {
        _text = State(initialValue: initialText)
        self.onImport = onImport
    }

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canImport: Bool {
        !trimmedText.isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $text)
                        .frame(minHeight: 280)
                        .padding(10)
                        .scrollContentBackground(.hidden)
                        .textInputAutocapitalization(.sentences)
                        .accessibilityLabel("Pattern Text")

                    if text.isEmpty {
                        Text("Write or paste your pattern instructions")
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .background(
                    LoopLineTheme.surface,
                    in: RoundedRectangle(
                        cornerRadius: LoopLineTheme.compactCornerRadius,
                        style: .continuous
                    )
                )
                .overlay {
                    RoundedRectangle(
                        cornerRadius: LoopLineTheme.compactCornerRadius,
                        style: .continuous
                    )
                    .stroke(LoopLineTheme.subtleStroke, lineWidth: 1)
                }

                Text("Each non-empty line becomes a tracked row.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .padding(24)
            .background(LoopLineTheme.appBackground.ignoresSafeArea())
            .navigationTitle("Pattern Text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onImport(trimmedText)
                    }
                    .disabled(!canImport)
                }
            }
        }
    }
}

private struct EditProjectView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Bindable var project: Project
    @State private var viewModel: EditProjectViewModel

    init(project: Project) {
        self.project = project
        _viewModel = State(initialValue: EditProjectViewModel(project: project))
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                LoopLineFieldLabel(text: "Project name")
                TextField("Project name", text: $viewModel.draft.name)
                    .font(.title3)
                    .textFieldStyle(.plain)
                    .padding(16)
                    .background(
                        LoopLineTheme.surface,
                        in: RoundedRectangle(
                            cornerRadius: LoopLineTheme.compactCornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay {
                        RoundedRectangle(
                            cornerRadius: LoopLineTheme.compactCornerRadius,
                            style: .continuous
                        )
                        .stroke(LoopLineTheme.subtleStroke, lineWidth: 1)
                    }

                LoopLineFieldLabel(text: "Size")
                TextField("M", text: $viewModel.draft.subtitleSize)
                    .textFieldStyle(.plain)
                    .padding(16)
                    .background(
                        LoopLineTheme.surface,
                        in: RoundedRectangle(
                            cornerRadius: LoopLineTheme.compactCornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay {
                        RoundedRectangle(
                            cornerRadius: LoopLineTheme.compactCornerRadius,
                            style: .continuous
                        )
                        .stroke(LoopLineTheme.subtleStroke, lineWidth: 1)
                    }

                LoopLineFieldLabel(text: "Needle Size")
                TextField("3mm", text: $viewModel.draft.subtitleNeedleSize)
                    .textFieldStyle(.plain)
                    .padding(16)
                    .background(
                        LoopLineTheme.surface,
                        in: RoundedRectangle(
                            cornerRadius: LoopLineTheme.compactCornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay {
                        RoundedRectangle(
                            cornerRadius: LoopLineTheme.compactCornerRadius,
                            style: .continuous
                        )
                        .stroke(LoopLineTheme.subtleStroke, lineWidth: 1)
                    }

                LoopLineFieldLabel(text: "Yarn Type")
                TextField(
                    "Mohair & Cotton",
                    text: $viewModel.draft.subtitleYarnType
                )
                .textFieldStyle(.plain)
                .padding(16)
                .background(
                    LoopLineTheme.surface,
                    in: RoundedRectangle(
                        cornerRadius: LoopLineTheme.compactCornerRadius,
                        style: .continuous
                    )
                )
                .overlay {
                    RoundedRectangle(
                        cornerRadius: LoopLineTheme.compactCornerRadius,
                        style: .continuous
                    )
                    .stroke(LoopLineTheme.subtleStroke, lineWidth: 1)
                }

                Spacer()
            }
            .padding(24)
            .background(LoopLineTheme.appBackground.ignoresSafeArea())
            .navigationTitle("Edit Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveProject()
                    }
                    .disabled(!viewModel.draft.isValid)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("Save Project") {
                    saveProject()
                }
                .buttonStyle(LoopLinePrimaryButtonStyle())
                .disabled(!viewModel.draft.isValid)
                .opacity(viewModel.draft.isValid ? 1 : 0.45)
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 12)
                .background(.regularMaterial)
            }
        }
    }

    private func saveProject() {
        viewModel.saveProject(project, in: modelContext)
        dismiss()
    }
}

struct AddNoteView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var viewModel: AddNoteViewModel

    let onSave: (NoteDraft) -> Void
    private let navigationTitle: LocalizedStringResource
    private let primaryButtonTitle: LocalizedStringResource

    init(currentRow: Int, onSave: @escaping (NoteDraft) -> Void) {
        _viewModel = State(
            initialValue: AddNoteViewModel(currentRow: currentRow)
        )
        self.onSave = onSave
        navigationTitle = "Add Note"
        primaryButtonTitle = "Save Note"
    }

    init(note: ProjectNote, onSave: @escaping (NoteDraft) -> Void) {
        _viewModel = State(initialValue: AddNoteViewModel(note: note))
        self.onSave = onSave
        navigationTitle = "Edit Note"
        primaryButtonTitle = "Save Changes"
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    Capsule()
                        .fill(LoopLineTheme.separator)
                        .frame(width: 52, height: 5)
                        .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 12) {
                        LoopLineFieldLabel(text: "Note")
                        TextField(
                            "Start decreases at the armhole.",
                            text: $viewModel.draft.text,
                            axis: .vertical
                        )
                        .lineLimit(4...7)
                        .textFieldStyle(.plain)
                        .padding(16)
                        .frame(minHeight: 116, alignment: .topLeading)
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
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(
                            "Attach to a specific row?",
                            isOn: Binding(
                                get: { viewModel.attachesToRow },
                                set: { viewModel.setAttachesToRow($0) }
                            )
                        )
                        .font(.headline)
                        .tint(LoopLineTheme.accent)

                        Text(
                            "Reminder will appear when you reach that row in reading mode."
                        )
                        .font(.caption)
                        .foregroundStyle(LoopLineTheme.secondaryText)
                    }

                    if viewModel.attachesToRow {
                        rowNumberEditor
                    }

                    previewSection
                }
                .padding(24)
                .padding(.bottom, 96)
            }
            .background(LoopLineTheme.appBackground.ignoresSafeArea())
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(navigationTitle)
                        .font(.headline)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }

                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        if horizontalSizeClass == .compact {
                            Label("Cancel", systemImage: "xmark").labelStyle(.iconOnly)
                        } else {
                            Text("Cancel")
                        }
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onSave(viewModel.draft)
                    } label: {
                        if horizontalSizeClass == .compact {
                            Label("Save", systemImage: "checkmark").labelStyle(.iconOnly)
                        } else {
                            Text("Save")
                        }
                    }
                    .disabled(!viewModel.draft.isValid)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(primaryButtonTitle) {
                    onSave(viewModel.draft)
                }
                .buttonStyle(LoopLinePrimaryButtonStyle())
                .disabled(!viewModel.draft.isValid)
                .opacity(viewModel.draft.isValid ? 1 : 0.45)
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 12)
                .background(.regularMaterial)
            }
        }
    }

    private var rowNumberEditor: some View {
        @Bindable var viewModel = viewModel

        return VStack(alignment: .leading, spacing: 12) {
            LoopLineFieldLabel(text: "Row number")

            HStack(spacing: 14) {
                TextField("Row", text: $viewModel.draft.rowNumberText)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.plain)
                    .font(.title3.monospacedDigit())
                    .padding(16)
                    .background(
                        LoopLineTheme.surface,
                        in: RoundedRectangle(
                            cornerRadius: LoopLineTheme.compactCornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay {
                        RoundedRectangle(
                            cornerRadius: LoopLineTheme.compactCornerRadius,
                            style: .continuous
                        )
                        .stroke(LoopLineTheme.subtleStroke, lineWidth: 1)
                    }

                VStack(spacing: 10) {
                    Button {
                        viewModel.adjustRow(by: 1)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(LoopLineIconButtonStyle(size: 50))

                    Button {
                        viewModel.adjustRow(by: -1)
                    } label: {
                        Image(systemName: "minus")
                    }
                    .buttonStyle(LoopLineIconButtonStyle(size: 50))
                }
            }

            Text("Example: On row 12, start decreases")
                .font(.caption)
                .foregroundStyle(LoopLineTheme.secondaryText)
        }
    }

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            LoopLineFieldLabel(text: "Preview")

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "flag.fill")
                    .foregroundStyle(LoopLineTheme.readingGuide)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 2) {
                    if let rowNumber = viewModel.draft.rowNumber {
                        Text("Row \(rowNumber)")
                            .font(.caption)
                            .foregroundStyle(LoopLineTheme.secondaryText)
                    }

                    Group {
                        if viewModel.draft.trimmedText.isEmpty {
                            Text("Your note preview will appear here.")
                        } else {
                            Text(verbatim: viewModel.draft.trimmedText)
                        }
                    }
                    .font(.body)
                    .foregroundStyle(
                        viewModel.draft.trimmedText.isEmpty
                            ? LoopLineTheme.secondaryText
                            : LoopLineTheme.primaryText
                    )
                }

                Spacer()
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
        }
    }
}

private struct NoteRow: View {
    let note: ProjectNote
    let editAction: () -> Void
    let deleteAction: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(rowBadgeText)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(LoopLineTheme.accent)
                .frame(width: 50, height: 42)
                .background(
                    LoopLineTheme.accentSoft,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )

            Text(note.text)
                .font(.body)
                .foregroundStyle(LoopLineTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            Menu {
                Button("Edit", systemImage: "pencil", action: editAction)
                Button(
                    "Delete",
                    systemImage: "trash",
                    role: .destructive,
                    action: deleteAction
                )
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Note actions")
        }
        .padding(.vertical, 14)
    }

    private var rowBadgeText: String {
        if let rowNumber = note.rowNumber {
            return String(localized: "R\(rowNumber)", comment: "Compact row number badge on a note. Use a short abbreviation for a knitting row.")
        }
        return String(localized: "Note")
    }
}

private struct CounterControlRow: View {
    let title: LocalizedStringResource
    let value: String
    let detail: String?
    let canDecrease: Bool
    let canIncrease: Bool
    let resetAction: () -> Void
    let decreaseAction: () -> Void
    let increaseAction: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LoopLineTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(LoopLineTheme.secondaryText)
                }
            }

            Spacer()

            ResettableCounterButton(isEnabled: canDecrease, decrease: decreaseAction, reset: resetAction)
                .accessibilityLabel("Decrease \(title)")
            .buttonStyle(LoopLineIconButtonStyle(size: 42))
            .disabled(!canDecrease)
            .opacity(canDecrease ? 1 : 0.38)

            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(LoopLineTheme.primaryText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(minWidth: 58)

            Button(action: increaseAction) {
                Image(systemName: "plus")
            }
            .buttonStyle(LoopLineIconButtonStyle(size: 42))
            .disabled(!canIncrease)
            .opacity(canIncrease ? 1 : 0.38)
            .accessibilityLabel("Increase \(title)")
        }
        .padding(.vertical, 12)
    }
}

#Preview {
    NavigationStack {
        ProjectDetailView(
            project: Project(
                name: "Sample Scarf",
                subtitleSize: "Beginner garter stitch",
                sourceType: .text,
                currentRow: 2,
                repeatCurrent: 0,
                repeatTotal: 4,
                rows: ["Cast on", "Knit", "Bind off"],
                notes: [
                    ProjectNote(text: "Check tension", rowNumber: 2)
                ]
            )
        )
    }
    .modelContainer(PreviewModelContainer.make())
}

#Preview("Edit Project") {
    let container = PreviewModelContainer.make()
    let project = Project(
        name: "Sample Scarf",
        subtitleSize: "Beginner garter stitch",
        sourceType: .text
    )
    container.mainContext.insert(project)

    return EditProjectView(project: project)
        .modelContainer(container)
}

#Preview("Import Text") {
    PastedTextImportView(
        initialText:
            "Cast on 24 stitches.\nKnit every row until piece measures 48 inches.\nBind off loosely.",
        onImport: { _ in }
    )
}
