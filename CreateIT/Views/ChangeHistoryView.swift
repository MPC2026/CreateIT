import SwiftUI

/// Shows the tracked changes for ONE project (or all projects when
/// `projectID` is nil) — local edits AND live updates pulled in from
/// collaborators — with the option to revert to any recorded snapshot,
/// lock the current state in (clears the saved change list), or just
/// clear the list.
struct ChangeHistoryView: View {
    /// When set, only this project's changes are shown and the footer
    /// actions (Clear / Lock In) apply to this project alone.
    var projectID: UUID? = nil

    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var library: TemplateLibraryStore
    @EnvironmentObject private var tracker: ChangeTracker
    @EnvironmentObject private var sync: ProjectSyncStore
    @Environment(\.dismiss) private var dismiss

    @State private var showClearConfirm = false
    @State private var showLockConfirm = false
    @State private var showResetConfirm = false
    @State private var revertCandidate: ChangeRecord?

    /// The changes shown — filtered to one project when projectID is set.
    private var visibleChanges: [ChangeRecord] {
        guard let projectID else { return tracker.changes }
        return tracker.changes(for: projectID)
    }

    /// The project title for the header, when scoped to one project.
    private var scopedTitle: String? {
        guard let projectID,
              let template = library.template(withID: projectID) else { return nil }
        return template.displayTitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            Text("Every change to your projects is recorded here — your own edits " +
                 "and live updates from collaborators. Revert to any point, or " +
                 "lock the current state in to clear the saved change list.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            if visibleChanges.isEmpty {
                Spacer()
                emptyState
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(visibleChanges) { record in
                            changeRow(record)
                        }
                    }
                }
            }

            Divider()

            footer
        }
        .padding(20)
        .frame(minWidth: 560, idealWidth: 640, minHeight: 420, idealHeight: 520)
        .confirmationDialog(
            "Clear the saved change list?",
            isPresented: $showClearConfirm,
            titleVisibility: .visible
        ) {
            Button("Clear Changes", role: .destructive) {
                if let projectID {
                    tracker.clearChanges(projectID: projectID)
                } else {
                    tracker.clearChanges()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The change list is emptied. Project content is NOT touched — " +
                 "the next save that differs will record a new change.")
        }
        .confirmationDialog(
            "Lock in the current state?",
            isPresented: $showLockConfirm,
            titleVisibility: .visible
        ) {
            Button("Lock In (SAFE)") {
                if let projectID {
                    tracker.lockIn(projectID: projectID)
                } else {
                    tracker.lockInAll()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The current content becomes the new baseline " +
                 "and the saved change list is cleared. Nothing is lost — " +
                 "only the change history.")
        }
        .confirmationDialog(
            "Revert to this version?",
            isPresented: Binding(
                get: { revertCandidate != nil },
                set: { if !$0 { revertCandidate = nil } }
            ),
            presenting: revertCandidate
        ) { record in
            Button("Revert", role: .destructive) {
                revert(to: record)
                revertCandidate = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: { record in
            Text("\"\(record.projectTitle)\" goes back to the state recorded " +
                 "\(record.date.formatted(date: .abbreviated, time: .shortened)). " +
                 "The current content is saved as a new change first, so you " +
                 "can revert back if needed.")
        }
        .confirmationDialog(
            "Reset to the original?",
            isPresented: $showResetConfirm,
            titleVisibility: .visible
        ) {
            Button("Reset (start over)", role: .destructive) {
                resetToOriginal()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The project goes back to its ORIGINAL state: the baseline " +
                 "snapshot, all change records, collaborator declines, and " +
                 "the item history archive are cleared. This is a true " +
                 "start-over — the pending change list will not come back.")
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Image(systemName: "clock.arrow.circlepath")
                .font(.title2)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("Change History")
                    .font(.title2.weight(.bold))
                if let scopedTitle {
                    Text(scopedTitle)
                        .font(.system(size: settings.scaled(11)))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if !visibleChanges.isEmpty {
                Text("\(visibleChanges.count) pending")
                    .font(.system(size: settings.scaled(10), weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.orange.opacity(0.18)))
                    .foregroundStyle(.orange)
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: settings.scaled(28)))
                .foregroundStyle(.secondary)
            Text("No pending changes")
                .font(.system(size: settings.scaled(13), weight: .semibold))
            Text("Everything is locked in. New edits or collaborator updates " +
                 "will appear here automatically.")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Rows

    /// The snapshot this record was recorded FROM — the next-older record
    /// for the same project, or the tracker baseline when there is none.
    private func previousSnapshot(for record: ChangeRecord) -> SavedTemplate? {
        let older = tracker.changes(for: record.projectID)
            .filter { $0.date < record.date }
            .sorted { $0.date > $1.date }
        return older.first?.snapshot
    }

    private func changeRow(_ record: ChangeRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: record.kind == .created ? "sparkles" : "pencil.circle.fill")
                    .font(.system(size: settings.scaled(14)))
                    .foregroundStyle(record.kind == .created ? .green : .orange)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(record.projectTitle)
                            .font(.system(size: settings.scaled(13), weight: .semibold))
                        if record.source == .collaborator {
                            Text("COLLABORATOR")
                                .font(.system(size: settings.scaled(8), weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(Color.purple.opacity(0.18)))
                                .foregroundStyle(.purple)
                        }
                    }
                    Text(record.summary)
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                    Text(record.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.system(size: settings.scaled(9)))
                        .foregroundStyle(.tertiary)
                }

                Spacer(minLength: 0)

                Button {
                    revertCandidate = record
                } label: {
                    Label("Revert", systemImage: "arrow.uturn.backward")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Go back to this version")
            }

            // Show WHAT changed inside this record — the specific scenes,
            // beats, and fields that differ from the previous snapshot.
            ChangeDetailList(record: record, previous: previousSnapshot(for: record))
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)))
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 10) {
            Text("\(visibleChanges.count) saved change\(visibleChanges.count == 1 ? "" : "s")")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)

            Spacer()

            Button("Clear Changes") {
                showClearConfirm = true
            }
            .buttonStyle(.bordered)
            .disabled(visibleChanges.isEmpty)

            Button {
                showLockConfirm = true
            } label: {
                Label("Lock In", systemImage: "lock.fill")
            }
            .buttonStyle(.borderedProminent)
            .disabled(visibleChanges.isEmpty)
            .help("Lock the current state in — clears the saved change list (SAFE)")

            Button(role: .destructive) {
                showResetConfirm = true
            } label: {
                Label("Reset", systemImage: "arrow.counterclockwise.circle")
            }
            .buttonStyle(.bordered)
            .help("Reset to the ORIGINAL state — clears all changes, declines, and history. True start-over.")

            Button("Done") { dismiss() }
                .buttonStyle(.bordered)
        }
    }

    // MARK: - Actions

    /// TRUE start-over: restores the project to its ORIGINAL baseline
    /// state and wipes everything accumulated on top of it — change
    /// records, collaborator declines, and the item history archive.
    /// Unlike "Clear Changes" (which only empties the list and lets the
    /// next differing save re-record), the baseline itself becomes the
    /// single source of truth again.
    private func resetToOriginal() {
        let ids = projectID.map { [$0] } ?? visibleChanges.map(\.projectID)
        for id in ids {
            // 1. Restore the baseline snapshot into the library.
            if let baseline = tracker.baselines[id] {
                library.replaceTemplate(baseline)
                if library.selectedTemplateID == id {
                    library.open(baseline, into: wizard)
                }
            }
            // 2. Wipe the change records for this project.
            tracker.clearChanges(projectID: id)
            // 3. Wipe collaborator declines + item history for the linked
            //    remote project.
            if let remoteID = sync.remoteID(for: id) {
                sync.wipeCollabState(remoteID: remoteID)
            }
            // 4. Re-anchor the baseline to the CURRENT content so the next
            //    save doesn't re-record everything. Without this, the
            //    baseline still held the pre-reset state and every save
            //    diffed against it — "all the previous changes came back".
            if let current = library.template(withID: id) {
                tracker.reanchorBaseline(id, to: current)
            }
            // 5. Push the reset content UP so the OTHER user's next poll
            //    sees it. Without this, user B kept seeing all the
            //    previous changes in the bell/diff view because the server
            //    still held user A's pre-reset payload.
            Task {
                await sync.pushResetState(localID: id)
                // 6. Re-anchor the last-seen hash to the pushed content so
                //    the NEXT poll doesn't re-flag it as a collaborator
                //    change — that re-flag was what lit the bell back up
                //    after Reset/Clear.
                sync.reanchorLastSeenHash(localID: id)
            }
        }
        dismiss()
    }

    /// Reverts a project to a recorded snapshot. The CURRENT content is
    /// saved as a new change first so the revert itself can be undone.
    private func revert(to record: ChangeRecord) {
        // Snapshot the current state as a change before overwriting it.
        if let index = library.templates.firstIndex(where: { $0.id == record.projectID }) {
            let current = library.templates[index]
            library.changeTracker?.recordChange(for: current, source: .local)
        }

        // Apply the recorded snapshot back into the library.
        library.replaceTemplate(record.snapshot)

        // If it's the open project, load it into the wizard.
        if library.selectedTemplateID == record.projectID {
            library.open(record.snapshot, into: wizard)
        }
    }
}

// MARK: - Change detail list

/// Expands ONE change record into the specific items that changed versus
/// the previous snapshot: fields (title/logline/plot), individual beats,
/// and individual scenes — each shown old (red strikethrough) vs new
/// (green) so the writer can SEE what the change actually contains.
struct ChangeDetailList: View {
    @EnvironmentObject private var settings: AppSettings
    let record: ChangeRecord
    let previous: SavedTemplate?

    private struct DetailRow: Identifiable {
        let id = UUID()
        let label: String
        let oldText: String
        let newText: String
    }

    private var rows: [DetailRow] {
        guard let previous else {
            // First record for this project — everything is "new".
            return [DetailRow(label: "Project created",
                              oldText: "",
                              newText: "\(record.snapshot.scenes.count) scenes, "
                                   + "\(record.snapshot.beatCount) beats written")]
        }
        var result: [DetailRow] = []
        let now = record.snapshot

        if previous.projectTitle != now.projectTitle {
            result.append(DetailRow(label: "Title", oldText: previous.projectTitle, newText: now.projectTitle))
        }
        if previous.logline != now.logline {
            result.append(DetailRow(label: "Logline", oldText: previous.logline, newText: now.logline))
        }
        if previous.plot != now.plot {
            result.append(DetailRow(label: "Plot", oldText: previous.plot, newText: now.plot))
        }

        // Beats (entries) — per beat key.
        for key in Set(previous.entries.keys).union(now.entries.keys).sorted() {
            let oldText = previous.entries[key] ?? ""
            let newText = now.entries[key] ?? ""
            if oldText != newText {
                result.append(DetailRow(label: "Beat: \(key)", oldText: oldText, newText: newText))
            }
        }

        // Scenes — per scene id.
        let prevScenes = Dictionary(uniqueKeysWithValues: previous.scenes.map { ($0.id, $0) })
        let nowScenes = Dictionary(uniqueKeysWithValues: now.scenes.map { ($0.id, $0) })
        for id in Set(prevScenes.keys).union(nowScenes.keys) {
            let oldScene = prevScenes[id]
            let newScene = nowScenes[id]
            let oldText = oldScene.map { "\($0.title)\n\($0.summary)" } ?? ""
            let newText = newScene.map { "\($0.title)\n\($0.summary)" } ?? ""
            if oldText != newText {
                let label = newScene?.title ?? oldScene?.title ?? "Scene"
                result.append(DetailRow(label: "Scene: \(label)", oldText: oldText, newText: newText))
            }
        }

        return result
    }

    var body: some View {
        if rows.isEmpty {
            Text("No item-level differences recorded.")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.tertiary)
                .padding(.leading, 24)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.label)
                            .font(.system(size: settings.scaled(9), weight: .bold))
                            .foregroundStyle(.secondary)
                        if !row.oldText.isEmpty {
                            Text(row.oldText)
                                .font(.system(size: settings.scaled(10)))
                                .strikethrough(color: .red)
                                .foregroundStyle(.red.opacity(0.8))
                                .lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text(row.newText.isEmpty ? "(removed)" : row.newText)
                            .font(.system(size: settings.scaled(10)))
                            .foregroundStyle(.green)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6)))
                }
            }
            .padding(.leading, 24)
        }
    }
}