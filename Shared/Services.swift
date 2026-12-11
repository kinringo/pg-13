// Services.swift — Shared (macOS + iOS)

import Foundation
import Combine

// MARK: - Networking

enum Net {
    /// One place where transport failures become a sentence a person can act on.
    ///
    /// A paused Supabase project has its subdomain withdrawn from DNS, so every
    /// call fails with `URLError.cannotFindHost` before it reaches any of our
    /// error handling. Left raw, that surfaces as "A server with the specified
    /// hostname could not be found", which reads as the button being broken
    /// rather than the backend being asleep.
    ///
    /// Supabase calls only. The Anthropic endpoint stays on plain URLSession,
    /// because "the project is paused" is the wrong thing to say about it.
    static func supabase(_ req: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await URLSession.shared.data(for: req)
        } catch let error as URLError {
            switch error.code {
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
                 .notConnectedToInternet, .networkConnectionLost, .timedOut:
                throw ServiceError.backendUnreachable
            default:
                throw error
            }
        }
    }
}

// MARK: - ClaudeService

class ClaudeService {
    static let shared = ClaudeService()
    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    func getAPIKey() -> String? {
        if let envKey = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"], !envKey.isEmpty {
            return envKey
        }
        return KeychainHelper.load(key: "anthropic_api_key")
    }

    func generate(systemPrompt: String, userMessage: String,
                  maxTokens: Int = 512) async throws -> String {
        guard let apiKey = getAPIKey() else { throw ServiceError.noAPIKey }

        let body = AnthropicRequest(
            model: "claude-sonnet-5",
            max_tokens: maxTokens,
            system: systemPrompt,
            messages: [AnthropicMessage(role: "user", content: userMessage)],
            thinking: ThinkingConfig(type: "disabled")   // fast path; no thinking blocks in response
        )

        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json",  forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey,              forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01",        forHTTPHeaderField: "anthropic-version")
        req.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            let msg = (try? JSONDecoder().decode(AnthropicErrorResponse.self, from: data))?.error.message
                   ?? "Request rejected."
            throw ServiceError.httpError(http.statusCode, msg)
        }
        let decoded: AnthropicResponse
        do {
            decoded = try JSONDecoder().decode(AnthropicResponse.self, from: data)
        } catch {
            throw ServiceError.decodingError(error)
        }
        // Hit the max_tokens cap: the text stops mid-sentence, and would be
        // shown, saved and exported as if it were whole.
        if decoded.stop_reason == "max_tokens" { throw ServiceError.truncated }
        // A 200 with no text block (refusal, or a stop before any text was emitted)
        // would otherwise leave the UI sitting on an unchanged, empty result.
        let text = decoded.outputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ServiceError.emptyResponse }
        return text
    }

    /// A 2 to 5 word title for the Saved list. Returns nil on any failure so a
    /// missing title never blocks a save; the list then shows the goal.
    func suggestTitle(goal: String, prompt: String) async -> String? {
        let system = "You name saved prompts. Reply with a title of 2 to 5 words that says what the prompt is for. Title only: no quotes, no punctuation at the end, no em dashes."
        let message = "Goal: \(goal.capped(500))\n\nPrompt:\n\(prompt.capped(2000))"
        guard let raw = try? await generate(systemPrompt: system, userMessage: message, maxTokens: 30)
        else { return nil }
        let title = raw.split(separator: "\n").first.map(String.init)?
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’.").union(.whitespaces)) ?? ""
        guard !title.isEmpty, title.count <= 60 else { return nil }
        return title
    }
}

// MARK: - Supabase configuration

enum SupabaseConfig {
    /// From Supabase → Project Settings → API. The publishable key is meant to
    /// ship in the client: it grants nothing on its own. Every row is gated by
    /// row-level security on `auth.uid()`, and requests carry a per-user JWT.
    /// See the README for the table and policy this depends on.
    static let url = "https://kxkpewnebbftderbizph.supabase.co"
    static let anonKey = "sb_publishable_SVoScLJoPc7fzGSdfyh3Iw_0KolcA_7" // gitleaks:allow (public publishable key, see above)
    static var isConfigured: Bool { !url.isEmpty && !anonKey.isEmpty }
}

// MARK: - AuthService (Supabase Auth, session in Keychain)

struct AuthSession: Codable {
    let access_token: String
    let refresh_token: String
    let expires_at: TimeInterval   // unix seconds, minus a safety margin
    let email: String
}

@MainActor
class AuthService: ObservableObject {
    static let shared = AuthService()

    @Published private(set) var session: AuthSession?
    var isSignedIn: Bool { session != nil }
    var email: String? { session?.email }

    private init() {
        if let json = KeychainHelper.load(key: "supabase_session"),
           let data = json.data(using: .utf8) {
            session = try? JSONDecoder().decode(AuthSession.self, from: data)
        }
    }

    private func persist(_ s: AuthSession?) {
        session = s
        if let s, let data = try? JSONEncoder().encode(s),
           let json = String(data: data, encoding: .utf8) {
            KeychainHelper.save(json, key: "supabase_session")
        } else {
            KeychainHelper.delete(key: "supabase_session")
        }
    }

    private struct TokenResponse: Codable {
        let access_token: String
        let refresh_token: String
        let expires_in: Int
        struct User: Codable { let email: String? }
        let user: User?
    }

    private func authRequest(path: String, body: [String: String]) async throws -> TokenResponse {
        let data = try await authRequestData(path: path, body: body)
        return try JSONDecoder().decode(TokenResponse.self, from: data)
    }

    /// The raw call. Sign-up needs the body before it is decoded, because a
    /// successful sign-up does not always carry tokens.
    private func authRequestData(path: String, body: [String: String]) async throws -> Data {
        guard SupabaseConfig.isConfigured else { throw ServiceError.notConfigured }
        var req = URLRequest(url: URL(string: "\(SupabaseConfig.url)/auth/v1/\(path)")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        req.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await Net.supabase(req)
        if let http = response as? HTTPURLResponse, http.statusCode >= 300 {
            struct AuthError: Codable {
                let msg: String?; let error_description: String?; let message: String?
                let error_code: String?
            }
            let e = try? JSONDecoder().decode(AuthError.self, from: data)
            if e?.error_code == "email_not_confirmed" { throw ServiceError.emailNotConfirmed }
            // Supabase uses otp_expired for wrong codes as well as old ones.
            if e?.error_code == "otp_expired" { throw ServiceError.codeInvalid }
            throw ServiceError.httpError(http.statusCode,
                e?.msg ?? e?.error_description ?? e?.message ?? "Authentication failed")
        }
        return data
    }

    private func makeSession(_ t: TokenResponse, fallbackEmail: String) -> AuthSession {
        AuthSession(access_token: t.access_token,
                    refresh_token: t.refresh_token,
                    expires_at: Date().timeIntervalSince1970 + Double(t.expires_in) - 60,
                    email: t.user?.email ?? fallbackEmail)
    }

    func signIn(email: String, password: String) async throws {
        let t = try await authRequest(path: "token?grant_type=password",
                                      body: ["email": email, "password": password])
        persist(makeSession(t, fallbackEmail: email))
        await CloudHistoryStore.shared.migrateLocalIfNeeded()
    }

    func signUp(email: String, password: String) async throws {
        let data = try await authRequestData(path: "signup",
                                             body: ["email": email, "password": password])
        // With email confirmation enabled (the default on a new Supabase
        // project) /signup returns 200 with a user object and no tokens. That
        // is a successful sign-up, not a failure, but there is no session to
        // keep and signing in now would fail with "Invalid login credentials".
        guard let t = try? JSONDecoder().decode(TokenResponse.self, from: data) else {
            // An email that is already registered gets the same 200, so the
            // response cannot be used to probe for accounts. The tell is an
            // empty `identities` list. Saying "Account created" there sent
            // people to wait for an email that was never coming.
            struct SignUpUser: Codable { struct Identity: Codable {}; let identities: [Identity]? }
            if let u = try? JSONDecoder().decode(SignUpUser.self, from: data),
               u.identities?.isEmpty == true {
                throw ServiceError.accountAlreadyExists
            }
            throw ServiceError.emailConfirmationRequired
        }
        persist(makeSession(t, fallbackEmail: email))
        await CloudHistoryStore.shared.migrateLocalIfNeeded()
    }

    /// Confirms a new account with the 8-digit code from the sign-up email
    /// (the "Confirm signup" template sends {{ .Token }}), then signs in.
    func verifySignUpCode(email: String, code: String) async throws {
        let t = try await authRequest(path: "verify",
                                      body: ["type": "email", "email": email, "token": code])
        persist(makeSession(t, fallbackEmail: email))
        await CloudHistoryStore.shared.migrateLocalIfNeeded()
    }

    /// Sends a new sign-up code. Supabase rate-limits this (about once a minute)
    /// and answers 429 with a message that says how long to wait.
    func resendSignUpCode(email: String) async throws {
        _ = try await authRequestData(path: "resend", body: ["type": "signup", "email": email])
    }

    /// Emails an 8-digit password reset code (the "Reset Password" template
    /// sends {{ .Token }}). Supabase answers 200 even for unknown emails.
    func sendPasswordResetCode(email: String) async throws {
        pendingRecovery = nil   // a new code means a new recovery
        _ = try await authRequestData(path: "recover", body: ["email": email])
    }

    /// A recovery session from a reset code that verified but whose new
    /// password was then rejected. `/verify` uses the code up, so without this
    /// a retry with a better password failed on the spent code. Memory only.
    private var pendingRecovery: AuthSession?

    /// Checks the reset code, saves the new password, then signs in. The
    /// session is kept only once the password is saved, so a rejected password
    /// does not leave the person signed in with the old one.
    func resetPassword(email: String, code: String, newPassword: String) async throws {
        let recovery: AuthSession
        if let p = pendingRecovery, p.email.caseInsensitiveCompare(email) == .orderedSame,
           Date().timeIntervalSince1970 < p.expires_at {
            recovery = p
        } else {
            pendingRecovery = nil
            let t = try await authRequest(path: "verify",
                                          body: ["type": "recovery", "email": email, "token": code])
            recovery = makeSession(t, fallbackEmail: email)
        }
        do {
            try await putUser(token: recovery.access_token, body: ["password": newPassword])
        } catch {
            // A 401 means the recovery session itself is dead: start over.
            if case ServiceError.httpError(401, _) = error { pendingRecovery = nil }
            else { pendingRecovery = recovery }
            throw error
        }
        pendingRecovery = nil
        persist(recovery)
        await CloudHistoryStore.shared.migrateLocalIfNeeded()
    }

    func signOut() { persist(nil) }

    /// What `updateUser` changed. A new email waits on the confirmation link
    /// Supabase sends, so it is not live until that link is clicked.
    enum AccountChange { case password, emailPending, both }

    /// Changes the signed-in user's email and/or password (PUT /auth/v1/user).
    func updateUser(email newEmail: String?, password newPassword: String?) async throws -> AccountChange {
        guard SupabaseConfig.isConfigured else { throw ServiceError.notConfigured }
        let token = try await validAccessToken()
        var body: [String: String] = [:]
        if let newEmail { body["email"] = newEmail }
        if let newPassword { body["password"] = newPassword }
        try await putUser(token: token, body: body)
        switch (newEmail != nil, newPassword != nil) {
        case (true, true):  return .both
        case (true, false): return .emailPending
        default:            return .password
        }
    }

    /// PUT /auth/v1/user with the given access token.
    private func putUser(token: String, body: [String: String]) async throws {
        var req = URLRequest(url: URL(string: "\(SupabaseConfig.url)/auth/v1/user")!)
        req.httpMethod = "PUT"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await Net.supabase(req)
        if let http = response as? HTTPURLResponse, http.statusCode >= 300 {
            struct AuthError: Codable { let msg: String?; let message: String?; let error_description: String? }
            let e = try? JSONDecoder().decode(AuthError.self, from: data)
            throw ServiceError.httpError(http.statusCode,
                e?.msg ?? e?.message ?? e?.error_description ?? "Update failed")
        }
    }

    /// The single in-flight refresh, if one is running. Supabase rotates refresh
    /// tokens on use, so two concurrent refreshes would invalidate each other and
    /// silently sign the user out. Callers share one Task instead.
    private var refreshTask: Task<String, Error>?

    /// Returns a live access token, refreshing via the stored refresh token if expired.
    func validAccessToken() async throws -> String {
        guard let s = session else { throw ServiceError.notSignedIn }
        if Date().timeIntervalSince1970 < s.expires_at { return s.access_token }

        if let existing = refreshTask { return try await existing.value }

        let task = Task<String, Error> { [weak self] in
            guard let self else { throw ServiceError.notSignedIn }
            do {
                let t = try await self.authRequest(path: "token?grant_type=refresh_token",
                                                   body: ["refresh_token": s.refresh_token])
                let renewed = self.makeSession(t, fallbackEmail: s.email)
                self.persist(renewed)
                return renewed.access_token
            } catch {
                // Refresh token rejected → session is dead; force a fresh sign-in.
                // A 5xx or a 429 is the server having a bad moment, not a dead
                // token, so the session is kept and the next call tries again.
                if case ServiceError.httpError(let code, _) = error,
                   (400..<500).contains(code), code != 429 {
                    self.persist(nil)
                }
                throw error
            }
        }
        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }
}

// MARK: - CloudHistoryStore (Supabase + RLS, per-user rows)

class CloudHistoryStore {
    static let shared = CloudHistoryStore()
    private let table = "prompt_history"

    private func makeRequest(queryItems: [URLQueryItem], method: String,
                             body: Data? = nil, prefer: String? = nil) async throws -> URLRequest {
        guard SupabaseConfig.isConfigured else { throw ServiceError.notConfigured }
        let token = try await AuthService.shared.validAccessToken()
        var comps = URLComponents(string: "\(SupabaseConfig.url)/rest/v1/\(table)")!
        if !queryItems.isEmpty {
            // URLComponents leaves & + = unescaped in values; encode them so a folder
            // name like "Q&A" stays one value.
            var allowed = CharacterSet.urlQueryAllowed
            allowed.remove(charactersIn: "&+=#")
            comps.percentEncodedQueryItems = queryItems.map {
                URLQueryItem(name: $0.name,
                             value: $0.value?.addingPercentEncoding(withAllowedCharacters: allowed))
            }
        }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.setValue("application/json",     forHTTPHeaderField: "Content-Type")
        req.setValue("application/json",     forHTTPHeaderField: "Accept")
        req.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)",      forHTTPHeaderField: "Authorization")
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        req.httpBody = body
        return req
    }

    /// A plain `eq.` filter takes everything after the dot as the value, so commas
    /// and dots in a folder name are safe. Wrapping the value in double quotes is
    /// NOT: PostgREST keeps the quotes, so `eq."School"` matched nothing and
    /// `eq."<uuid>"` failed as invalid uuid syntax.
    private func eq(_ value: String) -> String { "eq.\(value)" }

    private func run(_ req: URLRequest, _ action: String) async throws -> Data {
        let (data, response) = try await Net.supabase(req)
        if let http = response as? HTTPURLResponse, http.statusCode >= 300 {
            // PostgREST returns a structured error. Surface only its message, never
            // the raw body, which can echo row contents back into the UI.
            struct RESTError: Codable { let message: String? }
            let detail = (try? JSONDecoder().decode(RESTError.self, from: data))?.message
            throw ServiceError.httpError(http.statusCode, "\(action) failed. \(detail ?? "")")
        }
        return data
    }

    private func fetchRecords(_ queryItems: [URLQueryItem], _ action: String) async throws -> [PromptRecord] {
        let req = try await makeRequest(queryItems: queryItems, method: "GET")
        let data = try await run(req, action)
        do { return try JSONDecoder().decode([PromptRecord].self, from: data) }
        catch { throw ServiceError.decodingError(error) }
    }

    func fetchHistory() async throws -> [PromptRecord] {
        try await fetchRecords([
            URLQueryItem(name: "order", value: "created_at.desc"),
            URLQueryItem(name: "limit", value: "50"),
        ], "Load history")
    }

    /// Every saved record, newest first, for Export All. `fetchHistory` stops at
    /// 50, and Supabase caps a single request at 1,000 rows, so this pages.
    func fetchAllHistory() async throws -> [PromptRecord] {
        let page = 1000
        var all: [PromptRecord] = []
        while true {
            let rows = try await fetchRecords([
                URLQueryItem(name: "order", value: "created_at.desc,id"),
                URLQueryItem(name: "limit", value: String(page)),
                URLQueryItem(name: "offset", value: String(all.count)),
            ], "Load history")
            all += rows
            if rows.count < page { return all }
        }
    }

    func fetchFolder(_ folder: String) async throws -> [PromptRecord] {
        try await fetchRecords([
            URLQueryItem(name: "folder", value: eq(folder)),
            URLQueryItem(name: "order", value: "created_at.desc"),
        ], "Load folder")
    }

    /// Records in General: no folder, or a stored "General" in any case.
    /// `ilike` without wildcards is a case-insensitive equals.
    func fetchGeneral() async throws -> [PromptRecord] {
        try await fetchRecords([
            URLQueryItem(name: "or", value: "(folder.is.null,folder.ilike.\(DefaultFolder.name))"),
            URLQueryItem(name: "order", value: "created_at.desc"),
        ], "Load folder")
    }

    /// Real folders only, without General. See `fetchFolderCounts`.
    func fetchFolderNames() async throws -> [(name: String, count: Int)] {
        try await fetchFolderCounts().folders
    }

    /// How many records General holds, and every other folder with its count.
    func fetchFolderCounts() async throws -> (general: Int, folders: [(name: String, count: Int)]) {
        // Supabase returns at most 1,000 rows per request, so page through them;
        // a single request undercounted folders once there were more filed items.
        struct Row: Codable { let folder: String? }
        let page = 1000
        var counts: [String: Int] = [:]
        var general = 0
        var offset = 0
        while true {
            let req = try await makeRequest(queryItems: [
                URLQueryItem(name: "select", value: "folder"),
                URLQueryItem(name: "order", value: "id"),
                URLQueryItem(name: "limit", value: String(page)),
                URLQueryItem(name: "offset", value: String(offset)),
            ], method: "GET")
            let rows = try JSONDecoder().decode([Row].self, from: try await run(req, "Load folders"))
            for row in rows {
                if DefaultFolder.isGeneral(row.folder) { general += 1 }
                else if let f = row.folder { counts[f, default: 0] += 1 }
            }
            if rows.count < page { break }
            offset += page
        }
        let folders = counts.map { (name: $0.key, count: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return (general, folders)
    }

    /// The folder name to store: trimmed, nil when empty or General (General
    /// is never stored, see `DefaultFolder`), and spelled like an existing
    /// folder that differs only in case, so "work " files into "Work" instead
    /// of starting a second folder.
    private func canonicalFolder(_ typed: String?) async throws -> String? {
        guard let name = typed?.trimmingCharacters(in: .whitespacesAndNewlines),
              !DefaultFolder.isGeneral(name) else {
            return nil
        }
        let existing = try await fetchFolderNames().map(\.name)
        return existing.first { $0.caseInsensitiveCompare(name) == .orderedSame } ?? name
    }

    /// Returns the folder name actually stored (see `canonicalFolder`).
    /// `title` is left out of the request when nil, so saving still works
    /// against a table without the column.
    @discardableResult
    func savePrompt(goal: String, role: String, tone: String, style: String,
                    prompt: String, folder: String?, kind: RecordKind = .prompt,
                    title: String? = nil) async throws -> String? {
        try await savePrompt(goal: goal, role: role, tone: tone, style: style, prompt: prompt,
                             folder: folder, kind: kind, title: title, versions: nil).folder
    }

    /// Saves with optional version history. If the `versions` column does not
    /// exist yet (supabase/versions.sql not run), the save is retried without
    /// it, so the prompt itself is never lost; `versionsSaved` says which.
    func savePrompt(goal: String, role: String, tone: String, style: String,
                    prompt: String, folder: String?, kind: RecordKind = .prompt,
                    title: String?, versions: [SavedVersion]?) async throws
        -> (folder: String?, versionsSaved: Bool) {
        let folder = try await canonicalFolder(folder)
        struct Body: Codable {
            let goal, generated_prompt: String
            let role, tone, style, folder: String?
            let used: Bool
            let kind: RecordKind
            let title: String?
            let versions: [SavedVersion]?  // nil is left out of the JSON
        }
        func post(_ versions: [SavedVersion]?) async throws {
            let data = try JSONEncoder().encode(Body(
                goal: goal, generated_prompt: prompt,
                role: role.isEmpty ? nil : role,
                tone: tone.isEmpty ? nil : tone,
                style: style.isEmpty ? nil : style,
                folder: folder, used: false, kind: kind, title: title, versions: versions))
            let req = try await makeRequest(queryItems: [], method: "POST",
                                            body: data, prefer: "return=minimal")
            _ = try await run(req, "Save")
        }
        guard let versions, !versions.isEmpty else { try await post(nil); return (folder, false) }
        do {
            try await post(versions)
            return (folder, true)
        } catch ServiceError.httpError(let code, let msg) where code == 400 && msg.contains("versions") {
            try await post(nil)
            return (folder, false)
        }
    }

    /// Returns the folder name actually stored (see `canonicalFolder`).
    @discardableResult
    func updateFolder(id: String, folder: String?) async throws -> String? {
        let folder = try await canonicalFolder(folder)
        // The synthesized encoder drops a nil Optional, which sent `{}` and left
        // the folder untouched. Removing from a folder needs an explicit null.
        struct Body: Encodable {
            let folder: String?
            enum CodingKeys: String, CodingKey { case folder }
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(folder, forKey: .folder)
            }
        }
        let data = try JSONEncoder().encode(Body(folder: folder))
        let req = try await makeRequest(queryItems: [
            URLQueryItem(name: "id", value: eq(id)),
        ], method: "PATCH", body: data)
        _ = try await run(req, "Update")
        return folder
    }

    /// Sets a saved record's title. Blank clears it (null), and the list then
    /// falls back to the goal, as it does for rows saved without a title.
    func updateTitle(id: String, title: String) async throws -> String? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let stored = trimmed.isEmpty ? nil : trimmed
        // Encoded by hand so nil goes out as null, not as a missing key.
        struct Body: Encodable {
            let title: String?
            enum CodingKeys: String, CodingKey { case title }
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(title, forKey: .title)
            }
        }
        let data = try JSONEncoder().encode(Body(title: stored))
        let req = try await makeRequest(queryItems: [
            URLQueryItem(name: "id", value: eq(id)),
        ], method: "PATCH", body: data)
        _ = try await run(req, "Rename")
        return stored
    }

    /// Renames a folder by moving every record in it. A new name that matches
    /// another folder (ignoring case) merges into that folder, and "General"
    /// moves the records into General (folder null). A change of case alone
    /// ("work" to "Work") keeps the spelling typed. Returns the name to show.
    /// General itself cannot be renamed.
    func renameFolder(from old: String, to typed: String) async throws -> String {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !DefaultFolder.isGeneral(old) else { return old }
        let target: String? = name.caseInsensitiveCompare(old) == .orderedSame
            ? name : (try await canonicalFolder(name))
        guard target != old else { return old }
        // Encoded by hand so General goes out as null, not as a missing key.
        struct Body: Encodable {
            let folder: String?
            enum CodingKeys: String, CodingKey { case folder }
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(folder, forKey: .folder)
            }
        }
        let data = try JSONEncoder().encode(Body(folder: target))
        let req = try await makeRequest(queryItems: [
            URLQueryItem(name: "folder", value: eq(old)),
        ], method: "PATCH", body: data)
        _ = try await run(req, "Rename folder")
        return DefaultFolder.display(target)
    }

    func delete(id: String) async throws {
        let req = try await makeRequest(queryItems: [
            URLQueryItem(name: "id", value: eq(id)),
        ], method: "DELETE")
        _ = try await run(req, "Delete")
    }

    /// Permanently deletes a folder and every record filed in it (Figma
    /// delete-folder-overlay). General is never deleted.
    func deleteFolder(_ name: String) async throws {
        guard !DefaultFolder.isGeneral(name) else { return }
        let req = try await makeRequest(queryItems: [
            URLQueryItem(name: "folder", value: eq(name)),
        ], method: "DELETE")
        _ = try await run(req, "Delete folder")
    }

    /// One-time: pushes records saved locally (pre-sync builds) to the cloud.
    /// The local file is retired only after every record is saved. Failed
    /// records stay on disk so a later sign-in can retry without dropping them.
    func migrateLocalIfNeeded() async {
        let locals = HistoryStore.shared.peekPending()
        guard !locals.isEmpty else { return }
        var leftover: [PromptRecord] = []
        for r in locals {
            do {
                try await savePrompt(goal: r.goal, role: r.role ?? "", tone: r.tone ?? "",
                                    style: r.style ?? "", prompt: r.generated_prompt,
                                    folder: r.folder, kind: r.recordKind)
            } catch {
                leftover.append(r)
            }
        }
        HistoryStore.shared.finishMigration(keeping: leftover)
    }
}

// MARK: - HistoryStore (local, on-device)

/// Pre-sync builds kept history in a JSON file in Application Support. This
/// store only exists to hand those records to `CloudHistoryStore` once.
class HistoryStore {
    static let shared = HistoryStore()

    private let fileURL: URL = {
        let dir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PG-13", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("prompt_history.json")
    }()

    /// Serializes reads and writes of the file.
    private let queue = DispatchQueue(label: "com.pg13.historystore")

    private func loadAll() -> [PromptRecord] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([PromptRecord].self, from: data)) ?? []
    }

    private func writeAll(_ records: [PromptRecord]) throws {
        let data = try JSONEncoder().encode(records)
        try data.write(to: fileURL, options: .atomic)
    }

    /// Local records still waiting to sync. Does not touch the file.
    func peekPending() -> [PromptRecord] {
        queue.sync { loadAll() }
    }

    /// After a migration attempt: rewrite the file with records that did not
    /// save, or retire it to `.migrated` when the queue is empty.
    func finishMigration(keeping leftover: [PromptRecord]) {
        queue.sync {
            if leftover.isEmpty {
                guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
                let backup = fileURL.appendingPathExtension("migrated")
                try? FileManager.default.removeItem(at: backup)
                try? FileManager.default.moveItem(at: fileURL, to: backup)
            } else {
                // shortcut: if this write fails the file keeps every record, so the next
                // sign-in re-uploads ones already saved (duplicates, never loss). Upgrade
                // by surfacing the error if duplicates are ever reported.
                try? writeAll(leftover)
            }
        }
    }
}
