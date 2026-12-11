// Components.swift — Shared (macOS + iOS)
//
// One SwiftUI view per Figma component in "21 · Global Components" (Forms & Lists, Navigation).
// Each type names the Figma component it implements.

import SwiftUI

// MARK: - Window/Header

/// The PG-13 bar. In Figma the window controls sit on this row. On macOS they are
/// the panel's real traffic lights, drawn by AppKit over this bar (the panel uses
/// a transparent, full-size-content title bar), so the bar leaves room for them.
/// iOS has no window controls, so the bar carries only the PG-13 mark.
struct WindowHeader: View {
    var body: some View {
        HStack(spacing: QM.Space.s12) {
            Text("PG-13")
                .font(QM.labelSection)
                .foregroundColor(QM.textOnAction)
            Spacer(minLength: 0)
            Text("PERSONAL SAVE FILE")
                .font(QM.labelControl)
                .foregroundColor(QM.textOnAction)
        }
#if os(macOS)
        .padding(.leading, WindowHeader.trafficLightsWidth)
        .frame(height: WindowHeader.titleBarHeight)
#else
        .frame(height: 31)
#endif
        .padding(.horizontal, QM.Space.s12)
        .background(QM.windowHeader)
        .overlay(alignment: .bottom) {
            Rectangle().fill(QM.borderHeader).frame(height: QM.stroke)
        }
        .accessibilityHidden(true)
    }

#if os(macOS)
    /// Height of an NSPanel title bar, so PG-13 centres on the traffic lights.
    static let titleBarHeight: CGFloat = 28
    /// Close, minimise and zoom buttons plus their left inset.
    static let trafficLightsWidth: CGFloat = 60
#endif
}

// MARK: - Navigation/Menu

/// Tab order matches AppState.activeTab.
enum AppTab: Int, CaseIterable, Identifiable {
    /// Figma Navigation/Menu (436:694) "Active": PROMPT, SKILL, SAVED, PROFILE. SAVED holds
    /// what used to be the separate History and Folders tabs.
    case prompt = 0, skill, saved, profile
    var id: Int { rawValue }
    /// Page heading band copy, one set per tab (Figma "Page heading").
    var identifier: String {
        switch self {
        case .prompt:  return "01 / PROMPT STUDIO"
        case .skill:   return "02 / SKILL STUDIO"
        case .saved:   return "03 / SAVED LIBRARY"
        case .profile: return "04 / PROFILE"
        }
    }
    var heading: String {
        switch self {
        case .prompt:  return "A better starting point."
        case .skill:   return "Teach it once."
        case .saved:   return "Saved"
        case .profile: return "Your corner of PG-13."
        }
    }
    var headingDescription: String {
        switch self {
        case .prompt:  return "Give your idea a clear role, goal and direction."
        case .skill:   return "Skills are reusable instructions you can apply to any prompt."
        case .saved:   return "Your prompts and skills, in one place."
        case .profile: return "Manage your details and sign-in security."
        }
    }
    var title: String {
        switch self {
        case .prompt:  return "PROMPT"
        case .skill:   return "SKILL"
        case .saved:   return "SAVED"
        case .profile: return "PROFILE"
        }
    }
}

/// Figma Navigation/Menu (436:694). The tabs sit on the right of the strip, 8 apart.
/// Inactive: an 80x22 box with a border/header outline, Label/Control in
/// text/secondary. Active: a 90x25 box in background/screen, outlined on three
/// sides in annotation/recovery and open at the bottom, Label/Section in
/// text/control. An annotation/recovery baseline runs under the row; the
/// active tab covers it, so the tab opens into the screen below.
struct PrimaryTabs: View {
    @Binding var selection: Int

    var body: some View {
        // The Figma row is 386pt wide, more than an iPhone SE. Narrow screens
        // fall back to tighter gaps and boxes that hug their labels.
        ViewThatFits(in: .horizontal) {
            row(gap: QM.Space.s8, sidePadding: QM.Space.s16, fixedWidths: true)
            row(gap: QM.Space.s4, sidePadding: QM.Space.s8, fixedWidths: false)
        }
        .frame(maxWidth: .infinity)
        // Plain .background(Color) bleeds into the title bar and covers the header.
        .background(QM.navStrip, ignoresSafeAreaEdges: [])
    }

    private func row(gap: CGFloat, sidePadding: CGFloat, fixedWidths: Bool) -> some View {
        HStack(alignment: .bottom, spacing: gap) {
            Spacer(minLength: 0)
            ForEach(AppTab.allCases) { tab in
                tabButton(tab, isActive: selection == tab.rawValue, fixedWidths: fixedWidths)
            }
        }
        .padding(.horizontal, sidePadding)
        .padding(.top, QM.Space.s4)
        .background(alignment: .bottom) {
            Rectangle().fill(QM.borderInk).frame(height: QM.stroke)
        }
    }

    private func tabButton(_ tab: AppTab, isActive: Bool, fixedWidths: Bool) -> some View {
        Button(action: { selection = tab.rawValue }) {
            Text(tab.title)
                .font(isActive ? QM.labelSection : QM.labelControl)
                .tracking(isActive ? 1 : 0)
                .foregroundColor(QM.textPrimary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, isActive ? QM.Space.s4 : 3)
                .frame(width: fixedWidths ? (isActive ? 90 : 80) : nil,
                       height: isActive ? 25 : 22)
                .background(TabShape(radius: QM.Radius.tab)
                    .fill(isActive ? QM.chromeRose : QM.screen))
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

struct GeneratorField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var multiline: Bool = false
    var minHeight: CGFloat? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s4) {
            FieldLabel(text: label)
            FieldInput(placeholder: placeholder, text: $text, multiline: multiline,
                       minHeight: minHeight)
        }
    }
}

/// The boxed input used by Form/Field/Generator, Form/Text Area and Form/Inline Input.
struct FieldInput: View {
    let placeholder: String
    @Binding var text: String
    var multiline: Bool = false
    var minHeight: CGFloat? = nil
    /// Form/Inline Input uses a 22pt box (padding 2/4) to sit level with Button/Small.
    var compact: Bool = false

    var body: some View {
        Group {
#if os(macOS)
            if multiline {
                ZStack(alignment: .topLeading) {
                    if text.isEmpty { placeholderText.padding(.top, QM.Space.s2) }
                    QMTextArea(text: $text)
                }
            } else {
                ZStack(alignment: .leading) {
                    if text.isEmpty { placeholderText }
                    QMTextField(placeholder: "", text: $text)
                }
            }
#else
            if multiline {
                TextField("", text: $text, prompt: placeholderText, axis: .vertical)
                    .lineLimit(2...8)
            } else {
                TextField("", text: $text, prompt: placeholderText)
            }
#endif
        }
        .font(QM.bodyPrompt)
        .foregroundColor(QM.textPrimary)
        .tint(QM.textAccentTeal)
        .frame(minHeight: minHeight, alignment: .topLeading)
        .padding(.horizontal, compact ? QM.Space.s4 : 0)
        .padding(.leading, compact ? 0 : QM.Space.s4)
        .padding(.top, compact ? QM.Space.s2 : QM.Space.s4)
        .padding(.bottom, compact ? QM.Space.s2 : QM.Space.s8)
        .frame(maxWidth: .infinity, minHeight: compact ? InlineInput.height : nil,
               maxHeight: compact ? InlineInput.height : nil, alignment: .leading)
        .qmBox(fill: QM.field, stroke: QM.borderAccentTeal, radius: QM.Radius.sm)
    }

    private var placeholderText: Text {
        Text(placeholder).font(QM.bodyPrompt).foregroundColor(QM.textSecondary)
    }
}

// MARK: - Form/Text Area (read-only result with header + version badge)

struct ResultTextArea: View {
    let title: String
    let text: String
    var version: Int? = nil
    var maxHeight: CGFloat = 280

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s4) {
            HStack {
                FieldLabel(text: title)
                Spacer()
                if let v = version { CountBadge(text: "v\(v)") }
            }
            PromptBox(text: text, maxHeight: maxHeight)
        }
    }
}

/// The read-only text box inside Form/Text Area (surface/field, teal outline).
struct PromptBox: View {
    let text: String
    var maxHeight: CGFloat = 280

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            Text(text)
                .font(QM.bodyPrompt)
                .foregroundColor(QM.textPrimary)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(.leading, QM.Space.s4)
                .padding(.top, QM.Space.s4)
                .padding(.bottom, QM.Space.s8)
        }
        .frame(minHeight: 100, maxHeight: maxHeight)
        .qmBox(fill: QM.field, stroke: QM.borderAccentTeal, radius: QM.Radius.sm)
    }
}

// MARK: - Form/Inline Input

struct InlineInput: View {
    let placeholder: String
    @Binding var text: String
    let actionLabel: String
    var isLoading: Bool = false
    let action: () -> Void

    var body: some View {
        HStack(spacing: QM.Space.s12) {
            FieldInput(placeholder: placeholder, text: $text, compact: true)
            SmallButton(label: actionLabel, style: .label, height: InlineInput.height,
                        isLoading: isLoading, action: action)
        }
    }

    /// Input and button share one height, as in Figma (22pt plus room for 14pt text).
    static let height: CGFloat = 24
}

// MARK: - Form/Field/Auth

struct AuthField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var secure: Bool = false
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s8) {
            FieldLabel(text: label)
            Group {
                if secure {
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
            .font(QM.bodyPrompt)
            .foregroundColor(QM.textPrimary)
            .tint(QM.textAccentTeal)
            .padding(.vertical, QM.Space.s8)
            .padding(.horizontal, QM.Space.s10)
            // input-form: Input, and Input selected while the pointer is over it.
            .qmBox(fill: isHovered ? QM.selected : QM.control, stroke: QM.borderInput,
                   radius: QM.Radius.md)
#if os(macOS)
            .onHover { isHovered = $0 }
#endif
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

struct SmallButton: View {
    /// Figma Button/Small styles:
    /// - `control`: teal box, Space Mono (Export MD, Export All MD).
    /// - `label`: coral outline, JetBrains Mono 14 (REFINE, SAVE, BACK TO SIGN IN).
    /// - `share`: coral outline, Space Mono (CLEAR ALL).
    /// - `cancel`: teal outline, coral Space Mono (Small Input style: NO).
    enum Style { case control, label, share, cancel }

    let label: String
    var style: Style = .control
    var flexible: Bool = false
    var height: CGFloat? = nil
    var isLoading: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    private var font: Font { style == .label ? QM.bodyPrompt : QM.labelControl }
    private var textColor: Color {
        switch style {
        case .control: return QM.textControl
        case .label:   return QM.textAccentCoral
        case .share:   return isHovered ? QM.textAccentCoral : QM.textControl
        case .cancel:  return QM.textAccentCoral
        }
    }
    private var fill: Color {
        switch style {
        case .control, .cancel: return isHovered ? QM.controlActive : QM.control
        case .label, .share:    return isHovered ? QM.control : .clear
        }
    }
    private var strokeColor: Color {
        switch style {
        case .control: return QM.borderAccentTeal
        case .label:   return isHovered ? QM.borderAccentTeal : QM.borderAccentCoral
        case .share:   return isHovered ? QM.borderDefault : QM.borderAccentCoral
        case .cancel:  return QM.borderAccentTeal
        }
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(label)
                    .font(font)
                    .foregroundColor(textColor)
                    .lineLimit(1)
                    .opacity(isLoading ? 0 : 1)
                if isLoading { ProgressView().controlSize(.small).tint(QM.textAccentCoral) }
            }
            .padding(.horizontal, QM.Space.s4)
            .padding(.vertical, QM.Space.s2)
            .frame(maxWidth: flexible ? .infinity : nil, minHeight: height ?? 22,
                   maxHeight: height)
            .qmBox(fill: fill, stroke: strokeColor, radius: QM.Radius.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
#if os(macOS)
        .onHover { isHovered = $0 }
#endif
    }
}

// MARK: - Button/Large

struct LargeButton: View {
    /// Figma Button/Large: `primary` is the filled plum button, `secondary` the
    /// light one with an outline. A press shows the other look for a moment,
    /// as the prototype does.
    enum Style { case primary, secondary }

    let label: String
    var style: Style = .primary
    /// 40 on Profile, 32 when it shares a row with Button/Small (GENERATE).
    var height: CGFloat = 40
    var isLoading: Bool = false
    /// false draws the Figma disabled state and blocks the tap.
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: QM.Space.s8) {
                if isLoading {
                    // The system spinner follows the color scheme, not tint, on macOS.
                    ProgressView().controlSize(.small)
                        .environment(\.colorScheme, .light)
                }
                // The label stays visible while loading: it is what says what
                // is happening, and the spinner only says that something is.
                Text(label)
                    .font(QM.navTab)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(LargeButtonStyle(style: style, isEnabled: isEnabled))
        .disabled(isLoading || !isEnabled)
    }
}

private struct LargeButtonStyle: ButtonStyle {
    let style: LargeButton.Style
    var isEnabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        let filled = (style == .primary) != configuration.isPressed
        // Disabled recedes into the page: it keeps its outline and loses its fill.
        guard isEnabled else {
            return AnyView(configuration.label
                .foregroundColor(QM.textDisabled)
                .tint(QM.textDisabled)
                .qmBox(fill: QM.screen, stroke: QM.borderInk, radius: QM.Radius.sm))
        }
        return AnyView(configuration.label
            .foregroundColor(filled ? QM.textOnAction : QM.textSecondary)
            .tint(filled ? QM.textOnAction : QM.textSecondary)
            .qmBox(fill: filled ? QM.buttonPrimary : QM.badge,
                   stroke: filled ? QM.buttonPrimary : QM.borderInk,
                   radius: QM.Radius.sm))
    }
}

// MARK: - Button/Icon + Toolbar/Result Actions

/// The six result actions, in Figma order. SF Symbols stand in for the Figma icons.
enum ResultAction: CaseIterable, Identifiable {
    case copy, folder, share, save, rename, edit, delete
    var id: Self { self }
    var symbol: String {
        switch self {
        case .copy:   return "doc.on.doc"
        case .folder: return "folder"
        case .share:  return "square.and.arrow.up"
        case .save:   return "arrow.down.to.line"
        case .rename: return "textformat"
        case .edit:   return "pencil"
        case .delete: return "trash"
        }
    }
    /// The label Button/Icon shows on hover (Type=With Label).
    var title: String {
        switch self {
        case .copy:   return "Copy"
        case .folder: return "Folder"
        case .share:  return "Share"
        case .save:   return "Save"
        case .rename: return "Rename"
        case .edit:   return "Edit"
        case .delete: return "Delete"
        }
    }
}

struct IconButton: View {
    let symbol: String
    /// Shown beside the icon on hover, as Figma's Type=With Label variant.
    var title: String? = nil
    let accessibilityLabel: String
    var isActive: Bool = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(QM.iconDefault)
                    .frame(width: 24, height: 24)
                if isHovered, let title {
                    Text(title.uppercased())
                        .font(QM.labelControl)
                        .foregroundColor(QM.textControl)
                        .lineLimit(1)
                        .padding(.horizontal, QM.Space.s4)
                }
            }
            .padding(.horizontal, QM.Space.s4)
            .frame(minWidth: 32, minHeight: 30, maxHeight: 30)
            .qmBox(fill: isActive ? QM.controlActive : QM.control,
                   stroke: QM.borderAccentCoral, radius: 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
#if os(macOS)
        .onHover { isHovered = $0 }
#endif
    }
}

struct ResultToolbar: View {
    /// Actions to show, each with its label for VoiceOver and its handler.
    let items: [(action: ResultAction, label: String, active: Bool, run: () -> Void)]

    var body: some View {
        HStack(spacing: QM.Space.s8) {
            Spacer(minLength: 0)
            ForEach(items.indices, id: \.self) { i in
                IconButton(symbol: items[i].action.symbol,
                           title: items[i].action.title,
                           accessibilityLabel: items[i].label,
                           isActive: items[i].active,
                           action: items[i].run)
            }
        }
    }
}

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

    var body: some View {
        Text(kind.title)
            .font(QM.bodyPrompt)
            .foregroundColor(QM.textOnAction)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, QM.Space.s8)
            .padding(.vertical, QM.Space.s4)
            .background(RoundedRectangle(cornerRadius: QM.Radius.sm)
                .fill(kind == .skill ? QM.badgeSkill : QM.badgePrompt))
    }
}

// MARK: - Badge/Count and Badge/Count Arrow

struct CountBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(QM.labelControl)
            .foregroundColor(QM.textInk)
            .padding(.horizontal, QM.Space.s4)
            .frame(minWidth: 24, minHeight: 24)
            .qmBox(fill: QM.badge, stroke: QM.borderAccentCoral)
    }
}

// MARK: - Control/Tone and Control/Output Style (dropdown)

struct DropdownControl: View {
    let title: String
    let options: [String]
    @Binding var selection: String
    @State private var isOpen = false
    @State private var hoveredOption: String? = nil
    @State private var headerHovered = false

    var body: some View {
        VStack(spacing: 0) {
            Button(action: { withAnimation(.easeOut(duration: 0.15)) { isOpen.toggle() } }) {
                HStack(spacing: QM.Space.s7) {
                    Text("\(title.uppercased()): \(selection.uppercased())")
                        .font(QM.navTab)
                        .foregroundColor(QM.textControl)
                        .lineLimit(1)
                    Spacer()
                    Text(isOpen ? "-" : (selection.isEmpty ? "+" : "✓"))
                        .font(QM.navTab)
                        .foregroundColor(QM.textControl)
                }
                .padding(.horizontal, QM.Space.s8)
                .padding(.vertical, QM.Space.s4)
                .background(headerHovered && !isOpen ? QM.selected : Color.clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
#if os(macOS)
            .onHover { headerHovered = $0 }
#endif
            .accessibilityValue(selection.isEmpty ? "None" : selection)

            if isOpen {
                VStack(spacing: 0) {
                    ForEach(options, id: \.self) { option in
                        Button(action: {
                            selection = selection == option ? "" : option
                            withAnimation(.easeOut(duration: 0.15)) { isOpen = false }
                        }) {
                            HStack {
                                Text(option.uppercased())
                                    .font(QM.navTab)
                                    .foregroundColor(QM.textControl)
                                Spacer()
                            }
                            .padding(QM.Space.s8)
                            .background(selection == option || hoveredOption == option
                                        ? QM.selected : Color.clear)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(QM.borderDivider).frame(height: QM.hairline)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
#if os(macOS)
                        .onHover { hoveredOption = $0 ? option : (hoveredOption == option ? nil : hoveredOption) }
#endif
                        .accessibilityAddTraits(selection == option ? .isSelected : [])
                    }
                }
                .padding(.horizontal, QM.Space.s8)
                .padding(.bottom, QM.Space.s4)
            }
        }
        .qmBox(fill: QM.control, stroke: QM.borderAccentTeal, radius: QM.Radius.md)
    }
}

// MARK: - List/Folder Row

struct FolderRow: View {
    let name: String
    let count: Int
    /// General, the default folder: Figma List/Folder Row Type=General draws
    /// it with a solid folder (Icon/Folder Pinned).
    var isDefault = false
    let onTap: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: onTap) {
            HStack {
                HStack(spacing: QM.Space.s8) {
                    Image(systemName: isDefault ? "folder.fill" : "folder")
                        .font(.system(size: 17))
                        .foregroundColor(QM.iconDefault)
                    Text(name.uppercased())
                        .font(QM.folderName)
                        .tracking(1)
                        .foregroundColor(QM.textPrimary)
                        .lineLimit(1)
                }
                Spacer()
                HStack(spacing: QM.Space.s16) {
                    CountBadge(text: String(format: "%02d", count))
                    Image(systemName: "arrow.right")
                        .font(.system(size: 15))
                        .foregroundColor(QM.iconMuted)
                }
            }
            // Figma List/Folder Row: an outlined card, 16 side padding,
            // 8 above and below, radius/window corners.
            .padding(.horizontal, QM.Space.s16)
            .padding(.vertical, QM.Space.s8)
            .qmBox(fill: isHovered ? QM.selected : Color.clear,
                   stroke: QM.borderDefault, radius: QM.Radius.window)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
#if os(macOS)
        .onHover { isHovered = $0 }
#endif
    }
}

// MARK: - List/Saved Item (header)

/// Collapsed (Figma List/Item, Type=Folder Row layout): name, then the PROMPT / SKILL badge.
/// The pencil sits beside it in HistoryItemView, since a button can't nest in a button.
/// Expanded: name and a chevron up, then the tone and style chips.
struct SavedItemHeader: View {
    let title: String
    let kind: RecordKind
    let tags: [String]
    let isExpanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s8) {
            HStack(alignment: .center, spacing: QM.Space.s16) {
                Text(title.uppercased())
                    .font(QM.folderName)
                    .tracking(1)
                    .foregroundColor(QM.textPrimary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isExpanded {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(QM.iconDefault)
                        .frame(width: 24, height: 23)
                        .accessibilityHidden(true)
                } else {
                    KindChip(kind: kind)
                }
            }
            if isExpanded && !tags.isEmpty {
                HStack(spacing: QM.Space.s4) {
                    ForEach(tags, id: \.self) { TagChip(text: $0) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - State/Empty

struct EmptyState: View {
    let title: String
    let message: String
    var actionLabel: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: QM.Space.s12) {
            Image(systemName: "folder")
                .font(.system(size: 30, weight: .light))
                .foregroundColor(QM.iconDefault)
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
            VStack(spacing: QM.Space.s8) {
                Text(title.uppercased())
                    .font(QM.folderName)
                    .tracking(1)
                    .foregroundColor(QM.textPrimary)
                Text(message)
                    .font(QM.bodyPrompt)
                    .foregroundColor(QM.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
            if let actionLabel, let action {
                SmallButton(label: actionLabel, style: .label, action: action)
            }
        }
        .padding(.horizontal, QM.Space.s20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Navigation/Back Bar

struct BackBar: View {
    /// Read by VoiceOver for the chevron, e.g. "Back to Folders".
    let backLabel: String
    let title: String
    var trailingLabel: String? = nil
    let onBack: () -> Void
    var onTrailing: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: QM.Space.s8) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(QM.iconDefault)
                    .frame(width: 24, height: 23)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to \(backLabel)")
            Text(title.uppercased())
                .font(QM.headingReference)
                .foregroundColor(QM.textAction)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            if let trailingLabel, let onTrailing {
                Button(action: onTrailing) {
                    Text(trailingLabel)
                        .font(QM.labelControl)
                        .foregroundColor(QM.textSecondary)
                        .frame(minWidth: 24)
                }
                .buttonStyle(.plain)
            } else {
                // Keeps the title centred when there is no trailing action.
                Color.clear.frame(width: 24, height: 23)
            }
        }
        .frame(minHeight: 24)
        // Figma Navigation/Back Bar: an outlined card, 16 side padding, 4 above
        // and below, 1pt border/window-controls stroke, radius/window corners.
        .padding(.horizontal, QM.Space.s16)
        .padding(.vertical, QM.Space.s4)
        .background(RoundedRectangle(cornerRadius: QM.Radius.window).fill(QM.control))
        .overlay(RoundedRectangle(cornerRadius: QM.Radius.window)
            .strokeBorder(QM.borderHeader, lineWidth: 1))
    }
}

// MARK: - delete-folder-overlay

/// Figma delete-folder-overlay (499:3232): asks before a folder and all of
/// its contents are permanently deleted.
struct DeleteFolderPrompt: View {
    var title = "Are you certain you wish to delete this folder?"
    var message = "All contents within it will be permanently removed. To relocate an item, simply select it, click the folder icon, and choose the destination folder."
    let onYes: () -> Void
    let onNo: () -> Void

    var body: some View {
        VStack(spacing: QM.Space.s10) {
            VStack(spacing: QM.Space.s16) {
                Text(title)
                    .font(QM.labelSection)
                    .foregroundColor(QM.textPrimary)
                Text(message)
                    .font(QM.labelControl)
                    .foregroundColor(QM.textSecondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: QM.Space.s10) {
                SmallButton(label: "Yes", style: .control, action: onYes)
                SmallButton(label: "No", style: .cancel, action: onNo)
            }
        }
        .padding(.horizontal, QM.Space.s16)
        .padding(.vertical, QM.Space.s8)
        .qmBox(fill: QM.field, stroke: QM.borderAccentTeal, radius: QM.Radius.sm)
        .frame(maxWidth: 353)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Screen title block (Heading/Screen + body)

/// Title block on the sign-in, confirm-email and reset screens (Figma 01,
/// 11-13): centred Heading/Screen title and subtitle. Profile uses PageHeader.
struct ScreenTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(spacing: QM.Space.s4) {
            Text(title.uppercased())
                .font(QM.headingScreen)
                .foregroundColor(QM.textPrimary)
            if let subtitle {
                Text(subtitle)
                    .font(QM.bodyPrompt)
                    .foregroundColor(QM.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

/// Figma Layout/Page Header (591:315): an outlined card at the top of a
/// screen, a centred title over a subtitle. Default on Prompt, Skill and
/// Saved; Large on Profile. The copy is shown exactly as written.
struct PageHeader: View {
    enum Size { case `default`, large }
    let title: String
    let subtitle: String
    var size: Size = .default

    var body: some View {
        VStack(spacing: QM.Space.s4) {
            Text(title)
                .font(size == .large ? QM.headingReference : QM.headingTitle)
                .foregroundColor(QM.textAction)
            Text(subtitle)
                .font(size == .large ? QM.bodyPrompt : QM.labelControl)
                .foregroundColor(QM.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, QM.Space.s16)
        .padding(.vertical, QM.Space.s8)
        .qmBox(fill: QM.control, stroke: QM.borderHeader, radius: QM.Radius.window,
               lineWidth: 0.75)
        // Figma page-header frame: 16 above the card.
        .padding(.top, QM.Space.s16)
    }
}

/// Centred text link (Forgot password?, Back to Sign In, Change Password).
struct TextLink: View {
    let label: String
    var color: Color = QM.textSecondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(QM.bodyPrompt)
                .foregroundColor(color)
                .padding(QM.Space.s4)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Layout/Divider: a hairline with 10 above and below.
struct SectionDivider: View {
    var body: some View {
        Rectangle().fill(QM.borderDivider).frame(height: QM.hairline)
            .padding(.vertical, QM.Space.s10)
    }
}


// MARK: - Page heading band (Figma "Page heading")

/// Pinned under the tabs, above the scrolling body: section identifier, title,
/// description, left aligned. Replaces the centred PageHeader card.
struct ScreenHeading: View {
    let tab: AppTab

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s8) {
            Text(tab.identifier)
                .font(QM.labelControl)
                .tracking(1)
                .foregroundColor(QM.textAction)
            Text(tab.heading)
                .font(QM.headingDisplay)
                .foregroundColor(QM.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(tab.headingDescription)
                .font(QM.bodyReference)
                .foregroundColor(QM.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, QM.Space.s20)
        .padding(.top, QM.Space.s16)
        .padding(.bottom, QM.Space.s12)
    }
}

// MARK: - System footer (Figma "System footer")

struct ScreenFooter: View {
    var body: some View {
        HStack(spacing: QM.Space.s8) {
            Text("PG-13 / PROMPTS + SKILLS")
                .font(QM.labelControl)
                .foregroundColor(QM.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, QM.Space.s16)
        .padding(.vertical, QM.Space.s12)
        .frame(maxWidth: .infinity)
        .background(QM.field)
        .overlay(alignment: .top) {
            Rectangle().fill(QM.borderInk).frame(height: QM.stroke)
        }
    }
}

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
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(label.uppercased())
                    .font(QM.wbButton).tracking(1)
                    .foregroundColor(isEnabled ? QM.textPrimary : QM.textSecondary)
                    .lineLimit(1)
                    .opacity(isLoading ? 0 : 1)
                if isLoading { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, padding)
            .frame(minWidth: height, minHeight: height, maxHeight: height)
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
    var onSubmit: (() -> Void)? = nil

    var body: some View {
        ZStack(alignment: multiline ? .topLeading : .leading) {
            if text.isEmpty {
                Text(placeholder).font(QM.wbBody).foregroundColor(QM.textSecondary)
                    .lineLimit(1).allowsHitTesting(false).accessibilityHidden(true)
            }
#if os(macOS)
            if multiline {
                QMTextArea(text: $text, fontSize: 13)
            } else {
                QMTextField(placeholder: "", text: $text, fontSize: 13, onSubmit: onSubmit)
            }
#else
            TextField("", text: $text, axis: multiline ? .vertical : .horizontal)
                .font(QM.wbBody).foregroundColor(QM.textPrimary)
                .onSubmit { onSubmit?() }
#endif
        }
        .padding(.horizontal, QM.Space.s10)
        .padding(.vertical, multiline ? QM.Space.s7 : 0)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height,
               alignment: multiline ? .topLeading : .leading)
        .qmBox(fill: QM.wbCard, stroke: QM.borderInk)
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

    var body: some View {
        VStack(alignment: .leading, spacing: QM.Space.s5) {
            HStack(spacing: QM.Space.s7) {
                Text(label).font(QM.wbLabel).foregroundColor(QM.textPrimary)
                if let hint {
                    Text(hint).font(QM.wbSubtitle)
                        .foregroundColor(hintIsRequired ? QM.textAction : QM.textSecondary)
                }
            }
            .accessibilityHidden(true)
            WBInput(placeholder: placeholder, text: $text, multiline: multiline, height: height)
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
