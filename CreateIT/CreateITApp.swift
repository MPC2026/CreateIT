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

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(wizard)
                .environmentObject(ai)
                .environmentObject(updates)
                .environmentObject(templateLibrary)
                .environmentObject(appSettings)
                .environmentObject(account)
                .task {
                    // Re-validate the stored account token in the background.
                    await account.refreshIfNeeded()
                    // Auto-save: persist the project whenever content changes,
                    // so the writer never sees a save prompt.
                    wizard.onAutoSave = {
                        templateLibrary.saveCurrent(from: wizard)
                    }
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
