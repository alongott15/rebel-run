import SwiftUI

// MARK: panels

struct HoloPanel: ViewModifier {
    var hud = false
    var padding: CGFloat = 16
    var tint: Color? = nil
    @Environment(\.bladeName) private var blade

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: Theme.radiusLg, style: .continuous)
                    .fill(Theme.panel)
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: Theme.radiusLg, style: .continuous)
                                .fill(LinearGradient(colors: [tint.opacity(0.16), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: Theme.radiusLg, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            }
            .overlay {
                if hud { HudCorners(color: Theme.blade(blade)) }
            }
    }
}

/// Bracket corners that give panels a heads-up-display look.
struct HudCorners: View {
    var color: Color
    var body: some View {
        GeometryReader { g in
            let l: CGFloat = 18
            Path { p in
                p.move(to: CGPoint(x: 0, y: l)); p.addLine(to: CGPoint(x: 0, y: 6))
                p.addQuadCurve(to: CGPoint(x: 6, y: 0), control: .zero); p.addLine(to: CGPoint(x: l, y: 0))
                p.move(to: CGPoint(x: g.size.width, y: g.size.height - l)); p.addLine(to: CGPoint(x: g.size.width, y: g.size.height - 6))
                p.addQuadCurve(to: CGPoint(x: g.size.width - 6, y: g.size.height), control: CGPoint(x: g.size.width, y: g.size.height))
                p.addLine(to: CGPoint(x: g.size.width - l, y: g.size.height))
            }
            .stroke(color.opacity(0.85), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .shadow(color: color.opacity(0.6), radius: 4)
        }
        .allowsHitTesting(false)
    }
}

extension View {
    func holo(hud: Bool = false, padding: CGFloat = 16, tint: Color? = nil) -> some View {
        modifier(HoloPanel(hud: hud, padding: padding, tint: tint))
    }

    /// Standard screen chrome: space background, dark nav bar.
    func screen(_ title: String? = nil) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(SpaceBackground())
            .toolbarBackground(Theme.space0.opacity(0.85), for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .navigationTitle(title ?? "")
            .navigationBarTitleDisplayMode(title == nil ? .inline : .large)
    }
}

// MARK: text

struct Kicker: View {
    var text: String
    var color: Color = Theme.textDim
    init(_ text: String, color: Color = Theme.textDim) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased())
            .font(AppFont.kicker(12))
            .tracking(1.4)
            .foregroundStyle(color)
    }
}

struct SectionHeader: View {
    var title: String
    var trailing: AnyView? = nil
    init(_ title: String) { self.title = title }
    init<T: View>(_ title: String, @ViewBuilder trailing: () -> T) { self.title = title; self.trailing = AnyView(trailing()) }
    var body: some View {
        HStack {
            Text(title).font(AppFont.display(19, .bold, relativeTo: .headline)).foregroundStyle(Theme.text)
            Spacer()
            trailing
        }
        .padding(.top, 6)
    }
}

// MARK: buttons

struct BladeButtonStyle: ButtonStyle {
    var kind: Kind = .primary
    enum Kind { case primary, secondary, ghost, danger, gold }
    @Environment(\.bladeName) private var blade
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let accent = Theme.blade(blade)
        let fg: Color, bg: Color, stroke: Color
        switch kind {
        case .primary: fg = Theme.bladeInk(blade); bg = accent; stroke = accent
        case .gold: fg = Color(hex: "#1c1400"); bg = Theme.gold; stroke = Theme.gold
        case .secondary: fg = accent; bg = accent.opacity(0.10); stroke = accent.opacity(0.55)
        case .ghost: fg = Theme.text; bg = Color.white.opacity(0.04); stroke = Theme.lineStrong
        case .danger: fg = Theme.danger; bg = Theme.danger.opacity(0.10); stroke = Theme.danger.opacity(0.55)
        }
        return configuration.label
            .font(AppFont.display(16, .bold, relativeTo: .headline))
            .tracking(0.6)
            .foregroundStyle(fg)
            .padding(.vertical, 14)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(RoundedRectangle(cornerRadius: Theme.radiusMd, style: .continuous).fill(bg))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd, style: .continuous).strokeBorder(stroke, lineWidth: 1))
            .shadow(color: (kind == .primary ? accent : kind == .gold ? Theme.gold : .clear).opacity(configuration.isPressed ? 0.2 : 0.45), radius: 14)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(enabled ? 1 : 0.45)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == BladeButtonStyle {
    static var blade: BladeButtonStyle { BladeButtonStyle(kind: .primary) }
    static var bladeSecondary: BladeButtonStyle { BladeButtonStyle(kind: .secondary) }
    static var bladeGhost: BladeButtonStyle { BladeButtonStyle(kind: .ghost) }
    static var bladeDanger: BladeButtonStyle { BladeButtonStyle(kind: .danger) }
    static var bladeGold: BladeButtonStyle { BladeButtonStyle(kind: .gold) }
}

/// A button that shows a spinner while its async action runs.
struct AsyncButton<Label: View>: View {
    var action: () async -> Void
    @ViewBuilder var label: () -> Label
    @State private var running = false

    var body: some View {
        Button {
            guard !running else { return }
            running = true
            Task { await action(); running = false }
        } label: {
            ZStack {
                label().opacity(running ? 0 : 1)
                if running { ProgressView().tint(.primary) }
            }
        }
        .disabled(running)
    }
}

// MARK: chips, bars, stats

struct Chip: View {
    var text: String
    var color: Color = Theme.textDim
    var icon: String? = nil
    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.system(size: 11, weight: .bold)) }
            Text(text).font(AppFont.display(12, .semibold, relativeTo: .caption)).tracking(0.5)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .foregroundStyle(color)
        .background(Capsule().fill(color.opacity(0.12)))
        .overlay(Capsule().strokeBorder(color.opacity(0.4), lineWidth: 1))
    }
}

/// A glowing "blade" progress bar.
struct BladeBar: View {
    var value: Double
    var color: Color? = nil
    var height: CGFloat = 8
    @Environment(\.bladeName) private var blade

    var body: some View {
        let c = color ?? Theme.blade(blade)
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.07))
                Capsule()
                    .fill(LinearGradient(colors: [c.opacity(0.75), c, .white.opacity(0.9)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, g.size.width * CGFloat(min(1, max(0, value)))))
                    .shadow(color: c.opacity(0.8), radius: 6)
                    .opacity(value <= 0 ? 0 : 1)
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.8), value: value)
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}

struct StatTile: View {
    var label: String
    var value: String
    var unit: String? = nil
    var color: Color = Theme.text
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Kicker(label)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(AppFont.display(24, .bold, relativeTo: .title2)).foregroundStyle(color)
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                if let unit { Text(unit).font(AppFont.body(13, .medium)).foregroundStyle(Theme.textDim) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct RingGauge: View {
    var value: Double
    var color: Color
    var lineWidth: CGFloat = 10
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, value)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.7), radius: 6)
        }
        .animation(.easeOut(duration: 0.9), value: value)
    }
}

// MARK: icons

enum KindIcon {
    static func symbol(_ kind: String?) -> String {
        switch kind {
        case "runwalk": return "figure.walk.motion"
        case "easy", "shakeout", "strides": return "figure.run"
        case "long": return "flame.fill"
        case "tempo": return "speedometer"
        case "intervals", "fartlek": return "bolt.fill"
        case "hills": return "mountain.2.fill"
        case "race": return "flag.checkered"
        case "strength": return "dumbbell.fill"
        case "trial": return "gauge.with.needle"
        default: return "figure.run"
        }
    }

    static func status(_ status: String) -> (icon: String, color: Color) {
        switch status {
        case "completed", "done": return ("checkmark.seal.fill", Theme.ok)
        case "partial": return ("circle.lefthalf.filled", Theme.warn)
        case "attempted": return ("circle.dotted", Theme.warn)
        case "skipped": return ("forward.fill", Theme.textFaint)
        case "missed": return ("xmark.circle", Theme.danger)
        case "today": return ("scope", Theme.gold)
        default: return ("circle", Theme.textFaint)
        }
    }
}

struct MissionRow: View {
    var mission: Mission
    var units: Units
    var today: String
    @Environment(\.bladeName) private var blade

    var body: some View {
        let status = KindIcon.status(mission.status)
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill((mission.isBoss ? Theme.danger : Theme.blade(blade)).opacity(0.14))
                Image(systemName: KindIcon.symbol(mission.kind))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(mission.isBoss ? Theme.danger : Theme.blade(blade))
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(mission.title).font(AppFont.body(16, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text("\(Fmt.relativeDay(mission.date, today: today)) · \(Fmt.missionTarget(mission, units))")
                    .font(AppFont.body(13)).foregroundStyle(Theme.textDim).lineLimit(1)
            }
            Spacer(minLength: 4)
            Image(systemName: status.icon).foregroundStyle(status.color).font(.system(size: 18))
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(mission.title), \(Fmt.relativeDay(mission.date, today: today)), \(mission.status)")
    }
}

// MARK: states

struct LoadingView: View {
    var text = "Scanning the galaxy…"
    var body: some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large).tint(Theme.text)
            Text(text).font(AppFont.body(14)).foregroundStyle(Theme.textDim)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

struct ErrorStateView: View {
    var error: Error
    var retry: (() async -> Void)?
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "antenna.radiowaves.left.and.right.slash").font(.system(size: 34)).foregroundStyle(Theme.warn)
            Text(error.localizedDescription).font(AppFont.body(15)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            if let retry {
                AsyncButton(action: retry) { Text("Try again") }.buttonStyle(.bladeSecondary).frame(maxWidth: 220)
            }
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct EmptyStateView: View {
    var icon: String
    var title: String
    var text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 34)).foregroundStyle(Theme.textDim)
            Text(title).font(AppFont.display(18)).foregroundStyle(Theme.text)
            Text(text).font(AppFont.body(14)).foregroundStyle(Theme.textDim).multilineTextAlignment(.center)
        }
        .padding(30)
        .frame(maxWidth: .infinity)
    }
}

// MARK: form fields

struct FieldLabel: View {
    var text: String
    var body: some View { Kicker(text).padding(.leading, 2) }
}

struct HoloField: ViewModifier {
    @FocusState private var focused: Bool
    @Environment(\.bladeName) private var blade
    func body(content: Content) -> some View {
        content
            .font(AppFont.body(17))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .background(RoundedRectangle(cornerRadius: Theme.radiusMd, style: .continuous).fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd, style: .continuous)
                .strokeBorder(focused ? Theme.blade(blade).opacity(0.8) : Theme.lineStrong, lineWidth: 1))
            .focused($focused)
    }
}

extension View {
    func holoField() -> some View { modifier(HoloField()) }

    /// Adds a "Done" button above the keyboard (number pads have no return key).
    func keyboardDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                .font(AppFont.body(16, .semibold))
            }
        }
    }
}

/// A row of 1…n tappable rating pills (RPE, check-in scales).
struct ScalePicker: View {
    var range: ClosedRange<Int>
    @Binding var value: Int?
    var color: (Int) -> Color
    var label: (Int) -> String = { "\($0)" }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(range), id: \.self) { n in
                let on = value == n
                Button {
                    value = n
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    Text(label(n))
                        .font(AppFont.display(15, .bold))
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .foregroundStyle(on ? Theme.space0 : Theme.text)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? color(n) : Color.white.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(color(n).opacity(on ? 1 : 0.35)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label(n))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

enum RPE {
    static func color(_ n: Int) -> Color {
        switch n {
        case ...3: return Theme.ok
        case 4...6: return Theme.warn
        default: return Theme.danger
        }
    }
    static func label(_ n: Int) -> String {
        switch n {
        case 1...2: return "Very easy"
        case 3...4: return "Easy"
        case 5...6: return "Moderate"
        case 7...8: return "Hard"
        default: return "All out"
        }
    }
}

// MARK: toasts

struct Toast: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var isError: Bool
}

struct ToastOverlay: View {
    var toast: Toast?
    var body: some View {
        VStack {
            if let toast {
                HStack(spacing: 10) {
                    Image(systemName: toast.isError ? "exclamationmark.triangle.fill" : "info.circle.fill")
                        .foregroundStyle(toast.isError ? Theme.danger : Theme.ok)
                    Text(toast.text).font(AppFont.body(15, .medium)).foregroundStyle(Theme.text)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Capsule().fill(Theme.panelStrong))
                .overlay(Capsule().strokeBorder(Theme.lineStrong))
                .shadow(color: .black.opacity(0.5), radius: 16, y: 6)
                .transition(.move(edge: .top).combined(with: .opacity))
                .padding(.top, 8)
                .accessibilityAddTraits(.isStaticText)
            }
            Spacer()
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: toast)
        .allowsHitTesting(false)
    }
}
