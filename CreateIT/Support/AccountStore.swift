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

    // MARK: - Actions

    func register(name: String, email: String, password: String) async -> Bool {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let response = try await client.register(name: name, email: email, password: password)
            adopt(response)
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

    /// Resends the verification email; returns true on success.
    func resendVerification() async -> Bool {
        guard let token else { return false }
        errorMessage = nil
        do {
            _ = try await client.resendVerification(token: token)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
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