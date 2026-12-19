import ActivityKit
import SwiftUI
import WidgetKit

@main
struct RebelRunWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        RunLiveActivity()
    }
}

private func color(_ hex: String) -> Color {
    var s = hex
    if s.hasPrefix("#") { s.removeFirst() }
    var v: UInt64 = 0
    Scanner(string: s).scanHexInt64(&v)
    return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

/// Moving-time clock: counts up live while running, frozen while paused.
private struct Clock: View {
    var state: RunActivityAttributes.ContentState
    var body: some View {
        if let paused = state.pausedSeconds {
            Text(Self.format(paused))
        } else {
            Text(timerInterval: state.clockStart...Date.distantFuture, countsDown: false)
        }
    }

    static func format(_ sec: Double) -> String {
        let s = Int(sec), h = s / 3600, m = (s % 3600) / 60, r = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
    }
}

struct RunLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RunActivityAttributes.self) { context in
            let accent = color(context.attributes.bladeHex)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: context.state.pausedSeconds == nil ? "figure.run" : "pause.circle.fill")
                        .foregroundStyle(accent)
                    Text(context.attributes.missionTitle).font(.headline).lineLimit(1)
                    Spacer()
                    Text("REBEL RUN").font(.caption2.weight(.heavy)).foregroundStyle(.secondary)
                }
                HStack(alignment: .firstTextBaseline) {
                    Clock(state: context.state)
                        .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(context.state.distanceText) \(context.state.unitText)").font(.title3.weight(.semibold)).monospacedDigit()
                        Text(context.state.paceText).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                if let phase = context.state.phase {
                    HStack {
                        Text(phase.uppercased()).font(.caption.weight(.heavy)).foregroundStyle(accent)
                        Spacer()
                        if let end = context.state.phaseEndsAt, end > Date(), context.state.pausedSeconds == nil {
                            Text(timerInterval: Date()...end, countsDown: true).font(.caption.weight(.semibold)).monospacedDigit()
                        }
                    }
                }
            }
            .padding(16)
            .activityBackgroundTint(Color(red: 0.03, green: 0.04, blue: 0.09).opacity(0.92))
            .activitySystemActionForegroundColor(accent)
        } dynamicIsland: { context in
            let accent = color(context.attributes.bladeHex)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text("\(context.state.distanceText) \(context.state.unitText)").monospacedDigit()
                    } icon: {
                        Image(systemName: "figure.run").foregroundStyle(accent)
                    }
                    .font(.headline)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Clock(state: context.state).font(.headline).monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.state.phase?.uppercased() ?? context.attributes.missionTitle)
                            .font(.caption.weight(.bold)).foregroundStyle(accent).lineLimit(1)
                        Spacer()
                        Text(context.state.paceText).font(.caption).monospacedDigit()
                    }
                }
            } compactLeading: {
                Image(systemName: "figure.run").foregroundStyle(accent)
            } compactTrailing: {
                Clock(state: context.state).monospacedDigit().frame(maxWidth: 56)
            } minimal: {
                Image(systemName: "figure.run").foregroundStyle(accent)
            }
            .keylineTint(accent)
        }
    }
}
