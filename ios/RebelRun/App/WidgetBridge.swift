import Foundation
import WidgetKit

/// Keeps the Home and Lock Screen widgets in step with the dashboard.
@MainActor
enum WidgetBridge {
    static let bladeHex = ["emerald": "#4dff9a", "violet": "#b98bff", "amber": "#ffc94d", "crimson": "#ff4d64",
                           "solar": "#ffe9a8", "nebula": "#ff5fd2", "frost": "#d6f3ff"]

    static func kind(of m: Mission) -> String {
        if m.isTrial { return "trial" }
        if m.isForge { return "forge" }
        if m.kind == "strength" { return "strength" }
        return m.isBoss ? "boss" : "run"
    }

    static func brief(_ m: Mission, units: Units) -> WidgetSnapshot.Mission {
        WidgetSnapshot.Mission(title: m.title, kind: kind(of: m), detail: Fmt.missionTarget(m, units),
                               done: m.isDone || m.status == "skipped")
    }

    /// Today's lead mission: an open run or Forge session first, then anything else planned for today.
    static func snapshot(_ d: Dashboard, units: Units, blade: String) -> WidgetSnapshot {
        let today = d.todayMissions
        let lead = today.first { !$0.isDone && $0.status != "skipped" && ($0.isRun || $0.isForge) }
            ?? today.first { !$0.isDone && $0.status != "skipped" }
            ?? today.first
        let next = d.nextMission.flatMap { $0.date == d.today ? nil : $0 }
        return WidgetSnapshot(
            updatedAt: Date(),
            day: d.today,
            mission: lead.map { brief($0, units: units) },
            next: next.map { brief($0, units: units) },
            nextDate: next?.date,
            steps: d.steps?.today.steps,
            stepGoal: d.steps?.today.goal ?? d.steps?.goal,
            streakWeeks: d.game.streak.current,
            rank: d.game.rank.name,
            bladeHex: bladeHex[blade] ?? "#49e6ff"
        )
    }

    static func update(_ d: Dashboard, units: Units, blade: String) {
        guard SharedStore.available else { return }
        let snap = snapshot(d, units: units, blade: blade)
        if SharedStore.read().map({ sameContent($0, snap) }) == true { return }
        SharedStore.write(snap)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func clear() {
        guard SharedStore.available else { return }
        SharedStore.clear()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func sameContent(_ a: WidgetSnapshot, _ b: WidgetSnapshot) -> Bool {
        var a = a
        a.updatedAt = b.updatedAt
        return a == b
    }
}
