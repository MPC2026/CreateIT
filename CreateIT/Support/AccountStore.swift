import Foundation
import SwiftUI

/// Holds the signed-in user and their API token. Persisted in UserDefaults
/// so the account survives relaunches.
@MainActor
final class AccountStore: ObservableObject {
    @Published private(set) var user: APIUser?
    @Published private(set) var token: String?
    @Published var isBusy = false
    @Published var errorMessage: String?

    private let defaults = UserDefaults.standard
    private let client: APIClient

    init(client: APIClient = APIClient()) {
        self.client = client
        token = defaults.string(forKey: "account.token")
        if let data = defaults.data(forKey: "account.user"),
           let decoded = try? JSONDecoder().decode(APIUser.self, from: data) {
            user = decoded
        }
    }

    var isSignedIn: Bool { user != nil && token != nil }

    /// True when the signed-in user's email has been confirmed.
    var isEmailVerified: Bool { user?.verified ?? false }

    /// The email awaiting a confirmation code (pending-first registration).
    @Published var pendingEmail: String?

    // MARK: - Actions

    /// Registration step 1: name + email. The API emails a 6-digit code;
    /// nothing is stored in `users` yet.
    func startRegistration(name: String, email: String) async -> Bool {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            try await client.startRegistration(name: name, email: email)
            pendingEmail = email
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Registration step 2: confirm the 6-digit code and choose the password.
    func confirmRegistration(code: String, password: String) async -> Bool {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        guard let email = pendingEmail else {
            errorMessage = "No pending registration. Start again."
            return false
        }
        do {
            let response = try await client.confirmRegistration(
                email: email, code: code, password: password)
            adopt(response)
            pendingEmail = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Resends the confirmation code to the pending email.
    func resendCode() async -> Bool {
        guard let pendingEmail else { return false }
        errorMessage = nil
        do {
            try await client.resendCode(email: pendingEmail)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func login(email: String, password: String) async -> Bool {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let response = try await client.login(email: email, password: password)
            adopt(response)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func logout() {
        if let token {
            Task {
                _ = try? await client.logout(token: token)
            }
        }
        user = nil
        token = nil
        pendingEmail = nil
        defaults.removeObject(forKey: "account.token")
        defaults.removeObject(forKey: "account.user")
    }

    /// Re-validates the stored token against /auth/me on launch.
    func refreshIfNeeded() async {
        guard isSignedIn, let token else { return }
        do {
            user = try await client.me(token: token)
            persist()
        } catch {
            // A 401 means the token went stale — sign out quietly.
            if case APIError.http(401, _) = error {
                logout()
            }
        }
    }

    // MARK: - Persistence

    private func adopt(_ response: APIClient.AuthResponse) {
        user = response.user
        token = response.token
        persist()
    }

    private func persist() {
        defaults.set(token, forKey: "account.token")
        if let user, let data = try? JSONEncoder().encode(user) {
            defaults.set(data, forKey: "account.user")
        }
    }
}