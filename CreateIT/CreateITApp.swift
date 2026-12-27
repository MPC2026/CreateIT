import SwiftUI
import AppKit

@main
struct CreateITApp: App {
    @StateObject private var wizard = WizardState()
    @StateObject private var ai = AIAssistant()
    @StateObject private var updates = GitHubUpdateService()
    @StateObject private var templateLibrary = TemplateLibraryStore()
    @StateObject private var appSettings = AppSettings()
    @StateObject private var account = AccountStore()
    @StateObject private var sync = ProjectSyncStore()
    @StateObject private var notes = ProjectNotesStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(wizard)
                .environmentObject(ai)
                .environmentObject(updates)
                .environmentObject(templateLibrary)
                .environmentObject(appSettings)
                .environmentObject(account)
                .environmentObject(sync)
                .environmentObject(notes)
                // Light by default; the Settings → Appearance night-mode
                // toggle switches the ENTIRE app to dark.
                .preferredColorScheme(appSettings.nightMode ? .dark : .light)
                .task {
                    // Re-validate the stored account token in the background.
                    await account.refreshIfNeeded()
                    // Auto-save: persist the project whenever content changes,
                    // so the writer never sees a save prompt.
                    wizard.onAutoSave = {
                        templateLibrary.saveCurrent(from: wizard)
                    }
                    // Wire the sync store into the library. The library
                    // uses it to decide which projects are collaborated
                    // (API-linked) — only those auto-push.
                    sync.library = templateLibrary
                    sync.account = account
                    sync.wizard = wizard
                    templateLibrary.syncStore = sync
                    // Wire the server-truth notes store.
                    notes.sync = sync
                    notes.library = templateLibrary
                    notes.account = account
                    // QUIET background check (60s): fetches ONLY the remote
                    // project list (id + updated_at — no payloads) and flips
                    // the orange dot on the header Refresh button when a
                    // collaborator's save is newer than what we've accepted.
                    // It NEVER downloads or applies content — pressing
                    // Refresh is the only way content changes. This replaces
                    // the old auto-pull, which reloaded the wizard mid-edit
                    // and was killed in b103.
                    Task { await sync.checkForUpdates() }
                    sync.startPolling(interval: 60)
                    // NO background update checks — the update announcement
                    // banners were causing major problems. Release notes
                    // remain available on demand via the Updates icon.
                }
        }
        .defaultSize(width: 860, height: 620)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Script") { templateLibrary.startNewDraft(with: wizard) }
                    .keyboardShortcut("n", modifiers: [.command])
            }
        }
    }
}

/// AppDelegate to intercept window close events.
class AppDelegate: NSObject, NSApplicationDelegate {
    var onWindowClose: (() -> Bool)?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let handler = onWindowClose, !handler() {
            return .terminateCancel
        }
        return .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}
