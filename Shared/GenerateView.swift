// GenerateView.swift — Shared (macOS + iOS)
//
// Figma desktop 02 (Prompt) and 03 (Skill). Both screens share one layout:
// the form, a divider, the controls, the action row, then the result.

import SwiftUI

// MARK: - GenerateView

/// The Prompt tab, built to the Figma Workbench frames (11 · Workbench Flow):
/// 01 Compose, 02 Generating, 03 Result with 03b changes, 03c an older
/// version, 03d inputs open and 03e the more menu, then 04 Save. Each state
/// has its own heading subtitle and its own pinned footer.
struct GenerateView: View {
    @ObservedObject var vm: GenerateViewModel
    @StateObject private var exporter = MarkdownExporter()
    /// 04: the Save form replaces the screen while it is open.
    @State private var showSaveForm = false
    /// 03d: the form back over an existing result.
    @State private var showInputs = false
    /// 03b: the shown version's lines marked against the one before.
    @State private var showChanges = false

    private enum Mode { case compose, generating, result, save }
    private var mode: Mode {
        if showSaveForm { return .save }
        if vm.isGenerating { return .generating }
        return vm.hasResult && !showInputs ? .result : .compose
    }
    private var versions: [PromptVersion] { vm.resolvedVersions }
    /// The version on screen: the selected one, else the newest.
    private var shown: PromptVersion? { versions.first { $0.id == vm.selectedVersion } ?? versions.last }
    private var hasVersions: Bool { versions.count > 1 && !vm.isEditing }
    private var viewingOld: Bool { hasVersions && shown?.id != versions.last?.id }

    var body: some View {
        VStack(spacing: 0) {
            WBHeading(title: mode == .save ? "Save prompt" : "Prompt", subtitle: subtitle)
            if mode == .save {
                SaveForm(vm: vm) { showSaveForm = false }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: QM.Space.s10) { content }
                            .padding(.horizontal, QM.Space.s16)
                            .padding(.vertical, QM.Space.s12 + QM.Space.s2)
                            .id(generatedResultID)
                    }
                    // A new version lands at the top of the result.
                    .onChange(of: vm.version) { _ in proxy.scrollTo(generatedResultID, anchor: .top) }
                }
                footer
            }
        }
        // A finished generate folds the form so the new result leads.
        .onChange(of: vm.isGenerating) { working in if !working { showInputs = false } }
#if os(iOS)
        .sheet(isPresented: $exporter.isPresentingShare) {
            if let url = exporter.shareURL { ShareSheet(items: [url]) }
        }
#endif
    }

    private var subtitle: String {
        switch mode {
        case .save:       return "Name it and pick a folder. You can change both later."
        case .generating: return "Writing V1 from your inputs. Fields are locked until it finishes."
        case .compose:
            return vm.hasResult ? "Change the inputs, then generate a fresh V1." : "Fill the fields, then generate."
        case .result:
            if vm.isEditing { return "Edit the text, then choose Done editing." }
            guard hasVersions, let v = shown else { return "Copy it, save it, or ask for a change below." }
            if showChanges { return "Green lines are new in V\(v.id). Struck lines were removed." }
            if viewingOld { return "V\(v.id) is read-only. Use V\(v.id) makes it the newest version." }
            return "Your latest version. Pick another or show what changed."
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if vm.showAPIKeyField {
            APIKeyRow(text: $vm.inlineAPIKey) { vm.saveAPIKey() }
        }
        switch mode {
        case .generating: GeneratingPanel(vm: vm)
        case .result:     result
        default:          form
        }
        let problem = vm.errorMessage.isEmpty ? exporter.errorMessage : vm.errorMessage
        if !problem.isEmpty { FormMessage(text: problem, kind: .error) }
        if mode == .result && !vm.savedMessage.isEmpty {
            FormMessage(text: vm.savedMessage, kind: .notice)
        }
    }

    /// 01 Compose and 03d Inputs open.
    @ViewBuilder private var form: some View {
        WBField(label: "Role or background",
                placeholder: "You are a designer, a cyborg, CEO, joker...", text: $vm.role)
        WBField(label: "Goal / request", hint: "required", hintIsRequired: true,
                placeholder: "Describe your goal here...", text: $vm.goal, multiline: true, height: 56)
        WBField(label: "Context", hint: "optional",
                placeholder: "Add your odds and ends...", text: $vm.extraInfo)
        HStack(alignment: .top, spacing: QM.Space.s12) {
            WBPicker(label: "Tone", options: vm.tones, selection: $vm.selectedTone)
            WBPicker(label: "Output", options: vm.outputTypes, selection: $vm.selectedOutputType)
        }
        if vm.hasResult {
            VStack(spacing: QM.Space.s5) {
                Button("Hide inputs") { showInputs = false }
                    .buttonStyle(.plain)
                    .font(QM.wbCaption).underline().foregroundColor(QM.textSecondary)
                Text("V\(vm.version) is kept until you generate again.")
                    .font(QM.wbCaption).foregroundColor(QM.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, QM.Space.s4)
        }
    }

    /// 03 Result, 03b Show changes, 03c Older version.
    @ViewBuilder private var result: some View {
        InputsBar(goal: vm.goal, details: [vm.role, vm.selectedTone, vm.selectedOutputType]) {
            showInputs = true
        }
        if hasVersions {
            HStack(spacing: QM.Space.s8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: QM.Space.s5) { ForEach(versions) { chip($0) } }
                }
                WBButton(label: showChanges ? "Hide changes" : "Show changes", height: 32) {
                    showChanges.toggle()
                }
            }
            if let v = shown, showChanges || viewingOld {
                Text(v.request.map { "You asked: \u{201C}\($0)\u{201D}" } ?? "Generated from your inputs")
                    .font(QM.wbCaption).foregroundColor(QM.textSecondary)
            }
        }
        resultCard
        if hasVersions, let v = shown {
            if showChanges {
                let lines = cardLines
                Text("+\(lines.filter { $0.kind == .added }.count) added, \u{2212}\(lines.filter { $0.kind == .removed }.count) removed")
                    .font(QM.wbCaption).foregroundColor(QM.textSecondary)
            }
            if viewingOld {
                HStack {
                    Spacer()
                    WBButton(label: "Use V\(v.id)", height: 32) { vm.useVersion(v.id) }
                }
            }
        }
        VStack(alignment: .leading, spacing: QM.Space.s5) {
            Text("Ask for a change").font(QM.wbLabel).foregroundColor(QM.textPrimary)
                .accessibilityHidden(true)
            HStack(spacing: QM.Space.s8) {
                WBInput(placeholder: "Make the tone warmer", text: $vm.refineInput, height: 44,
                        onSubmit: { vm.refine() })
                    .accessibilityLabel("Ask for a change")
                WBButton(label: "Refine", isLoading: vm.isRefining) { vm.refine() }
            }
        }
        .padding(.top, QM.Space.s4)
    }

    /// The prompt in one card. Plain lines, or the diff when Show changes is on.
    @ViewBuilder private var resultCard: some View {
        if vm.isEditing {
            WBInput(placeholder: "", text: $vm.generatedPrompt, multiline: true, height: 280)
                .accessibilityLabel("Prompt text")
        } else {
            // Scrolls inside a capped card, as in frame 03, so "Ask for a change"
            // stays on screen under a long prompt.
            ScrollView {
                VStack(alignment: .leading, spacing: QM.Space.s4) {
                    ForEach(Array(cardLines.enumerated()), id: \.offset) { _, line in DiffLineRow(line: line) }
                }
                .padding(.horizontal, QM.Space.s12)
                .padding(.vertical, QM.Space.s10)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .textSelection(.enabled)
            }
            .frame(minHeight: 200, maxHeight: 300)
            .fixedSize(horizontal: false, vertical: true)
            .qmBox(fill: QM.wbCard, stroke: QM.borderInk, radius: QM.Radius.window)
        }
    }

    private var cardLines: [LineDiff.Line] {
        let text = shown?.text ?? vm.generatedPrompt
        if showChanges, hasVersions, let v = shown, let i = versions.firstIndex(of: v), i > 0 {
            return LineDiff.diff(old: versions[i - 1].text, new: v.text)
        }
        return text.components(separatedBy: "\n").map { (.same, $0) }
    }

    private func chip(_ v: PromptVersion) -> some View {
        let on = v.id == shown?.id
        return Button { vm.selectedVersion = v.id } label: {
            Text("V\(v.id)")
                .font(QM.wbChip).foregroundColor(QM.textPrimary)
                .padding(.horizontal, QM.Space.s10)
                .frame(minHeight: 28)
                .qmBox(fill: on ? QM.chromeRose : QM.wbCard, stroke: QM.borderInk)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(v.request ?? "First draft")
        .accessibilityLabel("Version \(v.id), \(v.request ?? "first draft")")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Footer

    @ViewBuilder private var footer: some View {
        WBFooter {
            switch mode {
            case .generating:
                WBButton(label: "Cancel") { vm.cancelGenerate() }
                Spacer(minLength: 0)
                WBButton(label: "Working", isEnabled: false) {}
            case .result:
                WBButton(label: "Save", padding: 14) { vm.errorMessage = ""; showSaveForm = true }
                WBMoreMenu {
                    // macOS has no share sheet here: this copies the prompt with its inputs.
                    Button("Copy with inputs") { vm.share() }
                    Button("Export markdown", action: exportMD)
                    Button(vm.isEditing ? "Done editing" : "Edit text") { vm.isEditing.toggle() }
                    Divider()
                    Button("Clear result", role: .destructive) { vm.discardResult(); showChanges = false }
                }
                Spacer(minLength: 0)
                if vm.isEditing {
                    WBButton(label: "Done editing") { vm.isEditing = false }
                }
                WBButton(label: vm.copyFlash ? "Copied" : vm.shareFlash ? "Copied with inputs" : "Copy",
                         style: .go) { vm.copy() }
            default:
                WBButton(label: "Clear all") { vm.clear(); showChanges = false }
                Spacer(minLength: 0)
                WBButton(label: "Generate", style: .go,
                         isEnabled: !vm.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                    vm.generate()
                }
            }
        }
    }

    private func exportMD() {
        guard vm.hasResult else {
            vm.errorMessage = "Generate a prompt first, then export it as markdown."
            return
        }
        vm.errorMessage = ""
        exporter.export(vm.makeMarkdown(), fileName: Markdown.fileName(for: vm.goal))
    }
}

/// One line of the result card: a 10pt marker column, then the text. Added
/// lines sit on mint, removed ones are struck through in the muted colour.
private struct DiffLineRow: View {
    let line: LineDiff.Line

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: QM.Space.s8) {
            Text(line.kind == .added ? "+" : line.kind == .removed ? "\u{2212}" : " ")
                .font(QM.wbChip).foregroundColor(QM.textPrimary).frame(width: 10)
                .accessibilityLabel(line.kind == .added ? "added" : line.kind == .removed ? "removed" : "")
            Text(line.text.isEmpty ? " " : line.text)
                .font(QM.wbBody)
                .strikethrough(line.kind == .removed)
                .foregroundColor(line.kind == .removed ? QM.textSecondary : QM.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, QM.Space.s5)
        .padding(.vertical, QM.Space.s2)
        .background(RoundedRectangle(cornerRadius: QM.Radius.xs)
            .fill(line.kind == .added ? QM.chromeMint : Color.clear))
    }
}

// MARK: - Inputs bar (Workbench 03)

/// The form folded to one line after Generate: the goal, then the other inputs.
private struct InputsBar: View {
    let goal: String
    let details: [String]
    let onEdit: () -> Void

    /// A long role is shortened so tone and output still fit on the line.
    private var detailLine: String {
        details.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { $0.count > 28 ? $0.prefix(27) + "…" : $0 }
            .joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: QM.Space.s10) {
            VStack(alignment: .leading, spacing: QM.Space.s2) {
                Text(goal).font(QM.wbSubtitle).foregroundColor(QM.textPrimary).lineLimit(1)
                if !detailLine.isEmpty {
                    Text(detailLine).font(QM.wbCaption).foregroundColor(QM.textSecondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            WBButton(label: "Edit inputs", height: 32, action: onEdit)
        }
        .padding(.horizontal, QM.Space.s12)
        .padding(.vertical, QM.Space.s8)
        .qmBox(fill: QM.wbKey, stroke: QM.borderInk, radius: QM.Radius.window)
    }
}

// MARK: - Input summary (Workbench)

/// The inputs a prompt was made from. Used on the Generating panel and in an
/// expanded Saved row.
struct InputSummary: View {
    typealias Row = (label: String, value: String)
    let rows: [Row]

    /// Only the fields that have something in them.
    static func rows(role: String?, goal: String?, extras: String?,
                     tone: String?, output: String?) -> [Row] {
        let all: [Row] = [("Role", role ?? ""), ("Goal", goal ?? ""), ("Context", extras ?? ""),
                          ("Tone", tone ?? ""), ("Output", output ?? "")]
        return all.compactMap { row in
            let value = row.value.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : (row.label, value)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s5) {
            ForEach(rows, id: \.label) { row in
                HStack(alignment: .firstTextBaseline, spacing: QM.Space.s10) {
                    Text(row.label).font(QM.wbSubtitle).foregroundColor(QM.textSecondary)
                        .frame(width: 88, alignment: .leading)
                    Text(row.value).font(QM.wbSubtitle).foregroundColor(QM.textPrimary)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, QM.Space.s12)
        .padding(.vertical, QM.Space.s10)
        .qmBox(fill: QM.wbKey, stroke: QM.borderInk, radius: QM.Radius.window)
    }
}

/// The versions a saved prompt kept, oldest first; the newest is peach.
struct VersionTrail: View {
    let versions: [SavedVersion]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: QM.Space.s8) {
            Text("Trail").font(QM.labelControl).foregroundColor(QM.textSecondary)
            FlowLayout(spacing: QM.Space.s5) {
                ForEach(versions, id: \.v) { v in
                    Text("V\(v.v) \(v.request ?? "First draft")")
                        .font(QM.labelControl).foregroundColor(QM.textOnAction).lineLimit(1)
                        .padding(.horizontal, QM.Space.s5).padding(.vertical, QM.Space.s2)
                        .background(Rectangle().fill(v.v == versions.last?.v ? QM.chromeRose : QM.screen))
                        .overlay(Rectangle().stroke(QM.borderInk, lineWidth: 1.5))
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(versions.count) versions kept")
    }
}

// MARK: - Generating panel (Workbench 02)

/// Shown in place of the form while a generate is in flight. Honest progress:
/// the two steps that really happen, and a bar that moves by step, not by time.
struct GeneratingPanel: View {
    @ObservedObject var vm: GenerateViewModel

    private var inputs: [InputSummary.Row] {
        InputSummary.rows(role: vm.role, goal: vm.goal, extras: vm.extraInfo,
                          tone: vm.selectedTone, output: vm.selectedOutputType)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s16) {
            VStack(alignment: .leading, spacing: QM.Space.s5) {
                Text("Sent to Claude").font(QM.wbSection).foregroundColor(QM.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                InputSummary(rows: inputs)
            }
            VStack(alignment: .leading, spacing: QM.Space.s10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Working").font(QM.wbSection).foregroundColor(QM.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("1 OF 2").font(QM.wbMeta).foregroundColor(QM.textPrimary)
                        .accessibilityLabel("Step 1 of 2 done")
                }
                GeometryReader { g in
                    RoundedRectangle(cornerRadius: QM.Space.s2).fill(QM.chromeMint)
                        .frame(width: g.size.width / 2)
                }
                .padding(QM.Space.s2)
                .frame(height: 14)
                .qmBox(fill: QM.wbCard, stroke: QM.borderInk, radius: QM.Radius.xs)
                .accessibilityHidden(true)
                VStack(spacing: QM.Space.s5) {
                    StepRow(marker: "✓", label: "Read your inputs", state: "DONE", fill: QM.chromeMint)
                    StepRow(marker: "2", label: "Draft the prompt", state: "WORKING", fill: QM.chromeRose)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct StepRow: View {
    let marker: String
    let label: String
    let state: String
    let fill: Color

    var body: some View {
        HStack(spacing: QM.Space.s10) {
            Text(marker)
                .font(QM.wbLabel).foregroundColor(QM.textPrimary)
                .frame(width: 20, height: 20)
                .qmBox(fill: fill, stroke: QM.borderInk, radius: QM.Radius.xs, lineWidth: 1.5)
                .accessibilityHidden(true)
            Text(label).font(QM.wbBody).foregroundColor(QM.textPrimary)
            Spacer()
            Text(state).font(QM.wbStepState).foregroundColor(QM.textPrimary)
        }
        .frame(minHeight: 28)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Versions (Workbench)

/// Line-level difference between two versions of a prompt.
enum LineDiff {
    enum Kind { case same, added, removed }
    typealias Line = (kind: Kind, text: String)

    // shortcut: O(lines^2) longest-common-subsequence table; fine for prompts
    // (a few hundred lines at most), revisit if versions get much longer.
    static func diff(old: String, new: String) -> [Line] {
        let a = old.components(separatedBy: "\n"), b = new.components(separatedBy: "\n")
        let n = a.count, m = b.count
        var lcs = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                lcs[i][j] = a[i] == b[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
            }
        }
        var out: [Line] = []
        var i = 0, j = 0
        while i < n && j < m {
            if a[i] == b[j] { out.append((.same, b[j])); i += 1; j += 1 }
            else if lcs[i + 1][j] >= lcs[i][j + 1] { out.append((.removed, a[i])); i += 1 }
            else { out.append((.added, b[j])); j += 1 }
        }
        while i < n { out.append((.removed, a[i])); i += 1 }
        while j < m { out.append((.added, b[j])); j += 1 }
        return out
    }
}

// MARK: - Save form (Workbench)

/// Workbench 04. Replaces the Prompt screen in place (a separate sheet window
/// would fight the non-activating panel for text input). Title from Claude,
/// a folder, and whether to keep every version.
struct SaveForm: View {
    @ObservedObject var vm: GenerateViewModel
    let onClose: () -> Void

    @State private var title = ""
    @State private var titleEdited = false
    @State private var suggesting = true
    @State private var folders: [String] = []
    @State private var folder: String? = nil   // nil is General
    @State private var newFolder = ""
    @State private var keepVersions = true
    @State private var folderLoadError = ""

    private var target: String? {
        let typed = newFolder.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? folder : typed
    }
    private var signedIn: Bool { AuthService.shared.isSignedIn }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: QM.Space.s16) {
                    titleField
                    folderField
                    whatGetsSaved
                    if !signedIn {
                        FormMessage(text: "Sign in on the Profile tab to save prompts.", kind: .notice)
                    }
                    if !vm.errorMessage.isEmpty { FormMessage(text: vm.errorMessage, kind: .error) }
                }
                .padding(.horizontal, QM.Space.s16)
                .padding(.vertical, QM.Space.s12 + QM.Space.s2)
            }
            WBFooter {
                WBButton(label: "Cancel", action: onClose)
                Spacer(minLength: 0)
                WBButton(label: "Save to \(DefaultFolder.display(target))", style: .go,
                         isEnabled: signedIn && !suggesting
                            && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                         isLoading: vm.isSaving) {
                    vm.save(folder: target, title: title, keepVersions: keepVersions, onSaved: onClose)
                }
            }
        }
        .task {
            // Both in parallel: the title is the slow one (one short Claude call).
            async let names = CloudHistoryStore.shared.fetchFolderNames()
            async let suggested = vm.suggestTitle()
            do {
                folders = try await names.map(\.name).filter { !DefaultFolder.isGeneral($0) }
            } catch {
                folderLoadError = "Couldn't load your folders, so only General is shown. " + error.localizedDescription
            }
            title = await suggested ?? Markdown.displayName(goal: vm.goal, title: nil)
            suggesting = false
        }
    }

    private var titleField: some View {
        VStack(alignment: .leading, spacing: QM.Space.s5) {
            HStack {
                Text("Title").font(QM.wbLabel).foregroundColor(QM.textPrimary)
                Spacer()
                if suggesting {
                    Text("Suggesting…").font(QM.wbCaption).foregroundColor(QM.textSecondary)
                } else if !titleEdited && !title.isEmpty {
                    Text("SUGGESTED").font(QM.wbMeta).foregroundColor(QM.textPrimary)
                        .padding(.horizontal, QM.Space.s5).padding(.vertical, 1)
                        .qmBox(fill: QM.chromeMint, stroke: QM.borderInk, radius: QM.Radius.xs, lineWidth: 1.5)
                }
            }
            WBInput(placeholder: "A few words you will recognize", text: $title, height: 44)
                .accessibilityLabel("Title")
                .onChange(of: title) { _ in if !suggesting { titleEdited = true } }
            Text("Claude wrote this from your goal. Edit it if you like.")
                .font(QM.wbCaption).foregroundColor(QM.textSecondary)
        }
    }

    private var folderField: some View {
        VStack(alignment: .leading, spacing: QM.Space.s5) {
            Text("Folder").font(QM.wbLabel).foregroundColor(QM.textPrimary)
            FlowChoices(options: [DefaultFolder.name] + folders,
                        selected: newFolder.isEmpty ? DefaultFolder.display(folder) : nil) { name in
                folder = name == DefaultFolder.name ? nil : name
                newFolder = ""
            }
            if !folderLoadError.isEmpty {
                FormMessage(text: folderLoadError, kind: .error)
            }
            Text("Or start a new folder").font(QM.wbCaption).foregroundColor(QM.textSecondary)
            WBInput(placeholder: "New folder name", text: $newFolder, height: 44)
                .accessibilityLabel("New folder name")
        }
    }

    private var whatGetsSaved: some View {
        VStack(alignment: .leading, spacing: QM.Space.s5) {
            Text("What gets saved").font(QM.wbSection).foregroundColor(QM.textPrimary)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: QM.Space.s8) {
                summaryRow("Inputs", "Role, goal, context, tone, output")
                summaryRow("Versions", vm.versions.count > 1 && keepVersions
                           ? "V1 to V\(vm.version) (V\(vm.version) opens first)" : "V\(vm.version) only")
                if vm.versions.count > 1 {
                    Rectangle().fill(QM.borderDivider).frame(height: QM.hairline)
                    Toggle("Keep every version, not only V\(vm.version)", isOn: $keepVersions)
                        .font(QM.wbBody).foregroundColor(QM.textPrimary)
#if os(macOS)
                        .toggleStyle(.checkbox)
#endif
                        .tint(QM.actionPrimary)
                        .frame(minHeight: 32)
                }
            }
            .padding(.horizontal, QM.Space.s12)
            .padding(.vertical, QM.Space.s10)
            .qmBox(fill: QM.wbKey, stroke: QM.borderInk, radius: QM.Radius.window)
        }
    }

    private func summaryRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(QM.wbSubtitle).foregroundColor(QM.textSecondary)
            Spacer()
            Text(value).font(QM.wbSubtitle).foregroundColor(QM.textPrimary).multilineTextAlignment(.trailing)
        }
    }
}

/// Single-choice tiles that wrap onto new lines. The selected one is peach
/// ("where you are") and carries a filled square, so it reads without colour.
private struct FlowChoices: View {
    let options: [String]
    let selected: String?
    let onPick: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: QM.Space.s8)],
                  alignment: .leading, spacing: QM.Space.s8) {
            ForEach(options, id: \.self) { name in
                let on = name == selected
                Button { onPick(name) } label: {
                    HStack(spacing: QM.Space.s8) {
                        Rectangle().fill(on ? QM.actionPrimary : QM.wbCard)
                            .frame(width: 12, height: 12)
                            .overlay(Rectangle().stroke(QM.borderInk, lineWidth: 1.5))
                        Text(name).font(QM.wbBody).foregroundColor(QM.textPrimary).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, QM.Space.s10)
                    .frame(minHeight: 44)
                    .qmBox(fill: on ? QM.chromeRose : QM.wbCard, stroke: QM.borderInk, radius: QM.Radius.sm)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

// MARK: - SkillView

struct SkillView: View {
    @ObservedObject var vm: SkillViewModel
    @StateObject private var exporter = MarkdownExporter()

    var body: some View {
        VStack(spacing: 0) {
            WBHeading(title: "Skill", subtitle: subtitle)
            ScrollView {
                VStack(alignment: .leading, spacing: QM.Space.s10) {
                    if vm.showAPIKeyField {
                        APIKeyRow(text: $vm.inlineAPIKey) { vm.saveAPIKey() }
                    }
                    if !vm.hasResult || vm.isGenerating { fields }
                    preview
                    if vm.hasResult && !vm.isGenerating { refineRow }
                    let problem = vm.errorMessage.isEmpty ? exporter.errorMessage : vm.errorMessage
                    if !problem.isEmpty { FormMessage(text: problem, kind: .error) }
                    if !vm.savedMessage.isEmpty { FormMessage(text: vm.savedMessage, kind: .notice) }
                }
                .padding(.horizontal, QM.Space.s16)
                .padding(.vertical, QM.Space.s12 + QM.Space.s2)
            }
            footer
        }
#if os(iOS)
        .sheet(isPresented: $exporter.isPresentingShare) {
            if let url = exporter.shareURL { ShareSheet(items: [url]) }
        }
#endif
    }

    private var subtitle: String {
        if vm.isGenerating { return "Writing the SKILL.md from your fields." }
        if vm.isEditing { return "Edit the text, then choose Done editing." }
        if vm.hasResult { return "Copy it, save it, or ask for a change below." }
        return "Describe the skill. The SKILL.md builds as you type."
    }

    // MARK: 06 fields

    @ViewBuilder private var fields: some View {
        WBField(label: "Name", placeholder: "weekly-status-report", text: $vm.name,
                key: QM.chromeRose)
        WBField(label: "What it does", hint: "required", hintIsRequired: true,
                placeholder: "What the skill does, and the requests that should trigger it",
                text: $vm.purpose, multiline: true, height: 54, fontSize: 12, key: QM.chromeIce)
        WBField(label: "Steps", hint: "one per line", placeholder: "Read the notes once, end to end",
                text: $vm.steps, multiline: true, height: 72, fontSize: 12, key: QM.chromeMint)
        WBField(label: "Rules", hint: "one per line", placeholder: "Never invent an owner",
                text: $vm.rules, multiline: true, height: 54, fontSize: 12, key: QM.chromeCoral)
    }

    // MARK: skill-md-preview

    private var preview: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("SKILL.md").font(QM.wbSection).foregroundColor(QM.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(vm.isGenerating ? "WRITING" : vm.hasResult ? "V\(vm.version)" : "SKELETON")
                    .font(QM.wbTag).foregroundColor(QM.textSecondary)
            }
            if vm.isEditing && vm.hasResult {
                WBInput(placeholder: "", text: $vm.generated, multiline: true, height: 280, fontSize: 12)
                    .accessibilityLabel("SKILL.md text")
            } else {
                ScrollView {
                    Group {
                        if vm.hasResult && !vm.isGenerating {
                            Text(vm.generated).foregroundColor(QM.textPrimary)
                        } else {
                            skeleton
                        }
                    }
                    .font(QM.wbSubtitle)
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .textSelection(.enabled)
                    .padding(.horizontal, QM.Space.s12)
                    .padding(.vertical, QM.Space.s10)
                }
                .frame(height: vm.hasResult && !vm.isGenerating ? 300 : 154)
                .qmBox(fill: QM.wbKey, stroke: QM.borderInk, radius: QM.Radius.window)
            }
        }
        .padding(.top, QM.Space.s2)
    }

    /// The file the fields describe, before Claude writes it. Syntax is muted;
    /// each typed value is underlined in its field's key colour.
    private var skeleton: Text {
        func lines(_ text: String) -> [String] {
            text.split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        func syntax(_ t: String) -> Text { Text(t).foregroundColor(QM.textSecondary) }
        func value(_ t: String, _ key: Color) -> Text {
            let v = t.trimmingCharacters(in: .whitespacesAndNewlines)
            return v.isEmpty ? syntax("\u{2026}")
                : Text(v).foregroundColor(QM.textPrimary).underline(true, color: key)
        }
        var out = syntax("---\nname: ") + value(vm.name, QM.chromeRose)
            + syntax("\ndescription: ") + value(vm.purpose, QM.chromeIce)
            + syntax("\n---\n## Steps")
        let steps = lines(vm.steps)
        if steps.isEmpty { out = out + syntax("\n1. ") + value("", QM.chromeMint) }
        for (i, step) in steps.enumerated() {
            out = out + syntax("\n\(i + 1). ") + value(step, QM.chromeMint)
        }
        out = out + syntax("\n## Rules")
        let rules = lines(vm.rules)
        if rules.isEmpty { out = out + syntax("\n- ") + value("", QM.chromeCoral) }
        for rule in rules { out = out + syntax("\n- ") + value(rule, QM.chromeCoral) }
        return out
    }

    private var refineRow: some View {
        VStack(alignment: .leading, spacing: QM.Space.s5) {
            Text("Ask for a change").font(QM.wbLabel).foregroundColor(QM.textPrimary)
                .accessibilityHidden(true)
            HStack(spacing: QM.Space.s8) {
                WBInput(placeholder: "Add a rule about dates", text: $vm.refineInput, height: 44,
                        onSubmit: { vm.refine() })
                    .accessibilityLabel("Ask for a change")
                WBButton(label: "Refine", isLoading: vm.isRefining) { vm.refine() }
            }
        }
        .padding(.top, QM.Space.s4)
    }

    // MARK: footer

    @ViewBuilder private var footer: some View {
        WBFooter {
            if vm.isGenerating {
                WBButton(label: "Cancel") { vm.cancelGenerate() }
                Spacer(minLength: 0)
                WBButton(label: "Working", isEnabled: false) {}
            } else if vm.hasResult {
                WBButton(label: "Save", padding: 14, isLoading: vm.isSaving) { vm.save(folder: nil) }
                WBMoreMenu {
                    Button("Export markdown") { exporter.export(vm.generated, fileName: vm.fileName) }
                    Button(vm.isEditing ? "Done editing" : "Edit text") { vm.isEditing.toggle() }
                    Divider()
                    Button("Clear result", role: .destructive) { vm.discardResult() }
                }
                Spacer(minLength: 0)
                if vm.isEditing {
                    WBButton(label: "Done editing") { vm.isEditing = false }
                }
                WBButton(label: vm.copyFlash ? "Copied" : "Copy", style: .go) { vm.copy() }
            } else {
                WBButton(label: "Clear all") { vm.clear() }
                Spacer(minLength: 0)
                WBButton(label: "Generate", style: .go,
                         isEnabled: !vm.purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                    vm.generate()
                }
            }
        }
    }
}

// MARK: - ScreenScroll

/// The scroll anchor on a generated result.
let generatedResultID = "generatedResult"

/// The Anthropic key field, shown on Prompt and Skill when a key is missing
/// or was rejected.
struct APIKeyRow: View {
    @Binding var text: String
    let onSave: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: QM.Space.s8) {
            AuthField(label: "Anthropic API Key", placeholder: "sk-ant-...",
                      text: $text, secure: true)
            SmallButton(label: "Save", style: .label, action: onSave)
                .padding(.bottom, QM.Space.s8)
        }
    }
}

/// Screen Body Scroll: content with a 16 gap, scrolled to the result when one arrives.
///
/// Keyed on the result's version, not its text: editing the result by hand
/// changes the text on every keystroke, and each change used to scroll.
struct ScreenScroll<Content: View>: View {
    let scrollTarget: Int
    /// Space between groups. Figma 02 and 03 use 20.
    var spacing: CGFloat = QM.Space.s16
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: spacing) {
                    content()
                }
                .padding(.horizontal, QM.Space.s20)
                .padding(.bottom, QM.Space.s20)
            }
#if os(iOS)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(
                            #selector(UIResponder.resignFirstResponder),
                            to: nil, from: nil, for: nil)
                    }
                    .font(QM.labelControl)
                    .foregroundColor(QM.textAccentTeal)
                }
            }
#endif
            .onChangeCompat(of: scrollTarget) { newValue in
                if newValue > 0 {
                    withAnimation(.easeOut(duration: 0.35)) {
                        proxy.scrollTo(generatedResultID, anchor: .top)
                    }
                }
            }
        }
    }
}

// MARK: - ActionRow (Actions/Prompt Form)

/// Button/Large (GENERATE) beside Button/Small Share Controls (CLEAR ALL), both 32 tall.
struct ActionRow: View {
    let primaryLabel: String
    let isLoading: Bool
    /// false when the required field is still empty: the button recedes and
    /// the hint below says what is missing.
    var isEnabled: Bool = true
    var hint: String = ""
    let onPrimary: () -> Void
    let onClear: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s8) {
            HStack(spacing: QM.Space.s10) {
                LargeButton(label: primaryLabel, height: 32, isLoading: isLoading,
                            isEnabled: isEnabled, action: onPrimary)
                SmallButton(label: "Clear all", style: .share, height: 32, action: onClear)
            }
            if !isEnabled && !hint.isEmpty {
                Text(hint)
                    .font(QM.bodyPrompt)
                    .foregroundColor(QM.textSecondary)
            }
        }
        // Figma Actions/Prompt Form: inset 16 inside the dividers.
        .padding(.horizontal, QM.Space.s16)
        .padding(.vertical, QM.Space.s4)
    }
}

// MARK: - ResultSection (Form/Text Area, Form/Inline Input, Toolbar/Result Actions)

struct ResultSection: View {
    /// false hides the result text: the Workbench compare view shows it instead.
    var showsText: Bool = true
    /// Workbench: when set, one Save action opens the Save form in place of
    /// "Save to General" and the inline folder field.
    var onOpenSave: (() -> Void)? = nil
    let title: String
    @Binding var text: String
    let version: Int
    @Binding var isEditing: Bool
    @Binding var refineInput: String
    let isRefining: Bool
    let savedMessage: String
    let copyFlash: Bool
    let shareFlash: Bool
    let shareText: String
    @Binding var showFolderInput: Bool
    @Binding var folderName: String
    let onRefine: () -> Void
    let onCopy: () -> Void
    let onShare: () -> Void
    /// nil saves to History only; a name also files it in that folder.
    let onSave: (String?) -> Void
    let onExportMD: () -> Void
    /// Clears the result (the trash icon). Nothing saved is touched.
    let onDiscard: () -> Void
    @State private var showShareSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s10) {
            if !showsText && !isEditing {
                EmptyView()
            } else if isEditing {
                VStack(alignment: .leading, spacing: QM.Space.s4) {
                    header
                    TextEditor(text: $text)
                        .font(QM.bodyPrompt)
                        .foregroundColor(QM.textPrimary)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 155)
                        .padding(QM.Space.s4)
                        .qmBox(fill: QM.field, stroke: QM.borderAccentTeal, radius: QM.Radius.sm)
                }
            } else {
                ResultTextArea(title: title, text: text, version: version)
            }

            InlineInput(placeholder: "Add constraints...", text: $refineInput,
                        actionLabel: "Refine", isLoading: isRefining, action: onRefine)

            // Two actions up front; the rest live in the ⋯ menu.
            HStack(spacing: QM.Space.s8) {
                Spacer(minLength: 0)
                if isEditing {
                    SmallButton(label: "Done editing") { isEditing = false }
                }
                SmallButton(label: copyFlash ? "Copied" : shareFlash ? "Copied with inputs" : "Copy",
                            style: .label, action: onCopy)
                SmallButton(label: onOpenSave == nil ? "Save to General" : "Save",
                            action: onOpenSave ?? { onSave(nil) })
                moreMenu
            }

            if showFolderInput {
                InlineInput(placeholder: "Folder name...", text: $folderName, actionLabel: "Save") {
                    let name = folderName.trimmingCharacters(in: .whitespaces)
                    guard !name.isEmpty else { return }
                    onSave(name)
                    folderName = ""; showFolderInput = false
                }
            }

            if !savedMessage.isEmpty {
                FormMessage(text: savedMessage, kind: .notice)
            }
        }
#if os(iOS)
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(text: shareText)
        }
#endif
    }

    private var moreMenu: some View {
        Menu {
#if os(iOS)
            Button("Share") { showShareSheet = true; onShare() }
#else
            // macOS has no share sheet here: this copies the prompt with its inputs.
            Button("Copy with inputs", action: onShare)
#endif
            Button("Export markdown", action: onExportMD)
            if onOpenSave == nil {
                Button("Save to a folder") { showFolderInput.toggle() }
            }
            Button(isEditing ? "Done editing" : "Edit text") { isEditing.toggle() }
            Divider()
            Button("Clear result", role: .destructive, action: onDiscard)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .regular))
                .foregroundColor(QM.iconDefault)
        }
#if os(macOS)
        .menuStyle(.borderlessButton)
#endif
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 32, height: 22)
        .qmBox(fill: QM.control, stroke: QM.borderAccentCoral, radius: QM.Radius.sm)
        .help("More actions")
        .accessibilityLabel("More actions")
    }

    private var header: some View {
        HStack {
            FieldLabel(text: title)
            Spacer()
            CountBadge(text: "v\(version)")
        }
    }
}
