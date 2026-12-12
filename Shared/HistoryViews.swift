// HistoryViews.swift — Shared (macOS + iOS)
//
// One saved item in the SAVED tab (FolderViews.swift), Figma 05 "item":
// a header row (title, folder · date · versions, kind chip, chevron) that
// opens into the inputs, the version trail and three actions.

import SwiftUI

struct SavedRow: View {
    let record: PromptRecord
    let isExpanded: Bool
    let folderNames: [String]
    let onToggle: () -> Void
    let onOpen: () -> Void
    let onDelete: () -> Void
    /// nil files the item back into General.
    let onSetFolder: (String?) -> Void
    /// Blank clears the title, and the row falls back to the goal.
    let onRename: (String) -> Void

    private enum Editor { case rename, move }
    @State private var editor: Editor?
    @State private var text = ""
    @State private var hovered = false
    @State private var copied = false
    @StateObject private var exporter = MarkdownExporter()

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onToggle) { header }
                .buttonStyle(.plain)
                .accessibilityHint(isExpanded ? "Hides the details" : "Shows the details")
            if isExpanded || editor != nil { details }
        }
        .background(RoundedRectangle(cornerRadius: QM.Radius.window).fill(QM.wbCard))
        .overlay(RoundedRectangle(cornerRadius: QM.Radius.window).strokeBorder(QM.borderInk, lineWidth: QM.stroke))
        .clipShape(RoundedRectangle(cornerRadius: QM.Radius.window))
        .contextMenu {
            Button(openLabel, action: onOpen)
            Button("Rename…") { text = record.displayTitle; editor = .rename }
            Button("Move to folder…") { text = ""; editor = .move }
            Divider()
            Button("Delete…", role: .destructive, action: onDelete)
        }
#if os(iOS)
        .sheet(isPresented: $exporter.isPresentingShare) {
            if let url = exporter.shareURL { ShareSheet(items: [url]) }
        }
#endif
    }

    // MARK: row-header

    private var header: some View {
        HStack(spacing: QM.Space.s10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(record.displayTitle).font(QM.wbItemTitle).foregroundColor(QM.textPrimary)
                    .lineLimit(1)
                Text(meta).font(QM.wbCaption).foregroundColor(QM.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            HStack(spacing: QM.Space.s8) {
                KindChip(kind: record.recordKind)
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(QM.iconDefault)
                    .frame(width: 12, height: 12)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, QM.Space.s12)
        .padding(.vertical, 9)
        .frame(minHeight: 54)
        .background(hovered && !isExpanded ? QM.wbKey : Color.clear)
        .contentShape(Rectangle())
#if os(macOS)
        .onHover { hovered = $0 }
#endif
    }

    private var meta: String {
        let n = record.versions?.count ?? 1
        return "\(DefaultFolder.display(record.folder)) · \(record.listDate) · \(n) version\(n == 1 ? "" : "s")"
    }

    // MARK: details

    private var details: some View {
        VStack(alignment: .leading, spacing: QM.Space.s10) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(inputs, id: \.0) { label, value in
                    HStack(alignment: .firstTextBaseline, spacing: QM.Space.s8) {
                        Text(label).foregroundColor(QM.textSecondary).frame(width: 64, alignment: .leading)
                        Text(value).foregroundColor(QM.textPrimary).lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(QM.wbSubtitle)
                    .accessibilityElement(children: .combine)
                }
            }
            if let kept = record.versions, kept.count > 1 { VersionTrail(versions: kept) }
            if let editor { editorRow(editor) }
            HStack(spacing: QM.Space.s8) {
                WBButton(label: openLabel, padding: 12, small: true, action: onOpen)
                WBButton(label: copied ? "Copied" : "Copy", padding: 12, small: true) { copy() }
                WBButton(label: "Export MD", padding: 12, small: true) { exportMD() }
            }
            if !exporter.errorMessage.isEmpty { FormMessage(text: exporter.errorMessage, kind: .error) }
        }
        .padding(.horizontal, QM.Space.s12)
        .padding(.top, QM.Space.s10)
        .padding(.bottom, QM.Space.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Rectangle().fill(QM.borderDivider).frame(height: QM.hairline) }
    }

    /// Role, Goal, Tone, Output for a prompt; Name and what it does for a skill.
    private var inputs: [(String, String)] {
        let rows: [(String, String?)] = record.recordKind == .skill
            ? [("Name", record.goal), ("Does", record.role)]
            : [("Role", record.role), ("Goal", record.goal), ("Tone", record.tone), ("Output", record.style)]
        return rows.compactMap { label, value in
            let v = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return v.isEmpty ? nil : (label, v)
        }
    }

    @ViewBuilder private func editorRow(_ kind: Editor) -> some View {
        VStack(alignment: .leading, spacing: QM.Space.s8) {
            HStack(spacing: QM.Space.s8) {
                WBInput(placeholder: kind == .rename ? "Title" : "Folder name", text: $text,
                        onSubmit: { commit(kind) })
                    .accessibilityLabel(kind == .rename ? "Title" : "Folder name")
                WBButton(label: "Save", height: 36, padding: 12, small: true) { commit(kind) }
                WBButton(label: "Cancel", height: 36, padding: 12, small: true) { editor = nil }
            }
            if kind == .move {
                FlowLayout(spacing: 6) {
                    ForEach(([DefaultFolder.name] + folderNames).filter {
                        $0 != DefaultFolder.display(record.folder) }, id: \.self) { name in
                        Button { move(to: name) } label: {
                            Text(name).font(QM.wbCaption).foregroundColor(QM.textPrimary)
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .qmBox(fill: QM.wbKey, stroke: QM.borderInk, radius: QM.Radius.xs, lineWidth: 1.5)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var openLabel: String { record.recordKind == .skill ? "Open in Skill" : "Open in workbench" }

    private func commit(_ kind: Editor) {
        switch kind {
        case .rename: onRename(text); editor = nil
        case .move:
            guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            move(to: text)
        }
    }

    private func move(to name: String) {
        onSetFolder(DefaultFolder.isGeneral(name) ? nil : name)
        editor = nil
    }

    private func copy() {
        copyToPasteboard(record.generated_prompt)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { copied = false }
    }

    private func exportMD() {
        exporter.export(
            Markdown.document(goal: record.goal, title: record.title, role: record.role,
                              tone: record.tone, style: record.style,
                              prompt: record.generated_prompt,
                              date: record.displayDate),
            fileName: Markdown.fileName(for: record.displayTitle))
    }
}
