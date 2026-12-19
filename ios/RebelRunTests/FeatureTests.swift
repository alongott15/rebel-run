import XCTest
@testable import RebelRun

/// Weekly report, run timing, offline queue, sleep prefill, signature expiry and widgets.
final class FeatureTests: XCTestCase {
    private func fixture<T: Decodable>(_ name: String, as: T.Type = T.self) throws -> T {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"), "missing fixture \(name)")
        return try APIClient.shared.decoder.decode(T.self, from: Data(contentsOf: url))
    }

    // MARK: decoding

    func testWeeklyReport() throws {
        let r: ReportResponse = try fixture("report")
        let report = try XCTUnwrap(r.report)
        XCTAssertEqual(report.start, "2026-12-07")
        XCTAssertEqual(report.end, "2026-12-13")
        XCTAssertFalse(report.headline.isEmpty)
        XCTAssertFalse(report.lines.isEmpty)
        XCTAssertEqual(report.nextWeek.start, "2026-12-14")
        XCTAssertNotNil(Crew.get(report.speaker))
        XCTAssertEqual(ReportFormat.range(report.start, report.end), "7–13 Dec")
        XCTAssertEqual(ReportFormat.range("2026-12-28", "2027-01-03"), "28 Dec – 3 Jan")
        XCTAssertNil(ReportFormat.bodyLine(WeeklyReport.Body(weighIns: 0, direction: nil, changeKg: nil)))
        XCTAssertEqual(ReportFormat.bodyLine(WeeklyReport.Body(weighIns: 3, direction: "down", changeKg: -0.4)),
                       "3 weigh-ins · trend heading down (-0.4 kg)")
        XCTAssertEqual(ReportFormat.bodyLine(WeeklyReport.Body(weighIns: 1, direction: "flat", changeKg: nil)),
                       "1 weigh-in · trend holding steady")

        let empty = try APIClient.shared.decoder.decode(ReportResponse.self, from: Data(#"{"report": null, "first_report_on": "2026-12-20"}"#.utf8))
        XCTAssertNil(empty.report)
        XCTAssertEqual(empty.firstReportOn, "2026-12-20")
    }

    func testWeather() throws {
        let w: Weather = try fixture("weather")
        XCTAssertEqual(w.attribution.name, "Open-Meteo.com")
        XCTAssertEqual(w.location?.name, "Tel Aviv")
        let advice = try XCTUnwrap(w.advice)
        XCTAssertTrue(["ok", "warm", "hot", "danger"].contains(advice.level))
        XCTAssertEqual(advice.window.startHour, Int(advice.window.start.prefix(2)))
        XCTAssertFalse(advice.tips.isEmpty)
        XCTAssertNotNil(w.days.first { $0.date == advice.date })
        XCTAssertTrue(w.days.allSatisfy { !$0.hours.isEmpty })

        let places: WeatherPlaces = try fixture("weather_places")
        XCTAssertEqual(places.places.first?.name, "Tel Aviv")
        XCTAssertEqual(Set(places.places.map(\.id)).count, places.places.count)
        let loc: WeatherLocationResponse = try fixture("weather_location")
        XCTAssertEqual(loc.location?.name, "Tel Aviv")

        let off = try APIClient.shared.decoder.decode(Weather.self, from: Data(#"{"location": null, "days": [], "advice": null, "attribution": {"name": "Open-Meteo.com", "url": "https://open-meteo.com/"}}"#.utf8))
        XCTAssertNil(off.location)
        XCTAssertNil(off.advice)
    }

    func testWakingNoticeSkipsLocalServers() {
        XCTAssertTrue(ServerWaking.isLocal("localhost"))
        XCTAssertTrue(ServerWaking.isLocal("127.0.0.1"))
        XCTAssertTrue(ServerWaking.isLocal("macbook.local"))
        XCTAssertTrue(ServerWaking.isLocal("192.168.1.20"))
        XCTAssertFalse(ServerWaking.isLocal("rebel-run.onrender.com"))
    }

    func testHeatBands() {
        XCTAssertEqual(HeatBand.level(18), "ok")
        XCTAssertEqual(HeatBand.level(24), "warm")
        XCTAssertEqual(HeatBand.level(29.9), "hot")
        XCTAssertEqual(HeatBand.level(32), "danger")
        XCTAssertEqual(HeatBand.label("danger"), "Dangerous heat")
    }

    func testDashboardReportAndWeather() throws {
        let d: Dashboard = try fixture("dashboard")
        let teaser = try XCTUnwrap(d.report)
        XCTAssertFalse(teaser.seen)
        XCTAssertEqual(teaser.start, "2026-12-07")
        XCTAssertEqual(d.weather?.name, "Tel Aviv")
    }

    // MARK: sleep prefill

    func testSleepRating() {
        XCTAssertEqual(HealthSleep.rating(hours: 4.2), 1)
        XCTAssertEqual(HealthSleep.rating(hours: 5.5), 2)
        XCTAssertEqual(HealthSleep.rating(hours: 6), 3)
        XCTAssertEqual(HealthSleep.rating(hours: 7.9), 4)
        XCTAssertEqual(HealthSleep.rating(hours: 8), 5)
        XCTAssertEqual(HealthSleep.rating(hours: 10), 5)
    }

    func testSleepMergesOverlaps() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        func span(_ from: Double, _ to: Double) -> DateInterval {
            DateInterval(start: t0.addingTimeInterval(from * 3600), end: t0.addingTimeInterval(to * 3600))
        }
        // iPhone and Watch both record the night; a wake-up gap in between.
        let seconds = HealthSleep.mergedSeconds([span(0, 3), span(2, 4), span(4.5, 7), span(5, 6)])
        XCTAssertEqual(seconds, 6.5 * 3600, accuracy: 1)
        XCTAssertEqual(HealthSleep.mergedSeconds([]), 0)
    }

    // MARK: signature expiry

    func testProvisioningProfileParsing() throws {
        let plist: [String: Any] = [
            "ExpirationDate": Date(timeIntervalSince1970: 1_800_000_000),
            "TeamName": "Pilot",
            "Entitlements": ["com.apple.security.application-groups": ["group.com.rebelrun.app.ABCDE12345"]],
        ]
        let xml = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        // A provisioning profile wraps the plist in a binary signature envelope.
        let wrapped = Data([0x30, 0x80, 0x06, 0x09]) + xml + Data([0x00, 0x00, 0xA0, 0x82])
        let info = try XCTUnwrap(ProvisioningInfo.parse(wrapped))
        XCTAssertEqual(info.expiration, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(info.appGroups, ["group.com.rebelrun.app.ABCDE12345"])
        XCTAssertEqual(info.teamName, "Pilot")
        XCTAssertNil(ProvisioningInfo.parse(Data("not a profile".utf8)))
    }

    @MainActor
    func testExpiryReminders() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let expiry = now.addingTimeInterval(5 * 86_400)
        XCTAssertTrue(SignatureExpiry.isShortLived(expiry, now: now))
        XCTAssertFalse(SignatureExpiry.isShortLived(now.addingTimeInterval(300 * 86_400), now: now))
        XCTAssertFalse(SignatureExpiry.isShortLived(nil, now: now))
        XCTAssertEqual(SignatureExpiry.daysLeft(expiry, now: now), 5)
        XCTAssertEqual(SignatureExpiry.daysLeft(now.addingTimeInterval(3_600), now: now), 0)

        let reminders = SignatureExpiry.reminders(expiration: expiry, now: now)
        XCTAssertEqual(reminders.count, 2)
        XCTAssertEqual(reminders[0].date, expiry.addingTimeInterval(-86_400))
        XCTAssertEqual(reminders[1].date, expiry.addingTimeInterval(-3 * 3_600))
        XCTAssertTrue(reminders.allSatisfy { $0.id.hasPrefix("signature-expiry-") })
        // Twelve hours before expiry only the three-hour warning is still ahead.
        XCTAssertEqual(SignatureExpiry.reminders(expiration: expiry, now: expiry.addingTimeInterval(-12 * 3_600)).count, 1)
        XCTAssertTrue(SignatureExpiry.reminders(expiration: expiry, now: expiry).isEmpty)
        XCTAssertTrue(SignatureExpiry.describe(expiry, now: now).contains("in 5 days"))
        XCTAssertTrue(SignatureExpiry.describe(expiry, now: expiry.addingTimeInterval(10)).hasPrefix("Expired"))
    }

    // MARK: offline queue

    func testOutboxOutcomes() {
        XCTAssertEqual(Outbox.outcome(for: APIError.network), .stop)
        XCTAssertEqual(Outbox.outcome(for: APIError.server(status: 503, code: "x", message: "")), .stop)
        XCTAssertEqual(Outbox.outcome(for: APIError.server(status: 401, code: "x", message: "")), .stop)
        XCTAssertEqual(Outbox.outcome(for: APIError.server(status: 429, code: "x", message: "")), .stop)
        XCTAssertEqual(Outbox.outcome(for: APIError.server(status: 400, code: "invalid", message: "")), .drop)
        XCTAssertEqual(Outbox.outcome(for: APIError.server(status: 404, code: "not_found", message: "")), .drop)
        XCTAssertEqual(Outbox.outcome(for: APIError.decoding("x")), .drop)
        XCTAssertEqual(Outbox.outcome(for: URLError(.timedOut)), .stop)
    }

    @MainActor
    func testOutboxPersistsAndDeduplicates() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("outbox-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let box = Outbox(fileURL: url)
        box.enqueue(kind: "session", path: "/sessions", json: ["client_id": "a1", "kind": "strength"], userId: "u1")
        box.enqueue(kind: "session", path: "/sessions", json: ["client_id": "a1", "kind": "strength"], userId: "u1")
        box.enqueue(kind: "trial", path: "/forge/trials", json: ["client_id": "b2", "pushups": 12], userId: "u1")
        box.enqueue(kind: "run", path: "/runs", json: ["no_client_id": true], userId: "u1")
        box.enqueue(kind: "run", path: "/runs", json: ["client_id": "c3"], userId: "u2")
        XCTAssertEqual(box.count(for: "u1"), 2)
        XCTAssertEqual(box.count(for: "u2"), 1)
        XCTAssertEqual(box.count(for: nil), 0)

        let reloaded = Outbox(fileURL: url)
        XCTAssertEqual(reloaded.items, box.items)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: reloaded.items[1].body) as? [String: Any])
        XCTAssertEqual(body["pushups"] as? Int, 12)
        reloaded.clear()
        XCTAssertEqual(Outbox(fileURL: url).items.count, 0)
    }

    // MARK: widgets

    func testWidgetSnapshotRollsOver() {
        var s = WidgetSnapshot.preview
        s.day = "2026-12-19"
        s.nextDate = "2026-12-21"
        XCTAssertEqual(s.asOf("2026-12-19"), s)
        XCTAssertEqual(s.nextLabel(today: "2026-12-19"), "Monday")
        XCTAssertEqual(s.nextLabel(today: "2026-12-20"), "Tomorrow")

        let sunday = s.asOf("2026-12-20")
        XCTAssertNil(sunday.mission)
        XCTAssertNil(sunday.steps)
        XCTAssertEqual(sunday.next, s.next)

        let monday = s.asOf("2026-12-21")
        XCTAssertEqual(monday.mission, s.next)
        XCTAssertNil(monday.next)
        XCTAssertEqual(monday.streakWeeks, s.streakWeeks)

        XCTAssertNil(s.asOf("2026-12-22").mission)
        XCTAssertEqual(WidgetSnapshot.preview.stepProgress ?? 0, 6420.0 / 8000.0, accuracy: 0.001)
        var noGoal = s
        noGoal.stepGoal = nil
        XCTAssertNil(noGoal.stepProgress)
        XCTAssertEqual(WidgetSnapshot.dayString(Fmt.parseDate("2026-03-05")), "2026-03-05")
    }

    @MainActor
    func testWidgetSnapshotFromDashboard() throws {
        let d: Dashboard = try fixture("dashboard")
        let s = WidgetBridge.snapshot(d, units: .km, blade: "emerald")
        XCTAssertEqual(s.day, d.today)
        XCTAssertEqual(s.bladeHex, "#4dff9a")
        XCTAssertEqual(s.rank, d.game.rank.name)
        XCTAssertEqual(s.streakWeeks, d.game.streak.current)
        XCTAssertEqual(s.mission?.title, d.todayMissions.first?.title)
        if let next = d.nextMission, next.date != d.today {
            XCTAssertEqual(s.next?.title, next.title)
            XCTAssertEqual(s.nextDate, next.date)
        }
        XCTAssertEqual(WidgetBridge.snapshot(d, units: .km, blade: "unknown").bladeHex, "#49e6ff")
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self, from: data), s)
    }
}
