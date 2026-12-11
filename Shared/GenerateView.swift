// GenerateView.swift — Shared (macOS + iOS)
//
// Figma desktop 02 (Prompt) and 03 (Skill). Both screens share one layout:
// the form, a divider, the controls, the action row, then the result.

import SwiftUI

// MARK: - GenerateView

struct GenerateView: View {
    @ObservedObject var vm: GenerateViewModel
    @StateObject private var exporter = MarkdownExporter()
    @State private var showFolderInput = false
    @State private var folderName = ""
    /// The field edited last. Its words light up in the live preview.
    @State private var lastEdited: PromptPart? = nil

    var body: some View {
        ScreenScroll(scrollTarget: vm.hasResult ? vm.version : 0, spacing: QM.Space.s20) {


            if vm.showAPIKeyField {
                APIKeyRow(text: $vm.inlineAPIKey) { vm.saveAPIKey() }
            }

            // Workbench 02: while Claude works, the inputs lock and the panel
            // says what is happening. The result appears below when it lands.
            if vm.isGenerating {
                GeneratingPanel(vm: vm)
            } else {
                // Prompt Form: Form/Field/Generator x3
                VStack(alignment: .leading, spacing: QM.Space.s10) {
                    GeneratorField(label: "Role or background",
                                   placeholder: "You are a designer, a cyborg, CEO, joker...",
                                   text: $vm.role, key: PromptPart.role.color)
                    GeneratorField(label: "Goal / request",
                                   placeholder: "Describe your goal here...",
                                   text: $vm.goal, multiline: true, minHeight: 72,
                                   key: PromptPart.goal.color)
                    GeneratorField(label: "Extras & adjustments",
                                   placeholder: "Add your odds and ends...",
                                   text: $vm.extraInfo, key: PromptPart.extras.color)
                }
                .padding(.horizontal, QM.Space.s16)
                .padding(.vertical, QM.Space.s8)

                SectionDivider()

                // Tone and Output: Control/Tone + Control/Output Style, 20 apart
                // Side by side as in the frames, stacked when the phone is too
                // narrow for "Output style" to fit beside "Tone".
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: QM.Space.s12) {
                        DropdownControl(title: "Tone", options: vm.tones, selection: $vm.selectedTone,
                                        key: PromptPart.tone.color)
                        DropdownControl(title: "Output style", options: vm.outputTypes,
                                        selection: $vm.selectedOutputType, key: PromptPart.output.color)
                    }
                    VStack(spacing: QM.Space.s12) {
                        DropdownControl(title: "Tone", options: vm.tones, selection: $vm.selectedTone,
                                        key: PromptPart.tone.color)
                        DropdownControl(title: "Output style", options: vm.outputTypes,
                                        selection: $vm.selectedOutputType, key: PromptPart.output.color)
                    }
                }
                .padding(.horizontal, QM.Space.s16)
                .padding(.vertical, QM.Space.s8)

                // Workbench live preview: the shape of the prompt as you fill it in.
                LivePreview(segments: PromptSkeleton.segments(role: vm.role, goal: vm.goal,
                                                              extras: vm.extraInfo,
                                                              tone: vm.selectedTone,
                                                              output: vm.selectedOutputType),
                            lit: lastEdited)
                    .padding(.horizontal, QM.Space.s16)
                    .onChange(of: vm.role) { _ in lastEdited = .role }
                    .onChange(of: vm.goal) { _ in lastEdited = .goal }
                    .onChange(of: vm.extraInfo) { _ in lastEdited = .extras }
                    .onChange(of: vm.selectedTone) { _ in lastEdited = .tone }
                    .onChange(of: vm.selectedOutputType) { _ in lastEdited = .output }

                SectionDivider()

                // Actions/Prompt Form
                ActionRow(primaryLabel: vm.isGenerating ? "Working…" : "Create prompt",
                          isLoading: vm.isGenerating,
                          isEnabled: !vm.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                          hint: "Add a goal to get started.",
                          onPrimary: { vm.generate() },
                          onClear: { vm.clear(); showFolderInput = false; lastEdited = nil })
            }

            let problem = vm.errorMessage.isEmpty ? exporter.errorMessage : vm.errorMessage
            if !problem.isEmpty { FormMessage(text: problem, kind: .error) }

            // Generated Prompt
            if vm.hasResult {
                Rectangle().fill(QM.borderDivider).frame(height: QM.hairline)
                // Workbench 03: once there is more than one version, the compare
                // view stands in for the plain result text (Edit still shows it).
                let comparing = vm.versions.count > 1 && !vm.isEditing
                if comparing {
                    VersionCompare(versions: vm.resolvedVersions, selected: $vm.selectedVersion,
                                   onUse: { vm.useVersion($0) })
                }
                ResultSection(
                    showsText: !comparing,
                    title: "Generated Result",
                    text: $vm.generatedPrompt,
                    version: vm.version,
                    isEditing: $vm.isEditing,
                    refineInput: $vm.refineInput,
                    isRefining: vm.isRefining,
                    savedMessage: vm.savedMessage,
                    copyFlash: vm.copyFlash,
                    shareFlash: vm.shareFlash,
                    shareText: vm.makeShareText(),
                    showFolderInput: $showFolderInput,
                    folderName: $folderName,
                    onRefine: { vm.refine() },
                    onCopy: { vm.copy() },
                    onShare: { vm.share() },
                    onSave: { vm.save(folder: $0) },
                    onExportMD: exportMD,
                    onDiscard: { vm.discardResult(); showFolderInput = false })
                .id(generatedResultID)
            }
        }
#if os(iOS)
        .sheet(isPresented: $exporter.isPresentingShare) {
            if let url = exporter.shareURL { ShareSheet(items: [url]) }
        }
#endif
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

// MARK: - Live preview (Workbench)

/// The inputs the preview colours. Each keeps one colour from its label key to
/// its underline, so you can see which field wrote which words.
enum PromptPart: Hashable {
    case role, goal, extras, tone, output

    var color: Color {
        switch self {
        case .role:          return QM.chromeRose
        case .goal:          return QM.chromeIce
        case .extras:        return QM.chromeMint
        case .tone, .output: return QM.actionPrimary
        }
    }
}

/// A local skeleton of the prompt, built from the fields with no API call. It
/// shows the shape of the request; Claude writes the real prompt on Create.
enum PromptSkeleton {
    typealias Segment = (text: String, part: PromptPart?)

    /// Connecting text has a nil part. Empty required fields show a bracketed
    /// placeholder so the shape is visible before anything is typed.
    static func segments(role: String, goal: String, extras: String,
                         tone: String, output: String) -> [Segment] {
        func clean(_ s: String) -> String {
            var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            while t.hasSuffix(".") { t.removeLast() }  // the template adds its own full stop
            return t
        }
        func value(_ s: String, _ placeholder: String) -> String {
            let t = clean(s)
            return t.isEmpty ? placeholder : t
        }
        var out: [Segment] = [
            ("You are ", nil), (value(role, "[role]"), .role),
            (". Your task: ", nil), (value(goal, "[goal]"), .goal), (".", nil)
        ]
        let e = clean(extras)
        if !e.isEmpty { out += [(" Keep in mind: ", nil), (e, .extras), (".", nil)] }
        out += [(" Tone: ", nil), (value(tone, "[tone]").lowercased(), .tone),
                (". Output: ", nil), (value(output, "[output style]").lowercased(), .output),
                (".", nil)]
        return out
    }

    static func wordCount(_ segments: [Segment]) -> Int {
        segments.map(\.text).joined().split(whereSeparator: \.isWhitespace).count
    }
}

struct LivePreview: View {
    let segments: [PromptSkeleton.Segment]
    let lit: PromptPart?

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s5) {
            HStack(alignment: .firstTextBaseline) {
                Text("Live preview").font(QM.headingTitle).foregroundColor(QM.textPrimary)
                Spacer()
                Text("SKELETON · \(PromptSkeleton.wordCount(segments)) WORDS")
                    .font(QM.labelControl).foregroundColor(QM.textSecondary)
            }
            Text(attributed)
                .font(QM.bodyPrompt)
                .foregroundColor(QM.textPrimary)
                .lineSpacing(QM.Space.s5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(QM.Space.s12)
                .qmBox(fill: QM.field, stroke: QM.borderInk, radius: QM.Radius.window)
                .accessibilityLabel(segments.map(\.text).joined())
            Text("Each underline matches its field. The part you edited last is highlighted.")
                .font(QM.labelControl).foregroundColor(QM.textSecondary)
        }
    }

    private var attributed: AttributedString {
        var all = AttributedString()
        for s in segments {
            var piece = AttributedString(s.text)
            if let p = s.part {
                piece.swiftUI.underlineStyle = Text.LineStyle(pattern: .solid, color: p.color)
                if p == lit { piece.swiftUI.backgroundColor = QM.chromeRose.opacity(0.45) }
            }
            all += piece
        }
        return all
    }
}

// MARK: - Generating panel (Workbench)

/// Shown in place of the form while a generate is in flight. Honest progress:
/// the two things that really happen, plus the seconds elapsed. No fake bar.
struct GeneratingPanel: View {
    @ObservedObject var vm: GenerateViewModel

    private var inputs: [(PromptPart, String, String)] {
        let all: [(PromptPart, String, String)] = [
            (.role, "Role", vm.role), (.goal, "Goal", vm.goal), (.extras, "Extras", vm.extraInfo),
            (.tone, "Tone", vm.selectedTone), (.output, "Output", vm.selectedOutputType)]
        return all.compactMap { part, label, raw in
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : (part, label, value)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s16) {
            VStack(alignment: .leading, spacing: QM.Space.s5) {
                Text("Sent to Claude").font(QM.headingTitle).foregroundColor(QM.textPrimary)
                VStack(alignment: .leading, spacing: QM.Space.s5) {
                    ForEach(inputs, id: \.1) { part, label, value in
                        HStack(alignment: .firstTextBaseline, spacing: QM.Space.s10) {
                            HStack(spacing: QM.Space.s7) {
                                ColorKey(color: part.color)
                                Text(label).font(QM.bodyPrompt).foregroundColor(QM.textSecondary)
                            }
                            .frame(width: 88, alignment: .leading)
                            Text(value).font(QM.bodyPrompt).foregroundColor(QM.textPrimary)
                                .lineLimit(3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(QM.Space.s12)
                .qmBox(fill: QM.field, stroke: QM.borderInk, radius: QM.Radius.window)
            }

            VStack(alignment: .leading, spacing: QM.Space.s8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Working").font(QM.headingTitle).foregroundColor(QM.textPrimary)
                    Spacer()
                    // Text changes once a second; nothing moves, so it is safe
                    // under Reduce Motion.
                    TimelineView(.periodic(from: vm.generateStartedAt ?? Date(), by: 1)) { ctx in
                        Text("\(Int(ctx.date.timeIntervalSince(vm.generateStartedAt ?? ctx.date)))S")
                            .font(QM.labelControl).foregroundColor(QM.textSecondary)
                            .monospacedDigit()
                    }
                }
                StepRow(marker: "✓", label: "Inputs sent", state: "DONE", fill: QM.chromeMint)
                StepRow(marker: "2", label: "Claude writes V1", state: "WORKING", fill: QM.chromeRose)
            }

            HStack(spacing: QM.Space.s10) {
                LargeButton(label: "Working…", height: 32, isLoading: true, isEnabled: false) {}
                SmallButton(label: "Cancel", style: .cancel, height: 32) { vm.cancelGenerate() }
            }
        }
        .padding(.horizontal, QM.Space.s16)
        .padding(.vertical, QM.Space.s8)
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
                .font(QM.labelControl).foregroundColor(QM.textOnAction)
                .frame(width: 20, height: 20)
                .background(Rectangle().fill(fill))
                .overlay(Rectangle().stroke(QM.borderInk, lineWidth: 1.5))
                .accessibilityHidden(true)
            Text(label).font(QM.bodyPrompt).foregroundColor(QM.textPrimary)
            Spacer()
            Text(state).font(QM.labelControl).foregroundColor(QM.textSecondary)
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

/// Version buttons, the request that made the selected version, and its lines
/// marked against the version before it.
struct VersionCompare: View {
    let versions: [PromptVersion]
    @Binding var selected: Int
    let onUse: (Int) -> Void

    private var current: PromptVersion? { versions.first { $0.id == selected } ?? versions.last }
    private var lines: [LineDiff.Line] {
        guard let cur = current else { return [] }
        guard let idx = versions.firstIndex(of: cur), idx > 0 else {
            return cur.text.components(separatedBy: "\n").map { (.same, $0) }
        }
        return LineDiff.diff(old: versions[idx - 1].text, new: cur.text)
    }

    var body: some View {
        let diff = lines
        let added = diff.filter { $0.kind == .added }.count
        let removed = diff.filter { $0.kind == .removed }.count
        VStack(alignment: .leading, spacing: QM.Space.s8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Versions").font(QM.headingTitle).foregroundColor(QM.textPrimary)
                Spacer()
                Text("+\(added) −\(removed)").font(QM.labelControl).foregroundColor(QM.textPrimary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: QM.Space.s8) {
                    ForEach(versions) { v in
                        let on = v.id == current?.id
                        Button { selected = v.id } label: {
                            VStack(alignment: .leading, spacing: QM.Space.s2) {
                                Text("V\(v.id)").font(QM.labelSection)
                                Text(v.request ?? "First draft").font(QM.labelControl).lineLimit(1)
                            }
                            .foregroundColor(QM.textOnAction)
                            .padding(.horizontal, QM.Space.s10)
                            .frame(minWidth: 96, maxWidth: 160, minHeight: 44, alignment: .leading)
                            .qmBox(fill: on ? QM.chromeRose : QM.control, stroke: QM.borderInk,
                                   radius: QM.Radius.sm)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            if let cur = current {
                Text(cur.request.map { "You asked: \u{201C}\($0)\u{201D}" } ?? "Generated from your inputs")
                    .font(QM.bodyPrompt).foregroundColor(QM.textSecondary)
            }
            VStack(alignment: .leading, spacing: QM.Space.s2) {
                ForEach(Array(diff.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: QM.Space.s8) {
                        Text(line.kind == .added ? "+" : line.kind == .removed ? "\u{2212}" : " ")
                            .font(QM.labelSection).frame(width: 10)
                            .accessibilityLabel(line.kind == .added ? "added" : line.kind == .removed ? "removed" : "")
                        Text(line.text.isEmpty ? " " : line.text)
                            .font(QM.bodyPrompt)
                            .strikethrough(line.kind == .removed)
                            .foregroundColor(line.kind == .removed ? QM.textSecondary : QM.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, QM.Space.s5)
                    .padding(.vertical, QM.Space.s2)
                    .background(line.kind == .added ? QM.chromeMint.opacity(0.6) : Color.clear)
                }
            }
            .padding(QM.Space.s10)
            .qmBox(fill: QM.control, stroke: QM.borderInk, radius: QM.Radius.window)
            HStack {
                Text("Green lines were added in this version. Struck lines were removed.")
                    .font(QM.labelControl).foregroundColor(QM.textSecondary)
                Spacer()
                if let cur = current, cur.id != versions.last?.id {
                    SmallButton(label: "Use V\(cur.id)", style: .label) { onUse(cur.id) }
                }
            }
        }
        .padding(.horizontal, QM.Space.s16)
    }
}

// MARK: - SkillView

struct SkillView: View {
    @ObservedObject var vm: SkillViewModel
    @StateObject private var exporter = MarkdownExporter()
    @State private var showFolderInput = false
    @State private var folderName = ""

    var body: some View {
        ScreenScroll(scrollTarget: vm.hasResult ? vm.version : 0, spacing: QM.Space.s20) {


            if vm.showAPIKeyField {
                APIKeyRow(text: $vm.inlineAPIKey) { vm.saveAPIKey() }
            }

            // Skill Form
            VStack(alignment: .leading, spacing: QM.Space.s10) {
                GeneratorField(label: "Skill name",
                               placeholder: "e.g. weekly-status-report",
                               text: $vm.name)
                GeneratorField(label: "What the skill does",
                               placeholder: "Describe the task, and the requests that should trigger it",
                               text: $vm.purpose, multiline: true, minHeight: 150)
                GeneratorField(label: "Steps & rules",
                               placeholder: "Steps to follow, things to never do...",
                               text: $vm.steps)
            }
            .padding(.horizontal, QM.Space.s16)
            .padding(.top, QM.Space.s16)

            SectionDivider()

            ActionRow(primaryLabel: vm.isGenerating ? "Working…" : "Create skill",
                      isLoading: vm.isGenerating,
                      isEnabled: !vm.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      hint: "Name your skill to get started.",
                      onPrimary: { vm.generate() },
                      onClear: { vm.clear(); showFolderInput = false })

            let problem = vm.errorMessage.isEmpty ? exporter.errorMessage : vm.errorMessage
            if !problem.isEmpty { FormMessage(text: problem, kind: .error) }

            if vm.hasResult {
                SectionDivider()
                ResultSection(
                    title: "SKILL.md",
                    text: $vm.generated,
                    version: vm.version,
                    isEditing: $vm.isEditing,
                    refineInput: $vm.refineInput,
                    isRefining: vm.isRefining,
                    savedMessage: vm.savedMessage,
                    copyFlash: vm.copyFlash,
                    shareFlash: vm.shareFlash,
                    shareText: vm.generated,
                    showFolderInput: $showFolderInput,
                    folderName: $folderName,
                    onRefine: { vm.refine() },
                    onCopy: { vm.copy() },
                    onShare: { vm.share() },
                    onSave: { vm.save(folder: $0) },
                    onExportMD: { exporter.export(vm.generated, fileName: vm.fileName) },
                    onDiscard: { vm.generated = ""; vm.version = 0; showFolderInput = false })
                .id(generatedResultID)
            }
        }
#if os(iOS)
        .sheet(isPresented: $exporter.isPresentingShare) {
            if let url = exporter.shareURL { ShareSheet(items: [url]) }
        }
#endif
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

            HStack(spacing: QM.Space.s8) {
                SmallButton(label: "Export MD", action: onExportMD)
                ResultToolbar(items: [
                    (.copy, copyFlash ? "Copied" : "Copy", copyFlash, onCopy),
                    (.folder, "Save to a folder", showFolderInput, { showFolderInput.toggle() }),
                    (.share, "Share", shareFlash, {
#if os(iOS)
                        showShareSheet = true
#endif
                        onShare()
                    }),
                    (.save, "Save to General", false, { onSave(nil) }),
                    (.edit, isEditing ? "Done editing" : "Edit", isEditing, { isEditing.toggle() }),
                    (.delete, "Clear result", false, onDiscard),
                ])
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

    private var header: some View {
        HStack {
            FieldLabel(text: title)
            Spacer()
            CountBadge(text: "v\(version)")
        }
    }
}
