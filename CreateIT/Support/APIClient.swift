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

    func register(name: String, email: String, password: String) async throws -> AuthResponse {
        try await send(
            "auth/register",
            method: "POST",
            body: [
                "name": name,
                "email": email,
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

    /// Resend the verification email to the signed-in user.
    func resendVerification(token: String) async throws {
        struct Message: Codable { let message: String }
        let _: Message = try await send(
            "email/verification-notification", method: "POST", token: token)
    }
}