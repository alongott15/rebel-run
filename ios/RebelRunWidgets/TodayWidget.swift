import SwiftUI
import WidgetKit

// Home Screen and Lock Screen widgets: today's mission, daily steps and the weekly streak.
// The app writes a small snapshot into the shared App Group whenever the dashboard loads.

struct TodayEntry: TimelineEntry {
    enum State { case ready, empty, noGroup }
    var date: Date
    var snapshot: WidgetSnapshot?
    var state: State
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: Date(), snapshot: .preview, state: .ready)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let entry = Self.entry(at: Date())
        completion(context.isPreview && entry.state != .ready ? placeholder(in: context) : entry)
    }

    /// Now, then just after midnight (yesterday's mission drops off), then ask again.
    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date()
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(86_400)
        let entries = [Self.entry(at: now), Self.entry(at: midnight.addingTimeInterval(5))]
        completion(Timeline(entries: entries, policy: .after(midnight.addingTimeInterval(3 * 3_600))))
    }

    static func entry(at date: Date) -> TodayEntry {
        guard SharedStore.available else { return TodayEntry(date: date, snapshot: nil, state: .noGroup) }
        guard let snapshot = SharedStore.read() else { return TodayEntry(date: date, snapshot: nil, state: .empty) }
        return TodayEntry(date: date, snapshot: snapshot.asOf(WidgetSnapshot.dayString(date)), state: .ready)
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RebelRunToday", provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Today's mission")
        .description("Your next mission, daily steps and weekly streak.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

private enum Look {
    static let text = Color(red: 0.914, green: 0.937, blue: 1.0)
    static let dim = Color(red: 0.639, green: 0.686, blue: 0.812)
    static let ok = Color(red: 0.302, green: 1.0, blue: 0.627)
    static let gold = Color(red: 1.0, green: 0.851, blue: 0.353)
    static let space0 = Color(red: 0.012, green: 0.016, blue: 0.043)
    static let space1 = Color(red: 0.027, green: 0.039, blue: 0.094)

    static func hex(_ hex: String) -> Color {
        var s = hex
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    static func icon(_ kind: String?) -> String {
        switch kind {
        case "run": return "figure.run"
        case "boss": return "flag.checkered"
        case "forge": return "flame.fill"
        case "trial": return "stopwatch.fill"
        case "strength": return "dumbbell.fill"
        default: return "moon.stars.fill"
        }
    }

    static func steps(_ n: Int) -> String {
        n >= 10_000 ? String(format: "%.0fk", Double(n) / 1000) : n >= 1000 ? String(format: "%.1fk", Double(n) / 1000) : "\(n)"
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: TodayEntry

    var body: some View {
        content
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Look.space1, Look.space0], startPoint: .top, endPoint: .bottom)
            }
    }

    @ViewBuilder
    private var content: some View {
        if let s = entry.snapshot, entry.state == .ready {
            switch family {
            case .accessoryInline: inline(s)
            case .accessoryCircular: circular(s)
            case .accessoryRectangular: rectangular(s)
            case .systemMedium: medium(s)
            default: small(s)
            }
        } else {
            unavailable
        }
    }

    private var message: String {
        entry.state == .noGroup
            ? "This install can't share data with widgets."
            : "Open Rebel Run to load today's mission."
    }

    @ViewBuilder
    private var unavailable: some View {
        switch family {
        case .accessoryInline:
            Label("Open Rebel Run", systemImage: "figure.run")
        case .accessoryCircular:
            ZStack { AccessoryWidgetBackground(); Image(systemName: "figure.run").font(.title3) }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("Rebel Run").font(.headline)
                Text(message).font(.caption).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "figure.run").font(.title2).foregroundStyle(Look.hex("#49e6ff"))
                Spacer(minLength: 0)
                Text("Rebel Run").font(.system(.headline, design: .rounded)).foregroundStyle(Look.text)
                Text(message).font(.caption).foregroundStyle(Look.dim).lineLimit(3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    // MARK: Home Screen

    private func small(_ s: WidgetSnapshot) -> some View {
        let accent = Look.hex(s.bladeHex)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: Look.icon(s.mission?.kind)).font(.title3).foregroundStyle(accent)
                Spacer()
                if s.streakWeeks > 0 {
                    Label("\(s.streakWeeks)", systemImage: "flame.fill").font(.caption.weight(.bold)).foregroundStyle(Look.gold)
                }
            }
            missionText(s, titleFont: .system(.headline, design: .rounded))
            Spacer(minLength: 0)
            if let p = s.stepProgress, let steps = s.steps {
                stepsBar(p, steps: steps, goal: s.stepGoal, accent: accent)
            } else if let next = s.next, let when = s.nextLabel(today: s.day) {
                Text("\(when): \(next.title)").font(.caption2).foregroundStyle(Look.dim).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ s: WidgetSnapshot) -> some View {
        let accent = Look.hex(s.bladeHex)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Label("TODAY", systemImage: Look.icon(s.mission?.kind))
                    .font(.caption2.weight(.bold)).foregroundStyle(accent)
                missionText(s, titleFont: .system(.title3, design: .rounded).weight(.semibold))
                Spacer(minLength: 0)
                if let next = s.next, let when = s.nextLabel(today: s.day) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("NEXT · \(when.uppercased())").font(.caption2.weight(.bold)).foregroundStyle(Look.dim)
                        Text(next.title).font(.caption.weight(.semibold)).foregroundStyle(Look.text).lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            VStack(spacing: 8) {
                ZStack {
                    Circle().stroke(Look.dim.opacity(0.25), lineWidth: 7)
                    Circle().trim(from: 0, to: s.stepProgress ?? 0)
                        .stroke(accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(s.steps.map(Look.steps) ?? "–").font(.system(.headline, design: .rounded)).foregroundStyle(Look.text)
                        Text("steps").font(.caption2).foregroundStyle(Look.dim)
                    }
                }
                .frame(width: 70, height: 70)
                Label("\(s.streakWeeks) wk", systemImage: "flame.fill").font(.caption2.weight(.bold)).foregroundStyle(Look.gold)
            }
        }
    }

    @ViewBuilder
    private func missionText(_ s: WidgetSnapshot, titleFont: Font) -> some View {
        if let m = s.mission {
            Text(m.title).font(titleFont).foregroundStyle(Look.text).lineLimit(2)
            if m.done {
                Label("Done", systemImage: "checkmark.circle.fill").font(.caption.weight(.semibold)).foregroundStyle(Look.ok)
            } else {
                Text(m.detail).font(.caption).foregroundStyle(Look.dim).lineLimit(1)
            }
        } else {
            Text("Rest day").font(titleFont).foregroundStyle(Look.text)
            Text(s.rank).font(.caption).foregroundStyle(Look.dim).lineLimit(1)
        }
    }

    private func stepsBar(_ p: Double, steps: Int, goal: Int?, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ProgressView(value: p).tint(p >= 1 ? Look.ok : accent)
            Text("\(steps.formatted()) / \((goal ?? 0).formatted()) steps").font(.caption2).foregroundStyle(Look.dim).lineLimit(1)
        }
    }

    // MARK: Lock Screen

    private func rectangular(_ s: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            if let m = s.mission {
                Label(m.done ? "Done today" : "Today", systemImage: m.done ? "checkmark.circle.fill" : Look.icon(m.kind))
                    .font(.caption2.weight(.semibold)).widgetAccentable()
                Text(m.title).font(.headline).lineLimit(1)
            } else if let next = s.next, let when = s.nextLabel(today: s.day) {
                Label("Next · \(when)", systemImage: Look.icon(next.kind)).font(.caption2.weight(.semibold)).widgetAccentable()
                Text(next.title).font(.headline).lineLimit(1)
            } else {
                Label("Rest day", systemImage: "moon.stars.fill").font(.caption2.weight(.semibold)).widgetAccentable()
                Text(s.rank).font(.headline).lineLimit(1)
            }
            Text(footer(s)).font(.caption).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func footer(_ s: WidgetSnapshot) -> String {
        var parts: [String] = []
        if let m = s.mission, !m.done { parts.append(m.detail) }
        if let steps = s.steps { parts.append("\(Look.steps(steps)) steps") }
        if parts.isEmpty { parts.append("\(s.streakWeeks)-week streak") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func circular(_ s: WidgetSnapshot) -> some View {
        if let p = s.stepProgress, let steps = s.steps {
            Gauge(value: p) {
                Image(systemName: "shoeprints.fill")
            } currentValueLabel: {
                Text(Look.steps(steps))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()
        } else {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: s.mission?.done == true ? "checkmark" : Look.icon(s.mission?.kind)).font(.title3)
                    if s.streakWeeks > 0 { Text("\(s.streakWeeks)w").font(.caption2.weight(.bold)) }
                }
            }
            .widgetAccentable()
        }
    }

    private func inline(_ s: WidgetSnapshot) -> some View {
        if let m = s.mission {
            return Label(m.done ? "\(m.title) · done" : "\(m.title) · \(m.detail)", systemImage: m.done ? "checkmark.circle" : Look.icon(m.kind))
        }
        if let steps = s.steps {
            return Label("Rest day · \(Look.steps(steps)) steps", systemImage: "shoeprints.fill")
        }
        return Label("Rest day · \(s.streakWeeks)-week streak", systemImage: "moon.stars.fill")
    }
}
