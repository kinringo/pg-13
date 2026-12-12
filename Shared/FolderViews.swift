// FolderViews.swift — Shared (macOS + iOS)
//
// The SAVED tab, Figma 11 · Workbench Flow frames 05 (list) and 05b (delete
// confirm): search, folder chips, one card per saved item, and a footer with
// the totals. Rename, move and folder edits live in the right-click menus.

import SwiftUI

// MARK: - SavedView

struct SavedView: View {
    @StateObject var vm = SavedViewModel()
    @EnvironmentObject var appState: AppState
    @ObservedObject private var auth = AuthService.shared
    /// A saved item waiting on the delete confirm. Deletes can't be undone.
    @State private var pendingDelete: PromptRecord?
    @State private var pendingFolderDelete: String?
    @State private var renamingFolder: String?
    @State private var folderText = ""

    var body: some View {
        VStack(spacing: 0) {
            WBHeading(title: "Saved", subtitle: "Every prompt keeps its inputs and its versions.")
            Group {
                if !auth.isSignedIn {
                    note("Saved prompts live in your account. Sign in on Profile and they show up here.")
                } else if vm.isLoading {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    content
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .overlay { confirm }
            WBFooter {
                if auth.isSignedIn {
                    Text(summary).font(QM.wbSubtitle).foregroundColor(QM.textSecondary)
                }
                Spacer(minLength: 0)
                if auth.isSignedIn {
                    WBButton(label: "+ New prompt", style: .go) { appState.activeTab = AppTab.prompt.rawValue }
                } else {
                    WBButton(label: "Sign in", style: .go) { appState.activeTab = AppTab.profile.rawValue }
                }
            }
        }
        .onAppear { if auth.isSignedIn { vm.load() } }
        .onChangeCompat(of: auth.isSignedIn) { signedIn in if signedIn { vm.load() } }
    }

    private var summary: String {
        let n = vm.records.count, f = vm.folders.count
        return "\(n) item\(n == 1 ? "" : "s") · \(f) folder\(f == 1 ? "" : "s")"
    }

    // MARK: content

    private var content: some View {
        VStack(alignment: .leading, spacing: QM.Space.s10) {
            WBInput(placeholder: "Search titles", text: $vm.search, height: 44, icon: "magnifyingglass")
                .accessibilityLabel("Search titles")
            chips
            if let old = renamingFolder {
                HStack(spacing: QM.Space.s8) {
                    WBInput(placeholder: "New name for \(old)", text: $folderText,
                            onSubmit: { commitFolderRename(old) })
                        .accessibilityLabel("New folder name")
                    WBButton(label: "Save", height: 36, padding: 12) { commitFolderRename(old) }
                    WBButton(label: "Cancel", height: 36, padding: 12) { renamingFolder = nil }
                }
            }
            if !vm.errorMessage.isEmpty { FormMessage(text: vm.errorMessage, kind: .error) }
            if vm.visible.isEmpty {
                note(vm.records.isEmpty ? "Nothing saved yet. Prompts and skills you save land here."
                                        : "No saved titles match.")
            } else {
                ScrollView {
                    VStack(spacing: QM.Space.s8) {
                        ForEach(vm.visible) { record in row(record) }
                    }
                }
            }
        }
        .padding(.horizontal, QM.Space.s16)
        .padding(.vertical, QM.Space.s12 + QM.Space.s2)
    }

    /// folders: All, then General and the rest, each with its count. The chip
    /// that is on is peach.
    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: QM.Space.s8) {
                chip("All \(vm.records.count)", on: vm.filter == nil) { vm.filter = nil }
                ForEach(vm.folders, id: \.name) { folder in
                    chip("\(folder.name) \(folder.count)", on: vm.filter == folder.name) {
                        vm.filter = vm.filter == folder.name ? nil : folder.name
                    }
                    .contextMenu {
                        if !DefaultFolder.isGeneral(folder.name) {
                            Button("Rename folder…") { folderText = folder.name; renamingFolder = folder.name }
                            Button("Delete folder…", role: .destructive) { pendingFolderDelete = folder.name }
                        }
                    }
                }
            }
        }
    }

    private func chip(_ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(QM.wbOption).foregroundColor(QM.textPrimary).lineLimit(1)
                .padding(.horizontal, QM.Space.s12)
                .frame(height: 36)
                .qmBox(fill: on ? QM.chromeRose : QM.wbCard, stroke: QM.borderInk)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func row(_ record: PromptRecord) -> some View {
        SavedRow(record: record,
                 isExpanded: vm.expandedIDs.contains(record.id),
                 folderNames: vm.folders.map(\.name),
                 onToggle: { vm.toggleExpand(record.id) },
                 onOpen: { appState.open(record) },
                 onDelete: { pendingDelete = record },
                 onSetFolder: { vm.setFolder(record, folder: $0) },
                 onRename: { vm.rename(record, to: $0) })
    }

    private func note(_ text: String) -> some View {
        Text(text).font(QM.wbSubtitle).foregroundColor(QM.textSecondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(QM.Space.s20)
    }

    private func commitFolderRename(_ old: String) {
        guard !folderText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        vm.renameFolder(old, to: folderText)
        renamingFolder = nil
    }

    // MARK: 05b confirm

    @ViewBuilder private var confirm: some View {
        if pendingDelete != nil || pendingFolderDelete != nil {
            ZStack {
                QM.screen.opacity(0.85)
                    .onTapGesture { pendingDelete = nil; pendingFolderDelete = nil }
                if let record = pendingDelete {
                    WBConfirm(title: "Delete \u{201C}\(record.displayTitle)\u{201D}?",
                              message: "It will be permanently removed. To keep it somewhere else, choose No and right-click it to move it.",
                              onYes: { pendingDelete = nil; vm.delete(record) },
                              onNo: { pendingDelete = nil })
                } else if let name = pendingFolderDelete {
                    WBConfirm(title: "Delete the folder \u{201C}\(name)\u{201D}?",
                              message: "Everything in it will be permanently removed. To keep an item, choose No and move it first.",
                              onYes: { pendingFolderDelete = nil; vm.deleteFolder(name) },
                              onNo: { pendingFolderDelete = nil })
                }
            }
        }
    }
}
