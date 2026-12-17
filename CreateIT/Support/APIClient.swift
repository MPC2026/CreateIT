import Foundation

/// A user account returned by the CreateIT API.
struct APIUser: Codable, Equatable {
    let id: Int
    var name: String
    var email: String
    var emailVerifiedAt: String?
    var verified: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, email, verified
        case emailVerifiedAt = "email_verified_at"
    }
}

/// A project row from the API.
struct APIProject: Codable, Equatable {
    let id: Int
    var title: String
    var logline: String?
    var plot: String?
    var structure: String?
    var medium: String?
    var runtime: String?
    var genres: [String]?
    var updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, title, logline, plot, structure, medium, runtime, genres
        case updatedAt = "updated_at"
    }
}

/// Lightweight errors for the account layer.
enum APIError: LocalizedError {
    case badURL
    case http(Int, String)
    case decoding

    var errorDescription: String? {
        switch self {
        case .badURL:
            return "Invalid server URL."
        case .http(let code, let message):
            return message.isEmpty ? "Server error (\(code))." : message
        case .decoding:
            return "Unexpected server response."
        }
    }
}

/// Minimal client for the CreateIT Laravel API
/// (https://createit.michaelpcox.com/api).
struct APIClient {
    var baseURL: URL

    /// Exposed so views can call endpoints without threading the client.
    static let shared = APIClient()

    init(baseURL: URL = URL(string: "https://createit.nitws.com/api")!) {
        self.baseURL = baseURL
    }

    // MARK: - Requests

    private func request(
        _ path: String,
        method: String = "GET",
        body: [String: Any]? = nil,
        token: String? = nil
    ) -> URLRequest {
        var req = URLRequest(url: baseURL.appendingPathComponent(path))
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if body != nil {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let token {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        return req
    }

    /// Performs the request and decodes the JSON response into `T`.
    private func send<T: Decodable>(
        _ path: String,
        method: String = "GET",
        body: [String: Any]? = nil,
        token: String? = nil,
        as type: T.Type = T.self
    ) async throws -> T {
        let (data, response) = try await URLSession.shared.data(for: request(path, method: method, body: body, token: token))
        guard let http = response as? HTTPURLResponse else { throw APIError.decoding }

        // Laravel validation errors come back as {"message": ..., "errors": {...}}.
        if (200...299).contains(http.statusCode) {
            guard let decoded = try? JSONDecoder().decode(T.self, from: data) else {
                throw APIError.decoding
            }
            return decoded
        }

        let message: String
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            message = (json["message"] as? String) ?? ""
        } else {
            message = String(data: data.prefix(200), encoding: .utf8) ?? ""
        }
        throw APIError.http(http.statusCode, message)
    }

    // MARK: - Auth endpoints

    struct AuthResponse: Codable {
        let user: APIUser
        let token: String
        var verified: Bool?
    }

    /// Step 1: name + email only. Sends a confirmation code; nothing is
    /// stored in `users` yet.
    func startRegistration(name: String, email: String) async throws {
        struct Message: Codable { let message: String }
        let _: Message = try await send(
            "auth/register",
            method: "POST",
            body: ["name": name, "email": email]
        )
    }

    /// Step 2: confirm with the 6-digit code + choose the password.
    /// Creates the real user and returns the token.
    func confirmRegistration(email: String, code: String, password: String) async throws -> AuthResponse {
        try await send(
            "auth/register/confirm",
            method: "POST",
            body: [
                "email": email,
                "code": code,
                "password": password,
                "password_confirmation": password,
            ],
            as: AuthResponse.self
        )
    }

    func login(email: String, password: String) async throws -> AuthResponse {
        try await send(
            "auth/login",
            method: "POST",
            body: ["email": email, "password": password],
            as: AuthResponse.self
        )
    }

    func me(token: String) async throws -> APIUser {
        try await send("auth/me", token: token)
    }

    func logout(token: String) async throws {
        struct Empty: Codable {}
        let _: Empty = try await send("auth/logout", method: "POST", token: token)
    }

    /// Resend the verification code to the pending email.
    func resendCode(email: String) async throws {
        struct Message: Codable { let message: String }
        let _: Message = try await send(
            "auth/register/resend",
            method: "POST",
            body: ["email": email]
        )
    }

    // MARK: - Projects

    func projects(token: String) async throws -> [APIProject] {
        try await send("projects", token: token)
    }

    func createProject(token: String, body: [String: Any]) async throws -> APIProject {
        try await send("projects", method: "POST", body: body, token: token)
    }

    func updateProject(token: String, id: Int, body: [String: Any]) async throws -> APIProject {
        try await send("projects/\(id)", method: "PUT", body: body, token: token)
    }

    func deleteProject(token: String, id: Int) async throws {
        struct Empty: Codable {}
        let _: Empty = try await send("projects/\(id)", method: "DELETE", token: token)
    }

    // MARK: - Collaborators

    /// A collaborator row (user + pivot status/role).
    struct APICollaborator: Codable, Equatable, Identifiable {
        let id: Int
        var name: String
        var email: String
        var role: String?
        var status: String?
    }

    func collaborators(token: String, projectID: Int) async throws -> [APICollaborator] {
        try await send("projects/\(projectID)/collaborators", token: token)
    }

    /// Invite a user by email. 404 = no user with that email yet.
    func inviteCollaborator(token: String, projectID: Int, email: String, role: String = "editor") async throws -> [APICollaborator] {
        try await send(
            "projects/\(projectID)/collaborators",
            method: "POST",
            body: ["email": email, "role": role],
            token: token
        )
    }

    func removeCollaborator(token: String, projectID: Int, userID: Int) async throws {
        struct Message: Codable { let message: String }
        let _: Message = try await send(
            "projects/\(projectID)/collaborators/\(userID)",
            method: "DELETE",
            token: token
        )
    }

    func acceptInvitation(token: String, projectID: Int, userID: Int) async throws -> [APICollaborator] {
        try await send(
            "projects/\(projectID)/collaborators/\(userID)/accept",
            method: "POST",
            token: token
        )
    }

    func declineInvitation(token: String, projectID: Int, userID: Int) async throws {
        struct Message: Codable { let message: String }
        let _: Message = try await send(
            "projects/\(projectID)/collaborators/\(userID)/decline",
            method: "POST",
            token: token
        )
    }
}