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

    /// Saves the profile (contact + writing-credit details) to the API and
    /// adopts the returned user. Returns nil on success, an error message
    /// on failure.
    @discardableResult
    func saveProfile(_ updates: ProfileUpdates) async -> String? {
        guard isSignedIn, let token else { return "Not signed in." }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let updated = try await client.updateProfile(token: token, body: updates.body)
            user = updated
            persist()
            return nil
        } catch {
            return error.localizedDescription
        }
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

/// Editable profile fields — contact information + writing-credit details.
/// Empty strings are sent as null so the server clears them.
struct ProfileUpdates {
    var name: String
    var phone: String
    var address1: String
    var address2: String
    var city: String
    var state: String
    var postalCode: String
    var country: String
    var penName: String
    var website: String
    var bio: String
    var agency: String
    var credits: String
    var wgaStatus: String

    /// Builds the updates from the current user, pre-filling the form.
    init(user: APIUser?) {
        name = user?.name ?? ""
        phone = user?.phone ?? ""
        address1 = user?.address1 ?? ""
        address2 = user?.address2 ?? ""
        city = user?.city ?? ""
        state = user?.state ?? ""
        postalCode = user?.postalCode ?? ""
        country = user?.country ?? ""
        penName = user?.penName ?? ""
        website = user?.website ?? ""
        bio = user?.bio ?? ""
        agency = user?.agency ?? ""
        credits = user?.credits ?? ""
        wgaStatus = user?.wgaStatus ?? ""
    }

    var body: [String: Any] {
        func nilIfEmpty(_ s: String) -> Any {
            s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? NSNull() : s
        }
        return [
            "name": name,
            "phone": nilIfEmpty(phone),
            "address1": nilIfEmpty(address1),
            "address2": nilIfEmpty(address2),
            "city": nilIfEmpty(city),
            "state": nilIfEmpty(state),
            "postal_code": nilIfEmpty(postalCode),
            "country": nilIfEmpty(country),
            "pen_name": nilIfEmpty(penName),
            "website": nilIfEmpty(website),
            "bio": nilIfEmpty(bio),
            "agency": nilIfEmpty(agency),
            "credits": nilIfEmpty(credits),
            "wga_status": nilIfEmpty(wgaStatus),
        ]
    }
}