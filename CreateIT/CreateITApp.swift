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
    @StateObject private var changeTracker = ChangeTracker()
    @StateObject private var sync = ProjectSyncStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(wizard)
                .environmentObject(ai)
                .environmentObject(updates)
                .environmentObject(templateLibrary)
                .environmentObject(appSettings)
                .environmentObject(account)
                .environmentObject(changeTracker)
                .environmentObject(sync)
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
                    // Wire the change tracker into the library so every save
                    // records a change (badges, revert, lock-in).
                    templateLibrary.changeTracker = changeTracker
                    // Wire the sync store into the library + tracker. The
                    // library uses it to decide which projects are
                    // collaborated (API-linked) — only those record history.
                    sync.library = templateLibrary
                    sync.account = account
                    sync.changeTracker = changeTracker
                    sync.wizard = wizard
                    templateLibrary.syncStore = sync
                    // NO background polling — the auto-pull kept reloading
                    // the wizard mid-edit ("goes to scene page while I'm
                    // working on beats"). Sync is now MANUAL: the user
                    // presses the Refresh button to pull collaborator
                    // changes. Pushes still auto-fire on save.
                    // (sync.startPolling() — deliberately disabled.)
                    // Proactively check for updates in the background so the
                    // writer is told when a new release exists.
                    updates.startBackgroundChecks()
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
