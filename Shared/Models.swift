// Models.swift — Shared (macOS + iOS)

import SwiftUI

// MARK: - Color + Hex

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:  (a,r,g,b) = (255,(int>>8)*17,(int>>4 & 0xF)*17,(int & 0xF)*17)
        case 6:  (a,r,g,b) = (255,int>>16,int>>8 & 0xFF,int & 0xFF)
        case 8:  (a,r,g,b) = (int>>24,int>>16 & 0xFF,int>>8 & 0xFF,int & 0xFF)
        default: (a,r,g,b) = (255,0,0,0)
        }
        self.init(.sRGB,
                  red:     Double(r)/255,
                  green:   Double(g)/255,
                  blue:    Double(b)/255,
                  opacity: Double(a)/255)
    }
}

// MARK: - RecordKind

/// The `kind` column on prompt_history: what the SKILL or PROMPT tab generated.
enum RecordKind: String, Codable {
    case prompt, skill
    var title: String { rawValue.uppercased() }
}

// MARK: - DefaultFolder

/// General, the default folder (Figma 191:2968, frames 04, 05 and 09). It is
/// never stored: a record with no folder is in General, so older rows saved
/// without one show there with no data rewrite. A stored folder spelled
/// "General" in any case from an older build is shown as part of it too.
enum DefaultFolder {
    static let name = "General"

    static func isGeneral(_ folder: String?) -> Bool {
        guard let f = folder?.trimmingCharacters(in: .whitespacesAndNewlines), !f.isEmpty else {
            return true
        }
        return f.caseInsensitiveCompare(name) == .orderedSame
    }

    /// The folder name to show for a stored value.
    static func display(_ folder: String?) -> String {
        isGeneral(folder) ? name : folder!
    }
}

// MARK: - PromptRecord

/// One saved row. For a skill, `goal` holds the skill name, `role` what it
/// does and when to use it, and `generated_prompt` the SKILL.md text.
/// One kept version of a saved prompt (supabase/versions.sql).
struct SavedVersion: Codable, Equatable {
    let v: Int
    let text: String
    let request: String?
}

struct PromptRecord: Codable, Identifiable {
    let id: String
    let goal: String
    let role: String?
    let tone: String?
    let style: String?
    let generated_prompt: String
    let folder: String?
    let created_at: String
    let used: Bool?
    /// Optional so rows read before the column existed still decode.
    let kind: RecordKind?
    /// Claude's short title (supabase/title.sql). Nil on rows saved before it
    /// existed, by older builds, or when the title call failed.
    var title: String? = nil
    /// Every version the user chose to keep, oldest first. Nil on rows saved
    /// before the column existed, or when only the final version was kept.
    var versions: [SavedVersion]? = nil

    var recordKind: RecordKind { kind ?? .prompt }
    /// What the Saved list shows: the short title, else the goal.
    var displayTitle: String { Markdown.displayName(goal: goal, title: title) }

    func withFolder(_ folder: String?) -> PromptRecord {
        PromptRecord(id: id, goal: goal, role: role, tone: tone, style: style,
                     generated_prompt: generated_prompt, folder: folder,
                     created_at: created_at, used: used, kind: kind, title: title,
                     versions: versions)
    }

    /// Saved row meta line: "Today", else "Dec 8".
    var listDate: String {
        guard let date = Self.isoFull.date(from: created_at) ?? Self.isoShort.date(from: created_at)
        else { return created_at }
        return Calendar.current.isDateInToday(date) ? "Today" : Self.display.string(from: date)
    }

    var displayDate: String {
        guard let date = Self.isoFull.date(from: created_at)
                      ?? Self.isoShort.date(from: created_at) else { return created_at }
        return Self.display.string(from: date)
    }

    private static let isoFull: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let isoShort: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private static let display: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "MMM d"; return f
    }()
}

// MARK: - Plain-text share format

/// The `---` framed block used by every Share button.
func shareText(goal: String, role: String?, tone: String?, style: String?, prompt: String) -> String {
    var lines = ["---"]
    if !goal.isEmpty                      { lines.append("Goal: \(goal)") }
    if let r = role,  !r.isEmpty          { lines.append("Role: \(r)") }
    if let t = tone,  !t.isEmpty          { lines.append("Tone: \(t)") }
    if let s = style, !s.isEmpty          { lines.append("Output Type: \(s)") }
    lines += ["---", prompt, "---"]
    return lines.joined(separator: "\n")
}

// MARK: - Small helpers

extension String {
    /// Guards against a huge paste inflating every request.
    func capped(_ limit: Int) -> String {
        count <= limit ? self : String(prefix(limit)) + "..."
    }
}

extension Set {
    mutating func toggle(_ member: Element) {
        if contains(member) { remove(member) } else { insert(member) }
    }
}

// MARK: - ServiceError

enum ServiceError: LocalizedError {
    case noAPIKey
    case httpError(Int, String)
    case decodingError(Error)
    case notConfigured
    case notSignedIn
    case emptyResponse
    case truncated
    case exportFailed(String)
    case emailConfirmationRequired
    case accountAlreadyExists
    case emailNotConfirmed
    case codeInvalid
    case backendUnreachable

    var errorDescription: String? {
        switch self {
        case .noAPIKey:                    return "No Anthropic API key set."
        case .httpError(let code, let msg): return "HTTP \(code): \(msg)"
        case .decodingError(let e):         return "Decode error: \(e.localizedDescription)"
        case .notConfigured:               return "Sync backend not configured."
        case .notSignedIn:                 return "Sign in on Profile to save and sync."
        case .emptyResponse:               return "Claude returned nothing. Try rewording the goal."
        case .truncated:                   return "The result was cut off before it finished. Shorten the input or pick a shorter output style, then try again."
        case .exportFailed(let why):       return "Export failed. \(why)"
        case .emailConfirmationRequired:
            return "We sent an 8-digit code to your email. Enter it to finish creating your account."
        case .accountAlreadyExists:
            return "This email already has an account. Sign in instead."
        case .emailNotConfirmed:
            return "This email is not confirmed yet. Enter the code from your sign-up email, or ask for a new one."
        case .codeInvalid:
            return "That code is wrong or expired."
        case .backendUnreachable:
            return "Cannot reach the sync backend. Free Supabase projects pause after about a week idle. Open the Supabase dashboard and resume the project, then try again."
        }
    }
}

// MARK: - Anthropic Codable

struct ThinkingConfig: Codable {
    let type: String
}
struct AnthropicRequest: Codable {
    let model: String
    let max_tokens: Int
    let system: String
    let messages: [AnthropicMessage]
    var thinking: ThinkingConfig? = nil   // nil is omitted by JSONEncoder
}
struct AnthropicMessage: Codable {
    let role: String
    let content: String
}
struct AnthropicResponse: Codable {
    // text is optional so non-text blocks (e.g. thinking) decode without error
    struct Content: Codable { let type: String; let text: String? }
    let content: [Content]
    /// "max_tokens" means the reply was cut off at the cap.
    let stop_reason: String?

    /// Concatenated text from all text-type blocks.
    var outputText: String {
        content.compactMap { $0.type == "text" ? $0.text : nil }.joined()
    }
}
struct AnthropicErrorResponse: Codable {
    struct ErrorDetail: Codable { let message: String }
    let error: ErrorDetail
}
