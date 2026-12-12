// Components.swift — Shared (macOS + iOS)
//
// One SwiftUI view per Figma component in "21 · Global Components" (Forms & Lists, Navigation).
// Each type names the Figma component it implements.

import SwiftUI

// MARK: - Window/Header

/// window-header (Figma 11 · Workbench Flow): a 30pt peach bar with the PG-13
/// wordmark centred and a 2pt ink rule under it. On macOS this is the panel's
/// title bar, so AppKit draws the real traffic lights over its left end.
struct WindowHeader: View {
    var body: some View {
        Text("PG-13")
            .font(QM.wbWordmark)
            .tracking(0.13)
            .foregroundColor(QM.textOnAction)
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .background(QM.windowHeader)
            .overlay(alignment: .bottom) {
                Rectangle().fill(QM.borderHeader).frame(height: QM.stroke)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Navigation/Menu

/// Tab order matches AppState.activeTab.
enum AppTab: Int, CaseIterable, Identifiable {
    /// Figma Navigation/Menu (436:694) "Active": PROMPT, SKILL, SAVED, PROFILE. SAVED holds
    /// what used to be the separate History and Folders tabs.
    case prompt = 0, skill, saved, profile
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .prompt:  return "PROMPT"
        case .skill:   return "SKILL"
        case .saved:   return "SAVED"
        case .profile: return "PROFILE"
        }
    }
}

/// tabs (Figma 11 · Workbench Flow): a 40pt strip, tabs on the right, 8 apart,
/// a 2pt ink baseline along the bottom. Inactive: 26 tall, JetBrains Mono 14,
/// paper fill. Active: 32 tall, Medium 14, peach, open at the bottom so it
/// runs into the page.
struct PrimaryTabs: View {
    @Binding var selection: Int

    var body: some View {
        HStack(alignment: .bottom, spacing: QM.Space.s8) {
            Spacer(minLength: 0)
            ForEach(AppTab.allCases) { tab in
                tabButton(tab, isActive: selection == tab.rawValue)
            }
        }
        .padding(.horizontal, QM.Space.s16)
        .frame(height: 40, alignment: .bottom)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            Rectangle().fill(QM.borderInk).frame(height: QM.stroke)
        }
        // Plain .background(Color) bleeds into the title bar and covers the header.
        .background(QM.navStrip, ignoresSafeAreaEdges: [])
    }

    private func tabButton(_ tab: AppTab, isActive: Bool) -> some View {
        Button(action: { selection = tab.rawValue }) {
            Text(tab.title)
                .font(isActive ? QM.wbTabActive : QM.wbTab)
                .foregroundColor(QM.textPrimary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, isActive ? QM.Space.s16 : 14)
                .frame(height: isActive ? 32 : 26)
                .background(TabShape(radius: QM.Radius.tab)
                    .fill(isActive ? QM.chromeRose : QM.wbCard))
                .overlay(TabShape(radius: QM.Radius.tab, openBottom: isActive)
                    .strokeBorder(QM.borderInk, lineWidth: QM.stroke))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// A box with only its top corners rounded. With `openBottom` the outline
/// stops at the bottom corners, as on the active tab. (UnevenRoundedRectangle
/// needs iOS 17 and macOS 14.)
private struct TabShape: InsettableShape {
    var radius: CGFloat
    var openBottom = false
    var inset: CGFloat = 0

    func inset(by amount: CGFloat) -> TabShape {
        var shape = self
        shape.inset += amount
        return shape
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let corner = max(0, min(radius - inset, r.width / 2, r.height / 2))
        // An open outline runs its sides to the very bottom edge.
        let bottom = openBottom ? rect.maxY : r.maxY
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: bottom))
        path.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY),
                    tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: corner)
        path.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY),
                    tangent2End: CGPoint(x: r.maxX, y: bottom), radius: corner)
        path.addLine(to: CGPoint(x: r.maxX, y: bottom))
        if !openBottom { path.closeSubpath() }
        return path
    }
}

// MARK: - Colour key

// MARK: - Form/Field/Generator

// MARK: - Form/Text Area (read-only result with header + version badge)

// MARK: - Form/Inline Input

// MARK: - Form/Field/Auth

struct AuthField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var secure: Bool = false
    /// A link at the right end of the label row ("Forgot password?", Figma 00).
    var linkLabel: String? = nil
    var onLink: (() -> Void)? = nil
    @State private var reveal = false

    /// field/email and field/password (Figma 00): a Medium 12 label, then a
    /// 44pt input. A password field gets a SHOW button beside it.
    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s5) {
            HStack {
                Text(label).font(QM.wbLabel).foregroundColor(QM.textPrimary)
                Spacer(minLength: 0)
                if let linkLabel, let onLink {
                    Button(linkLabel, action: onLink)
                        .buttonStyle(.plain)
                        .font(QM.wbCaption).underline().foregroundColor(QM.textPrimary)
                }
            }
            HStack(spacing: QM.Space.s8) {
                Group {
                    if secure && !reveal {
                        SecureField("", text: $text, prompt: prompt)
                    } else {
                        TextField("", text: $text, prompt: prompt)
#if os(iOS)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)
#endif
                            .autocorrectionDisabled()
                    }
                }
                .textFieldStyle(.plain)
                .font(QM.wbBody)
                .foregroundColor(QM.textPrimary)
                .tint(QM.textAccentTeal)
                .padding(.horizontal, QM.Space.s10)
                .frame(height: 44)
                .qmBox(fill: QM.wbCard, stroke: QM.borderInk)
                .accessibilityLabel(label)
                if secure {
                    WBButton(label: reveal ? "Hide" : "Show", padding: 14, small: true) { reveal.toggle() }
                        .accessibilityLabel(reveal ? "Hide password" : "Show password")
                }
            }
        }
    }

    private var prompt: Text {
        Text(placeholder).foregroundColor(QM.textSecondary)
    }
}

// MARK: - Form/Message

struct FormMessage: View {
    enum Kind { case error, notice }
    let text: String
    let kind: Kind
    /// Desktop 11 centers the message above VERIFY.
    var centered = false

    var body: some View {
        Text(text)
            .font(QM.bodyPrompt)
            .foregroundColor(kind == .error ? QM.textAccentCoral : QM.textAccentTeal)
            .multilineTextAlignment(centered ? .center : .leading)
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Button/Small

// MARK: - Button/Large

// MARK: - Button/Icon + Toolbar/Result Actions

// MARK: - Tags (chip)

struct TagChip: View {
    let text: String
    var isSelected: Bool = false

    var body: some View {
        Text(text.uppercased())
            .font(QM.labelControl)
            .foregroundColor(QM.textControl)
            .lineLimit(1)
            .padding(.horizontal, QM.Space.s4)
            .padding(.vertical, QM.Space.s2)
            .qmBox(fill: isSelected ? QM.controlActive : QM.control,
                   stroke: QM.borderAccentTeal)
    }
}

/// Tags, Label and Type variants: the PROMPT / SKILL badge on a saved item.
struct KindChip: View {
    let kind: RecordKind

    /// chip (Figma 05): Space Mono Bold 10, tracking 1, on the kind's colour.
    var body: some View {
        Text(kind.title)
            .font(QM.wbKind).tracking(0.1)
            .foregroundColor(QM.textOnAction)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .qmBox(fill: kind == .skill ? QM.badgeSkill : QM.badgePrompt, stroke: QM.borderInk,
                   radius: QM.Radius.xs, lineWidth: 1.5)
    }
}

// MARK: - Badge/Count and Badge/Count Arrow

// MARK: - Control/Tone and Control/Output Style (dropdown)

// MARK: - List/Folder Row

// MARK: - List/Saved Item (header)

// MARK: - State/Empty

// MARK: - Navigation/Back Bar

// MARK: - delete-prompt (Figma 05b)

/// Asks before something is deleted for good: a 380pt paper card, centred
/// 12pt title, 11pt message, then YES and NO.
struct WBConfirm: View {
    let title: String
    let message: String
    let onYes: () -> Void
    let onNo: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text(title).font(QM.wbSubtitle).foregroundColor(QM.textPrimary)
            Text(message).font(QM.wbCaption).foregroundColor(QM.textSecondary)
            HStack(spacing: QM.Space.s10) {
                WBButton(label: "Yes", height: 32, action: onYes)
                WBButton(label: "No", height: 32, action: onNo)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(QM.Space.s16)
        .frame(maxWidth: 380)
        .qmBox(fill: QM.screen, stroke: QM.borderInk, radius: QM.Radius.window)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Screen title block (Heading/Screen + body)


// MARK: - Workbench (Figma 11 · Workbench Flow)
//
// The Prompt tab's parts, built to the Workbench frames: a heading whose
// subtitle says what the current state is for, a pinned footer with 44pt
// buttons, labelled 36pt fields, and ink-outlined cards (2pt, radius 6 or 8).

/// page-heading: Manrope 20 title, 12pt subtitle, hairline under it.
struct WBHeading: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s2) {
            Text(title).font(QM.wbTitle).foregroundColor(QM.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle).font(QM.wbSubtitle).foregroundColor(QM.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, QM.Space.s16)
        .padding(.top, QM.Space.s12 + QM.Space.s2)
        .padding(.bottom, QM.Space.s12)
        .overlay(alignment: .bottom) { Rectangle().fill(QM.borderDivider).frame(height: QM.hairline) }
    }
}

/// footer: pinned under the scrolling content, card fill, 2pt ink rule on top.
struct WBFooter<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: QM.Space.s8) { content() }
            .padding(.horizontal, QM.Space.s16)
            .padding(.vertical, QM.Space.s12)
            .frame(maxWidth: .infinity, minHeight: 70)
            .background(QM.wbCard)
            .overlay(alignment: .top) { Rectangle().fill(QM.borderInk).frame(height: QM.stroke) }
    }
}

/// button/outline, button/go and button/disabled: Space Mono Bold 12 caps.
struct WBButton: View {
    enum Style { case outline, go }

    let label: String
    var style: Style = .outline
    var height: CGFloat = 44
    var padding: CGFloat = 18
    var isEnabled = true
    var isLoading = false
    /// Space Mono Bold 11, for buttons inside cards (Figma 05, 07).
    var small = false
    /// Stretches to the full width (Figma 00 SIGN IN, 07 CHANGE EMAIL).
    var expand = false
    /// A small square before the label (Figma 07 SIGN OUT).
    var keyColor: Color? = nil
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                HStack(spacing: QM.Space.s8) {
                    if let keyColor { Rectangle().fill(keyColor).frame(width: 8, height: 8) }
                    Text(label.uppercased())
                        .font(small ? QM.wbMeta : QM.wbButton).tracking(1)
                        .foregroundColor(isEnabled ? QM.textPrimary : QM.textSecondary)
                        .lineLimit(1)
                }
                .opacity(isLoading ? 0 : 1)
                if isLoading { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, padding)
            .frame(minWidth: height, maxWidth: expand ? .infinity : nil, minHeight: height, maxHeight: height)
            .background(RoundedRectangle(cornerRadius: QM.Radius.sm).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: QM.Radius.sm)
                .strokeBorder(isEnabled ? QM.borderInk : QM.textDisabled,
                              style: StrokeStyle(lineWidth: QM.stroke, dash: isEnabled ? [] : [4, 3])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isLoading)
#if os(macOS)
        .onHover { hovered = $0 }
#endif
    }

    private var fill: Color {
        guard isEnabled else { return QM.wbKey }
        switch style {
        case .go:      return QM.chromeIce
        case .outline: return hovered ? QM.wbKey : .clear
        }
    }
}

/// button/more: the ⋯ menu beside Save.
struct WBMoreMenu<Items: View>: View {
    @ViewBuilder let items: () -> Items

    var body: some View {
        Menu { items() } label: {
            Text("⋯").font(QM.wbButton).foregroundColor(QM.textPrimary)
        }
#if os(macOS)
        .menuStyle(.borderlessButton)
#endif
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 42, height: 44)
        .overlay(RoundedRectangle(cornerRadius: QM.Radius.sm).strokeBorder(QM.borderInk, lineWidth: QM.stroke))
        .contentShape(Rectangle())
        .help("More actions")
        .accessibilityLabel("More actions")
    }
}

/// input: 13pt text in a card box with a 2pt ink outline.
struct WBInput: View {
    let placeholder: String
    @Binding var text: String
    var multiline = false
    var height: CGFloat = 36
    /// 13 in most fields; the Skill tab's multiline fields use 12.
    var fontSize: CGFloat = 13
    var onSubmit: (() -> Void)? = nil
    /// An SF Symbol before the text, as on the Saved search field.
    var icon: String? = nil

    var body: some View {
        HStack(spacing: QM.Space.s10) {
            if let icon {
                Image(systemName: icon).font(.system(size: 12, weight: .medium))
                    .foregroundColor(QM.iconDefault).accessibilityHidden(true)
            }
            field
        }
        .padding(.horizontal, QM.Space.s10)
        .padding(.vertical, multiline ? QM.Space.s7 : 0)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height,
               alignment: multiline ? .topLeading : .leading)
        .qmBox(fill: QM.wbCard, stroke: QM.borderInk)
    }

    private var field: some View {
        ZStack(alignment: multiline ? .topLeading : .leading) {
            if text.isEmpty {
                Text(placeholder).font(QM.mono(fontSize)).foregroundColor(QM.textSecondary)
                    .lineLimit(1).allowsHitTesting(false).accessibilityHidden(true)
            }
#if os(macOS)
            if multiline {
                QMTextArea(text: $text, fontSize: fontSize)
            } else {
                QMTextField(placeholder: "", text: $text, fontSize: fontSize, onSubmit: onSubmit)
            }
#else
            TextField("", text: $text, axis: multiline ? .vertical : .horizontal)
                .font(QM.mono(fontSize)).foregroundColor(QM.textPrimary)
                .onSubmit { onSubmit?() }
#endif
        }
    }
}

/// field: a Medium 12 label, an optional hint ("required" in the accent,
/// "optional" muted), then the input.
struct WBField: View {
    let label: String
    var hint: String? = nil
    var hintIsRequired = false
    let placeholder: String
    @Binding var text: String
    var multiline = false
    var height: CGFloat = 36
    var fontSize: CGFloat = 13
    /// The colour square before the label (Skill tab). It matches the
    /// underline under this field's text in the SKILL.md preview.
    var key: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s5) {
            HStack(spacing: QM.Space.s7) {
                if let key {
                    Rectangle().fill(key).frame(width: 10, height: 10)
                        .overlay(Rectangle().strokeBorder(QM.borderInk, lineWidth: 1.5))
                }
                Text(label).font(QM.wbLabel).foregroundColor(QM.textPrimary)
                if let hint {
                    Text(hint).font(QM.wbSubtitle)
                        .foregroundColor(hintIsRequired ? QM.textAction : QM.textSecondary)
                }
            }
            .accessibilityHidden(true)
            WBInput(placeholder: placeholder, text: $text, multiline: multiline, height: height,
                    fontSize: fontSize)
                .accessibilityLabel(hint.map { "\(label), \($0)" } ?? label)
        }
    }
}

/// field/tone and field/output: a label over a box showing the value and +.
/// The box opens in place into the list of options.
struct WBPicker: View {
    let label: String
    let options: [String]
    @Binding var selection: String
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s5) {
            Text(label).font(QM.wbLabel).foregroundColor(QM.textPrimary).accessibilityHidden(true)
            VStack(spacing: 0) {
                Button { withAnimation(.easeOut(duration: 0.15)) { isOpen.toggle() } } label: {
                    HStack {
                        Text(selection.isEmpty ? "Any" : selection)
                            .font(QM.wbBody)
                            .foregroundColor(selection.isEmpty ? QM.textSecondary : QM.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(isOpen ? "−" : "+").font(QM.wbBody).foregroundColor(QM.textPrimary)
                    }
                    .padding(.horizontal, QM.Space.s10)
                    .frame(height: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label)
                .accessibilityValue(selection.isEmpty ? "Any" : selection)
                .accessibilityHint(isOpen ? "Closes the list" : "Opens the list")

                if isOpen {
                    Rectangle().fill(QM.borderDivider).frame(height: QM.hairline)
                    ForEach(options, id: \.self) { option in
                        let on = option == selection
                        Button {
                            selection = on ? "" : option
                            withAnimation(.easeOut(duration: 0.15)) { isOpen = false }
                        } label: {
                            HStack {
                                Text(option).font(QM.wbBody).foregroundColor(QM.textPrimary)
                                Spacer(minLength: 0)
                                if on { Text("✓").font(QM.wbBody).foregroundColor(QM.textPrimary) }
                            }
                            .padding(.horizontal, QM.Space.s10)
                            .frame(height: 28)
                            .background(on ? QM.wbKey : Color.clear)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                    .padding(.bottom, QM.Space.s2)
                }
            }
            .qmBox(fill: QM.wbCard, stroke: QM.borderInk)
        }
    }
}
