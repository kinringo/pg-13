// AppShell.swift — Shared (macOS + iOS)
//
// The frame every Figma screen shares: Window/Header, Navigation/Menu Bar,
// then the screen body (padding 10 top and bottom, 20 sides, 16 between groups).

import SwiftUI

struct AppShell: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            WindowHeader()
            // Navigation/Header: the tabs sit flush under the header, full width.
            PrimaryTabs(selection: $appState.activeTab)
            // Each screen draws its own Workbench page-heading and footer.
            screen
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(QM.screen)
        .background(QM.canvas)
#if os(macOS)
        // The header is the title bar: draw it under the traffic lights.
        .ignoresSafeArea(.container, edges: .top)
#endif
        .preferredColorScheme(appState.lightMode ? .light : .dark)
    }

    @ViewBuilder private var screen: some View {
        switch AppTab(rawValue: appState.activeTab) ?? .prompt {
        case .prompt:  GenerateView(vm: appState.generateVM)
        case .skill:   SkillView(vm: appState.skillVM)
        case .saved:   SavedView()
        case .profile: ProfileView()
        }
    }
}

// MARK: - ProfileView (Figma 11 · Workbench Flow: 00 Sign in, 07 Profile)

struct ProfileView: View {
    @EnvironmentObject var appState: AppState
    @ObservedObject private var auth = AuthService.shared
    @StateObject private var exporter = MarkdownExporter()
    @State private var email = ""
    @State private var password = ""
    /// Set to the email that just signed up, while it waits for the code from
    /// the "Confirm signup" email.
    @State private var codeEmail: String? = nil
    @State private var code = ""
    /// Reset password: enter the email, then the code and a new password.
    private enum Reset: Equatable { case email, code(String) }
    @State private var reset: Reset? = nil
    @State private var working: Action? = nil
    @State private var errorMessage = ""
    @State private var noticeMessage = ""
    /// 07: which account detail is being changed in the Account card.
    private enum Edit { case email, password, apiKey }
    @State private var editing: Edit? = nil
    @State private var newKey = ""
    /// 07 Library card: every saved record, for the counts and Export all.
    @State private var library: [PromptRecord]? = nil
    @State private var keyRefresh = 0

    private enum Action { case createAccount, signIn, update, verify, resend, sendReset, saveReset }

    var body: some View {
        VStack(spacing: 0) {
            WBHeading(title: heading.title, subtitle: heading.subtitle)
            ScrollView {
                VStack(alignment: .leading, spacing: auth.isSignedIn ? QM.Space.s16 : 14) {
                    if auth.isSignedIn { signedIn }
                    else if let codeEmail { confirmCode(email: codeEmail) }
                    else if reset == .email { forgotPassword }
                    else if case .code(let e) = reset { newPassword(email: e) }
                    else { signedOut }
                }
                .padding(.horizontal, QM.Space.s16)
                .padding(.top, auth.isSignedIn ? QM.Space.s16 : QM.Space.s20)
                .padding(.bottom, QM.Space.s16)
            }
            if auth.isSignedIn {
                WBFooter {
                    Text("Saved items stay in your account.").font(QM.wbSubtitle).foregroundColor(QM.textSecondary)
                    Spacer(minLength: 0)
                    WBButton(label: "Sign out", keyColor: QM.chromeCoral) { auth.signOut() }
                }
            } else if codeEmail == nil && reset == nil {
                guestNote
            }
        }
        .onAppear { if auth.isSignedIn { email = auth.email ?? ""; loadLibrary() } }
        .onChangeCompat(of: auth.isSignedIn) { signedIn in
            email = signedIn ? (auth.email ?? "") : ""
            password = ""; errorMessage = ""; noticeMessage = ""
            codeEmail = nil; code = ""; reset = nil; editing = nil; library = nil
            if signedIn { loadLibrary() }
        }
#if os(iOS)
        .sheet(isPresented: $exporter.isPresentingShare) {
            if let url = exporter.shareURL { ShareSheet(items: [url]) }
        }
#endif
    }

    private var heading: (title: String, subtitle: String) {
        if auth.isSignedIn { return ("Profile", "Your account, your library and how the app looks.") }
        if let codeEmail { return ("Confirm your email", "We sent an 8-digit code to \(codeEmail).") }
        if reset == .email { return ("Reset password", "Enter your email and we'll send you a code.") }
        if case .code(let e) = reset { return ("Set a new password", "We sent an 8-digit code to \(e).") }
        return ("Sign in", "Sign in to save prompts and open them on any Mac.")
    }

    // MARK: 00 Sign in

    @ViewBuilder private var signedOut: some View {
        AuthField(label: "Email", placeholder: "name@example.com", text: $email)
        AuthField(label: "Password", placeholder: "Your password", text: $password, secure: true,
                  linkLabel: "Forgot password?") {
            reset = .email; code = ""; password = ""
            errorMessage = ""; noticeMessage = ""
        }
        messages
        VStack(spacing: QM.Space.s8) {
            WBButton(label: "Sign in", style: .go, isLoading: working == .signIn, expand: true) {
                submit(.signIn)
            }
            WBButton(label: "Create account", isLoading: working == .createAccount, expand: true) {
                submit(.createAccount)
            }
        }
    }

    /// guest-note: pinned at the bottom of 00, under a hairline.
    private var guestNote: some View {
        VStack(alignment: .leading, spacing: QM.Space.s4) {
            Text("You can write prompts without an account. Saving needs one.")
                .font(QM.wbSubtitle).foregroundColor(QM.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Continue without signing in") { appState.activeTab = AppTab.prompt.rawValue }
                .buttonStyle(.plain)
                .font(QM.wbLabel).underline().foregroundColor(QM.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14)
        .overlay(alignment: .top) { Rectangle().fill(QM.borderDivider).frame(height: QM.hairline) }
        .padding(.horizontal, QM.Space.s16)
        .padding(.bottom, QM.Space.s16)
    }

    // MARK: Confirm code

    @ViewBuilder private func confirmCode(email: String) -> some View {
        AuthField(label: "Code", placeholder: "12345678", text: $code)
        messages
        WBButton(label: "Verify", style: .go, isLoading: working == .verify, expand: true) {
            verifyCode(email: email)
        }
        HStack(spacing: QM.Space.s16) {
            link(working == .resend ? "Sending…" : "Resend code") { resendCode(email: email) }
                .disabled(working != nil)
            Spacer(minLength: 0)
            backToSignIn
        }
    }

    // MARK: Reset password

    @ViewBuilder private var forgotPassword: some View {
        AuthField(label: "Email", placeholder: "name@example.com", text: $email)
        messages
        WBButton(label: "Send code", style: .go, isLoading: working == .sendReset, expand: true) {
            sendResetCode()
        }
        HStack { Spacer(minLength: 0); backToSignIn }
    }

    @ViewBuilder private func newPassword(email: String) -> some View {
        AuthField(label: "Code", placeholder: "12345678", text: $code)
        AuthField(label: "New password", placeholder: "Your new password", text: $password, secure: true)
        messages
        WBButton(label: "Save password", style: .go, isLoading: working == .saveReset, expand: true) {
            saveNewPassword(email: email)
        }
        HStack(spacing: QM.Space.s16) {
            link(working == .sendReset ? "Sending…" : "Resend code") { sendResetCode(resend: true) }
                .disabled(working != nil)
            Spacer(minLength: 0)
            backToSignIn
        }
    }

    private var backToSignIn: some View {
        link("Back to sign in") {
            reset = nil; codeEmail = nil; code = ""; password = ""
            errorMessage = ""; noticeMessage = ""
        }
    }

    private func link(_ label: String, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .buttonStyle(.plain)
            .font(QM.wbLabel).underline().foregroundColor(QM.textPrimary)
    }

    @ViewBuilder private var messages: some View {
        if !errorMessage.isEmpty { FormMessage(text: errorMessage, kind: .error) }
        if !noticeMessage.isEmpty { FormMessage(text: noticeMessage, kind: .notice) }
    }

    // MARK: 07 Profile

    @ViewBuilder private var signedIn: some View {
        section("Account") {
            card {
                VStack(alignment: .leading, spacing: QM.Space.s10) {
                    HStack {
                        Text("Signed in as").font(QM.wbSubtitle).foregroundColor(QM.textSecondary)
                        Spacer(minLength: 0)
                        Text(auth.email ?? "").font(QM.wbLabel).foregroundColor(QM.textPrimary).lineLimit(1)
                    }
                    if editing == .email || editing == .password {
                        if editing == .email {
                            AuthField(label: "New email", placeholder: "name@example.com", text: $email)
                        } else {
                            AuthField(label: "New password", placeholder: "Your new password",
                                      text: $password, secure: true)
                        }
                        HStack(spacing: QM.Space.s8) {
                            WBButton(label: "Save", style: .go, isLoading: working == .update, expand: true) {
                                updateAccount()
                            }
                            WBButton(label: "Cancel", expand: true) { closeEditor() }
                        }
                    } else {
                        HStack(spacing: QM.Space.s8) {
                            WBButton(label: "Change email", small: true, expand: true) {
                                closeEditor(); editing = .email
                            }
                            WBButton(label: "Change password", small: true, expand: true) {
                                closeEditor(); editing = .password
                            }
                        }
                    }
                    messages
                }
            }
        }
        section("Appearance") {
            HStack(spacing: QM.Space.s8) {
                themeOption("Light", light: true)
                themeOption("Dark", light: false)
            }
        }
        section("Library") {
            card {
                HStack(spacing: QM.Space.s10) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(libraryLine).font(QM.wbSubtitle).foregroundColor(QM.textPrimary)
                        Text(folderLine).font(QM.wbSubtitle).foregroundColor(QM.textSecondary)
                    }
                    Spacer(minLength: 0)
                    WBButton(label: "Export all as MD", padding: 12, isEnabled: !(library ?? []).isEmpty,
                             small: true) {
                        exporter.export(Markdown.collection(title: "PG-13 Prompt Library", records: library ?? []),
                                        fileName: "pg13-prompt-library.md")
                    }
                }
            }
            if !exporter.errorMessage.isEmpty { FormMessage(text: exporter.errorMessage, kind: .error) }
        }
        section("Claude API key") {
            card {
                VStack(alignment: .leading, spacing: QM.Space.s10) {
                    HStack(spacing: QM.Space.s10) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(maskedKey ?? "No key saved").font(QM.wbSubtitle).foregroundColor(QM.textPrimary)
                            Text(maskedKey == nil ? "Add one to generate prompts" : "Stored in your Keychain")
                                .font(QM.wbSubtitle).foregroundColor(QM.textSecondary)
                        }
                        Spacer(minLength: 0)
                        if editing != .apiKey {
                            WBButton(label: maskedKey == nil ? "Add key" : "Replace key", padding: 12,
                                     small: true) { closeEditor(); editing = .apiKey }
                        }
                    }
                    if editing == .apiKey {
                        AuthField(label: "New key", placeholder: "sk-ant-...", text: $newKey, secure: true)
                        HStack(spacing: QM.Space.s8) {
                            WBButton(label: "Save", style: .go, expand: true) { saveKey() }
                            WBButton(label: "Cancel", expand: true) { closeEditor() }
                        }
                    }
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(QM.wbSection).foregroundColor(QM.textPrimary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, QM.Space.s12)
            .padding(.vertical, QM.Space.s10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .qmBox(fill: QM.wbCard, stroke: QM.borderInk, radius: QM.Radius.window)
    }

    /// option/light and option/dark: a radio, a swatch, the name. Peach when on.
    private func themeOption(_ label: String, light: Bool) -> some View {
        let on = appState.lightMode == light
        return Button { appState.lightMode = light } label: {
            HStack(spacing: QM.Space.s10) {
                Rectangle().fill(QM.wbCard).frame(width: 14, height: 14)
                    .overlay(Rectangle().strokeBorder(QM.borderInk, lineWidth: 1.5))
                    .overlay { if on { Rectangle().fill(QM.chromeCoral).frame(width: 6, height: 6) } }
                Rectangle().fill(light ? QM.swatchLight : QM.swatchDark).frame(width: 22, height: 14)
                    .overlay(Rectangle().strokeBorder(QM.borderInk, lineWidth: 1.5))
                Text(label).font(QM.wbOption).foregroundColor(QM.textPrimary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, QM.Space.s12)
            .frame(height: 44)
            .qmBox(fill: on ? QM.chromeRose : QM.wbCard, stroke: QM.borderInk)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label) appearance")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var libraryLine: String {
        guard let library else { return "Loading…" }
        let skills = library.filter { $0.recordKind == .skill }.count
        let prompts = library.count - skills
        return "\(prompts) prompt\(prompts == 1 ? "" : "s") · \(skills) skill\(skills == 1 ? "" : "s")"
    }

    private var folderLine: String {
        guard let library else { return " " }
        let n = Set(library.map { DefaultFolder.display($0.folder) }).count
        return "\(n) folder\(n == 1 ? "" : "s")"
    }

    /// "sk-ant-••••••••": enough to recognise the key, never the secret part.
    private var maskedKey: String? {
        _ = keyRefresh
        guard let key = ClaudeService.shared.getAPIKey() else { return nil }
        return String(key.prefix(7)) + String(repeating: "\u{2022}", count: 8)
    }

    private func loadLibrary() {
        Task { @MainActor in library = (try? await CloudHistoryStore.shared.fetchAllHistory()) ?? [] }
    }

    private func saveKey() {
        let key = newKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { errorMessage = "Paste a key first."; noticeMessage = ""; return }
        guard KeychainHelper.save(key, key: "anthropic_api_key") else {
            errorMessage = "Couldn't save the key to your Keychain. Try again."; noticeMessage = ""; return
        }
        closeEditor(); keyRefresh += 1
        noticeMessage = "Key saved."
    }

    private func closeEditor() {
        editing = nil; newKey = ""; password = ""; email = auth.email ?? ""
        errorMessage = ""; noticeMessage = ""
    }

    private func submit(_ action: Action) {
        let e = email.trimmingCharacters(in: .whitespaces)
        guard !e.isEmpty, !password.isEmpty else {
            errorMessage = "Email and password are required."; return
        }
        guard SupabaseConfig.isConfigured else {
            errorMessage = "Sync backend not configured yet."; return
        }
        working = action; errorMessage = ""; noticeMessage = ""
        Task { @MainActor in
            do {
                if action == .createAccount { try await auth.signUp(email: e, password: password) }
                else                        { try await auth.signIn(email: e, password: password) }
                password = ""
                appState.activeTab = AppTab.prompt.rawValue
            } catch ServiceError.emailConfirmationRequired {
                showCodeStep(for: e)
            } catch ServiceError.emailNotConfirmed {
                // Signed up earlier but never entered the code: send a fresh one.
                showCodeStep(for: e)
                do { try await auth.resendSignUpCode(email: e) }
                catch { errorMessage = "We couldn't send a new code. " + Self.message(for: error) }
            } catch ServiceError.accountAlreadyExists {
                // Keep the password: the SIGN IN tap that follows can use it.
                noticeMessage = ServiceError.accountAlreadyExists.localizedDescription
            } catch {
                errorMessage = Self.message(for: error)
            }
            working = nil
        }
    }

    private func sendResetCode(resend: Bool = false) {
        let e: String
        if case .code(let sent) = reset { e = sent } else { e = email.trimmingCharacters(in: .whitespaces) }
        guard !e.isEmpty else { errorMessage = "Enter your email."; noticeMessage = ""; return }
        working = .sendReset; errorMessage = ""; noticeMessage = ""
        Task { @MainActor in
            do {
                try await auth.sendPasswordResetCode(email: e)
                reset = .code(e); code = ""
                if resend { noticeMessage = "New code sent. Check your email." }
            } catch {
                errorMessage = Self.message(for: error)
            }
            working = nil
        }
    }

    private func saveNewPassword(email: String) {
        let c = code.filter(\.isNumber)
        guard (6...10).contains(c.count) else {
            errorMessage = "Enter the code from your email."; noticeMessage = ""; return
        }
        // Check the project's rule first: a rejected password after /verify
        // would use up the code.
        let p = password
        guard p.count >= 6, p.contains(where: \.isLowercase), p.contains(where: \.isUppercase),
              p.contains(where: \.isNumber) else {
            errorMessage = "Use at least 6 characters, with a lowercase letter, an uppercase letter and a number."
            noticeMessage = ""; return
        }
        working = .saveReset; errorMessage = ""; noticeMessage = ""
        Task { @MainActor in
            do {
                try await auth.resetPassword(email: email, code: c, newPassword: p)
                appState.activeTab = AppTab.prompt.rawValue
            } catch {
                errorMessage = Self.message(for: error)
            }
            working = nil
        }
    }

    private func showCodeStep(for email: String) {
        codeEmail = email; code = ""; password = ""
        errorMessage = ""; noticeMessage = ""
    }

    private func verifyCode(email: String) {
        // Supabase's Email OTP Length can be 6 to 10 digits; accept any of them.
        let c = code.filter(\.isNumber)
        guard (6...10).contains(c.count) else {
            errorMessage = "Enter the code from your email."; noticeMessage = ""; return
        }
        working = .verify; errorMessage = ""; noticeMessage = ""
        Task { @MainActor in
            do {
                try await auth.verifySignUpCode(email: email, code: c)
                appState.activeTab = AppTab.prompt.rawValue
            } catch {
                errorMessage = Self.message(for: error)
            }
            working = nil
        }
    }

    private func resendCode(email: String) {
        working = .resend; errorMessage = ""; noticeMessage = ""
        Task { @MainActor in
            do {
                try await auth.resendSignUpCode(email: email)
                code = ""
                noticeMessage = "New code sent. Check your email."
            } catch {
                errorMessage = Self.message(for: error)
            }
            working = nil
        }
    }

    /// Supabase auth errors read as plain sentences, as in the Figma error frame
    /// ("Invalid login credentials."), without the "HTTP 400:" prefix.
    private static func message(for error: Error) -> String {
        guard case ServiceError.httpError(_, let msg) = error else {
            return error.localizedDescription
        }
        // Supabase lists every allowed character; say the rule instead.
        if msg.hasPrefix("Password should contain at least one character of each") {
            return "Use at least one lowercase letter, one uppercase letter and one number."
        }
        if msg == "Error sending confirmation email" {
            return "We couldn't send the code email. Try again in a minute."
        }
        return msg.hasSuffix(".") ? msg : msg + "."
    }

    /// Saves a new password, a new email, or both. An unchanged email is skipped.
    private func updateAccount() {
        let e = email.trimmingCharacters(in: .whitespaces)
        let newEmail = (!e.isEmpty && e.lowercased() != (auth.email ?? "").lowercased()) ? e : nil
        let newPassword = password.isEmpty ? nil : password
        guard newEmail != nil || newPassword != nil else {
            errorMessage = "Type a new password, or a new email, above."; noticeMessage = ""; return
        }
        if let p = newPassword, p.count < 6 {
            errorMessage = "Use at least 6 characters for the password."; noticeMessage = ""; return
        }
        working = .update; errorMessage = ""; noticeMessage = ""
        Task { @MainActor in
            do {
                switch try await auth.updateUser(email: newEmail, password: newPassword) {
                case .password:
                    noticeMessage = "Password changed."
                case .emailPending:
                    noticeMessage = "Check \(e) for a link to confirm the new email."
                case .both:
                    noticeMessage = "Password changed. Check \(e) for a link to confirm the new email."
                }
                password = ""; editing = nil
            } catch {
                errorMessage = Self.message(for: error)
            }
            working = nil
        }
    }
}
