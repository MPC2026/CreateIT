import Foundation

/// A user account returned by the CreateIT API. Includes contact and
/// writing-credit details (all optional — older rows have none).
struct APIUser: Codable, Equatable {
    let id: Int
    var name: String
    var email: String
    var emailVerifiedAt: String?
    var verified: Bool

    // Contact information.
    var phone: String?
    var address1: String?
    var address2: String?
    var city: String?
    var state: String?
    var postalCode: String?
    var country: String?

    // Writing-credit information.
    var penName: String?
    var website: String?
    var bio: String?
    var agency: String?
    var credits: String?
    var wgaStatus: String?

    enum CodingKeys: String, CodingKey {
        case id, name, email, verified, phone
        case address1, address2, city, state, country
        case penName = "pen_name"
        case website, bio, agency, credits
        case postalCode = "postal_code"
        case wgaStatus = "wga_status"
        case emailVerifiedAt = "email_verified_at"
    }

    /// Lenient decoder: `verified` and `email_verified_at` are optional on
    /// the wire (Laravel omits nulls in some responses). Without this, one
    /// missing key fails the whole decode and the app reports
    /// "Unexpected server response" on a perfectly good login/confirm.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        email = try c.decode(String.self, forKey: .email)
        emailVerifiedAt = try c.decodeIfPresent(String.self, forKey: .emailVerifiedAt)
        verified = try c.decodeIfPresent(Bool.self, forKey: .verified) ?? false
        phone = try c.decodeIfPresent(String.self, forKey: .phone)
        address1 = try c.decodeIfPresent(String.self, forKey: .address1)
        address2 = try c.decodeIfPresent(String.self, forKey: .address2)
        city = try c.decodeIfPresent(String.self, forKey: .city)
        state = try c.decodeIfPresent(String.self, forKey: .state)
        postalCode = try c.decodeIfPresent(String.self, forKey: .postalCode)
        country = try c.decodeIfPresent(String.self, forKey: .country)
        penName = try c.decodeIfPresent(String.self, forKey: .penName)
        website = try c.decodeIfPresent(String.self, forKey: .website)
        bio = try c.decodeIfPresent(String.self, forKey: .bio)
        agency = try c.decodeIfPresent(String.self, forKey: .agency)
        credits = try c.decodeIfPresent(String.self, forKey: .credits)
        wgaStatus = try c.decodeIfPresent(String.self, forKey: .wgaStatus)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(email, forKey: .email)
        try c.encodeIfPresent(emailVerifiedAt, forKey: .emailVerifiedAt)
        try c.encode(verified, forKey: .verified)
        try c.encodeIfPresent(phone, forKey: .phone)
        try c.encodeIfPresent(address1, forKey: .address1)
        try c.encodeIfPresent(address2, forKey: .address2)
        try c.encodeIfPresent(city, forKey: .city)
        try c.encodeIfPresent(state, forKey: .state)
        try c.encodeIfPresent(postalCode, forKey: .postalCode)
        try c.encodeIfPresent(country, forKey: .country)
        try c.encodeIfPresent(penName, forKey: .penName)
        try c.encodeIfPresent(website, forKey: .website)
        try c.encodeIfPresent(bio, forKey: .bio)
        try c.encodeIfPresent(agency, forKey: .agency)
        try c.encodeIfPresent(credits, forKey: .credits)
        try c.encodeIfPresent(wgaStatus, forKey: .wgaStatus)
    }
}

/// A project row from the API.
struct APIProject: Codable, Equatable, Identifiable {
    let id: Int
    var title: String
    var logline: String?
    var plot: String?
    var structure: String?
    var medium: String?
    var runtime: String?
    var genres: [String]?
    var updatedAt: String?
    /// Full wizard/library payload (beats, scenes, entities) as JSON.
    /// Present on `show` (single project) responses.
    var payload: [String: AnyJSON]?
    /// The owner (present on list/show responses).
    var owner: APIOwner?
    /// Collaborators on this project (present on list/show responses).
    var collaboratedBy: [APICollaborator]?

    enum CodingKeys: String, CodingKey {
        case id, title, logline, plot, structure, medium, runtime, genres, payload, owner
        case updatedAt = "updated_at"
        case collaboratedBy = "collaborated_by"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        logline = try c.decodeIfPresent(String.self, forKey: .logline)
        plot = try c.decodeIfPresent(String.self, forKey: .plot)
        structure = try c.decodeIfPresent(String.self, forKey: .structure)
        medium = try c.decodeIfPresent(String.self, forKey: .medium)
        runtime = try c.decodeIfPresent(String.self, forKey: .runtime)
        genres = try c.decodeIfPresent([String].self, forKey: .genres)
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
        payload = try c.decodeIfPresent([String: AnyJSON].self, forKey: .payload)
        owner = try c.decodeIfPresent(APIOwner.self, forKey: .owner)
        collaboratedBy = try c.decodeIfPresent([APICollaborator].self, forKey: .collaboratedBy)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(logline, forKey: .logline)
        try c.encodeIfPresent(plot, forKey: .plot)
        try c.encodeIfPresent(structure, forKey: .structure)
        try c.encodeIfPresent(medium, forKey: .medium)
        try c.encodeIfPresent(runtime, forKey: .runtime)
        try c.encodeIfPresent(genres, forKey: .genres)
        try c.encodeIfPresent(updatedAt, forKey: .updatedAt)
        try c.encodeIfPresent(payload, forKey: .payload)
        try c.encodeIfPresent(owner, forKey: .owner)
        try c.encodeIfPresent(collaboratedBy, forKey: .collaboratedBy)
    }

    /// Memberwise init (used by views that build placeholder projects).
    init(id: Int, title: String, logline: String?, plot: String?,
         structure: String?, medium: String?, runtime: String?,
         genres: [String]?, updatedAt: String?, payload: [String: AnyJSON]? = nil,
         owner: APIOwner? = nil, collaboratedBy: [APICollaborator]? = nil) {
        self.id = id
        self.title = title
        self.logline = logline
        self.plot = plot
        self.structure = structure
        self.medium = medium
        self.runtime = runtime
        self.genres = genres
        self.updatedAt = updatedAt
        self.payload = payload
        self.owner = owner
        self.collaboratedBy = collaboratedBy
    }
}

/// The owner of a project (id + name + email).
struct APIOwner: Codable, Equatable {
    let id: Int
    var name: String
    var email: String
}

/// A collaborator row (user + pivot status/role). Top-level so both
/// `APIProject` and the client methods can reference it.
struct APICollaborator: Codable, Equatable, Identifiable {
    let id: Int
    var name: String
    var email: String
    var role: String?
    var status: String?
}

extension APIClient {
    /// Back-compat alias so existing `APIClient.APICollaborator` references
    /// keep working after the type moved to top level.
    typealias APICollaborator = CreateIT.APICollaborator
}

/// Type-erased JSON value so `payload` can hold arbitrary nested JSON
/// (objects, arrays, strings, numbers, bools, null) without a full model.
enum AnyJSON: Codable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: AnyJSON])
    case array([AnyJSON])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? container.decode(Double.self) {
            self = .number(n)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let arr = try? container.decode([AnyJSON].self) {
            self = .array(arr)
        } else if let obj = try? container.decode([String: AnyJSON].self) {
            self = .object(obj)
        } else {
            self = .null
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let v): try container.encode(v)
        case .number(let v): try container.encode(v)
        case .bool(let v): try container.encode(v)
        case .object(let v): try container.encode(v)
        case .array(let v): try container.encode(v)
        case .null: try container.encodeNil()
        }
    }

    var stringValue: String? {
        if case .string(let v) = self { return v }
        return nil
    }

    var objectValue: [String: AnyJSON]? {
        if case .object(let v) = self { return v }
        return nil
    }

    var arrayValue: [AnyJSON]? {
        if case .array(let v) = self { return v }
        return nil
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

    /// Updates the signed-in user's contact + writing-credit details.
    /// Returns the full updated user.
    func updateProfile(token: String, body: [String: Any]) async throws -> APIUser {
        try await send("auth/me", method: "PUT", body: body, token: token)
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

    /// Full single-project fetch — includes the `payload` blob.
    func project(token: String, id: Int) async throws -> APIProject {
        try await send("projects/\(id)", token: token)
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

    /// All projects the signed-in user has a PENDING invitation to.
    /// Powers the "you've been invited" notice in the app.
    func invitations(token: String) async throws -> [APIProject] {
        try await send("invitations", token: token)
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

    // MARK: - Notes (server-truth, Collaboration v3)

    /// One note as stored on the server. MySQL is the single source of
    /// truth — the app refetches on open/Refresh, never merges locally.
    struct APINote: Codable, Identifiable, Equatable {
        let id: Int
        let projectID: Int
        let elementKey: String?
        let body: String
        let authorID: Int
        let authorName: String?
        let resolved: Bool
        let resolvedAt: String?
        let isUnreadForMe: Bool
        let createdAt: String?
    }

    struct APINoteList: Codable {
        let notes: [APINote]
        let unreadCount: Int
    }

    struct APINoteResponse: Codable {
        let note: APINote
    }

    func notes(token: String, projectID: Int) async throws -> APINoteList {
        try await send("projects/\(projectID)/notes", token: token)
    }

    func addNote(token: String, projectID: Int, elementKey: String?, body: String) async throws -> APINote {
        var payload: [String: Any] = ["body": body]
        if let elementKey { payload["element_key"] = elementKey }
        let response: APINoteResponse = try await send(
            "projects/\(projectID)/notes",
            method: "POST",
            body: payload,
            token: token
        )
        return response.note
    }

    func resolveNote(token: String, noteID: Int) async throws -> APINote {
        let response: APINoteResponse = try await send(
            "notes/\(noteID)/resolve",
            method: "POST",
            token: token
        )
        return response.note
    }

    func deleteNote(token: String, noteID: Int) async throws {
        struct Message: Codable { let message: String }
        let _: Message = try await send("notes/\(noteID)", method: "DELETE", token: token)
    }
}