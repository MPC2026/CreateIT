import SwiftUI

/// Combined genre step: pick the selection MODE on top, then choose the
/// genre(s) below. Replaces the old separate Genre Mode + Genre steps.
struct GenreStepView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @State private var showingSelectionAlert = false

    var availableGenres: [Genre] {
        Genre.allCases
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            StepHeader(
                eyebrow: "Step 3",
                title: "Choose your genres",
                subtitle: "Pick how you want to choose genres, then select them below.")

            // MARK: Mode selection (top)

            VStack(alignment: .leading, spacing: 10) {
                Text("Selection Mode")
                    .font(.system(size: settings.scaled(13), weight: .semibold))

                CardGrid(data: GenreSelectionMode.allCases, columns: 2) { mode in
                    SelectionCard(
                        isSelected: wizard.genreMode == mode,
                        action: {
                            // Switching mode resets the genre selection.
                            if wizard.genreMode != mode {
                                wizard.selectGenreMode(mode)
                            }
                        }
                    ) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: mode.symbol)
                                    .font(.system(size: settings.scaled(22)))
                                    .foregroundStyle(.tint)
                                Spacer()
                                if wizard.genreMode == mode {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                                }
                            }
                            Text(mode.title)
                                .font(.system(size: settings.scaled(15), weight: .bold))
                            Text(mode.blurb)
                                .font(.system(size: settings.scaled(10)))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            Divider()

            // MARK: Genre selection (bottom)

            VStack(alignment: .leading, spacing: 10) {
                Text(wizard.genreMode == .primaryOnly
                     ? "Choose a primary genre"
                     : "Choose your genres")
                    .font(.system(size: settings.scaled(13), weight: .semibold))
                Text(wizard.genreMode == .primaryOnly
                     ? "Select one primary genre for your story."
                     : "Select two genres. First is Primary, second is Secondary.")
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.secondary)

                CardGrid(data: availableGenres, columns: 3) { genre in
                    SelectionCard(
                        isSelected: wizard.selectedGenres.contains(genre.title),
                        action: { toggleGenre(genre) }
                    ) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: genre.symbol)
                                    .font(.system(size: settings.scaled(22)))
                                    .foregroundStyle(.tint)
                                Spacer()
                                if let idx = wizard.selectedGenres.firstIndex(of: genre.title) {
                                    Text(idx == 0 ? "Primary" : "Secondary")
                                        .font(.system(size: settings.scaled(10), weight: .bold))
                                        .foregroundStyle(idx == 0 ? Color.accentColor : Color.secondary)
                                }
                            }
                            Text(genre.title)
                                .font(.system(size: settings.scaled(15), weight: .bold))
                            Text(genre.blurb)
                                .font(.system(size: settings.scaled(10)))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .opacity(wizard.genreMode == nil ? 0.45 : 1)
            .disabled(wizard.genreMode == nil)

            // Current selection status.
            VStack(alignment: .leading, spacing: 8) {
                Text("Current Selection:")
                    .font(.system(size: settings.scaled(13)))
                if wizard.selectedGenres.count >= 1 {
                    HStack {
                        Image(systemName: "1.circle.fill")
                            .foregroundStyle(.tint)
                        Text("Primary: \(wizard.primaryGenreTitle ?? "")")
                            .font(.system(size: settings.scaled(11)))
                    }
                }
                if wizard.selectedGenres.count >= 2 {
                    HStack {
                        Image(systemName: "2.circle.fill")
                            .foregroundStyle(.secondary)
                        Text("Secondary: \(wizard.secondaryGenreTitle ?? "")")
                            .font(.system(size: settings.scaled(11)))
                    }
                }
                if wizard.selectedGenres.isEmpty {
                    Text(wizard.genreMode == nil
                         ? "Pick a selection mode above first."
                         : "No genres selected yet.")
                        .font(.system(size: settings.scaled(11)))
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .background(Color.primary.opacity(0.1))
            .cornerRadius(8)

            // Continue button — the genre step has no footer button, so
            // without this the writer is stuck after selecting genres.
            HStack {
                Spacer()
                Button {
                    wizard.next()
                } label: {
                    Label("Continue to Plot", systemImage: "chevron.right")
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!wizard.canAdvance)
            }
        }
        .alert("Genre Selection", isPresented: $showingSelectionAlert) {
            Button("Continue") {
                if wizard.canAdvance {
                    wizard.next()
                }
            }
            if wizard.genreMode == .primarySecondary && wizard.selectedGenres.count >= 2 {
                Button("Swap & Continue") {
                    swapPrimarySecondary()
                    wizard.forceNext()
                }
            }
            Button("Change Selection", role: .cancel) { }
        } message: {
            if wizard.genreMode == .primaryOnly, let primary = wizard.primaryGenreTitle {
                Text("You've selected:\nPrimary: \(primary)")
            } else if let primary = wizard.primaryGenreTitle, let secondary = wizard.secondaryGenreTitle {
                Text("You've selected:\nPrimary: \(primary)\nSecondary: \(secondary)")
            } else {
                Text("You've selected \(wizard.selectedGenres.count) genre(s). First is Primary, second is Secondary.")
            }
        }
    }

    // MARK: - Actions

    private func toggleGenre(_ genre: Genre) {
        guard let mode = wizard.genreMode else { return }

        if mode == .primaryOnly {
            // Single genre — tap to select/replace, then confirm like the
            // Primary & Secondary flow does.
            wizard.addSelectedGenre(genre.title)
            if wizard.canAdvance {
                showingSelectionAlert = true
            }
            return
        }

        // Primary & Secondary: toggle, max 2.
        if let idx = wizard.selectedGenres.firstIndex(of: genre.title) {
            var newSelections = wizard.selectedGenres
            newSelections.remove(at: idx)
            wizard.selectedGenres = newSelections
            wizard.primaryGenreTitle = newSelections.first
            wizard.secondaryGenreTitle = newSelections.count >= 2 ? newSelections[1] : nil
        } else if wizard.selectedGenres.count < 2 {
            wizard.addSelectedGenre(genre.title)
            if wizard.selectedGenres.count == 2 {
                showingSelectionAlert = true
            }
        }
    }

    private func swapPrimarySecondary() {
        guard wizard.selectedGenres.count >= 2 else { return }
        var newSelections = wizard.selectedGenres
        let temp = newSelections[0]
        newSelections[0] = newSelections[1]
        newSelections[1] = temp
        wizard.selectedGenres = newSelections
        wizard.primaryGenreTitle = newSelections[0]
        wizard.secondaryGenreTitle = newSelections[1]
    }
}

#Preview {
    GenreStepView()
        .environmentObject(WizardState())
}