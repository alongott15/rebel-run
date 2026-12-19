import CoreLocation
import XCTest
@testable import RebelRun

final class FormatTests: XCTestCase {
    func testClockAndPace() {
        XCTAssertEqual(Fmt.clock(0), "0:00")
        XCTAssertEqual(Fmt.clock(65), "1:05")
        XCTAssertEqual(Fmt.clock(3725), "1:02:05")
        XCTAssertEqual(Fmt.pace(372, .km), "6:12")
        XCTAssertEqual(Fmt.pace(372, .mi), "9:59")
        XCTAssertEqual(Fmt.pace(nil, .km), "—:—")
        XCTAssertEqual(Fmt.pace(0, .km), "—:—")
    }

    func testDistances() {
        XCTAssertEqual(Fmt.dist(5, .km), "5.0")
        XCTAssertEqual(Fmt.distShort(5, .km), "5")
        XCTAssertEqual(Fmt.distShort(12.5, .km), "12.5")
        XCTAssertEqual(Fmt.dist(42.195, .mi), "26.2")
        XCTAssertEqual(Fmt.dist(123.4, .km), "123")
        XCTAssertEqual(Fmt.toKm(1, .mi), 1.609344, accuracy: 1e-9)
    }

    func testDates() {
        XCTAssertEqual(Fmt.addDays("2026-12-30", 3), "2027-01-02")
        XCTAssertEqual(Fmt.weekdayIndex("2026-11-30"), 0) // Monday
        XCTAssertEqual(Fmt.weekdayIndex("2026-11-29"), 6) // Sunday
        XCTAssertEqual(Fmt.relativeDay("2026-11-29", today: "2026-11-28"), "Tomorrow")
        XCTAssertNotNil(Fmt.timestamp("2026-05-01T07:30:00"))
        XCTAssertNotNil(Fmt.timestamp("2026-05-01T07:30:00.123+00:00"))
    }

    func testParseClock() {
        XCTAssertEqual(parseClock("32:00"), 1920)
        XCTAssertEqual(parseClock("4:30:00"), 16200)
        XCTAssertNil(parseClock("abc"))
        XCTAssertNil(parseClock(""))
    }

    func testServerAddressValidation() {
        XCTAssertEqual(APIClient.normalise("rebel.example.com")?.absoluteString, "https://rebel.example.com")
        XCTAssertEqual(APIClient.normalise("https://rebel.example.com/app?x=1")?.absoluteString, "https://rebel.example.com")
        XCTAssertEqual(APIClient.normalise("http://localhost:5000")?.absoluteString, "http://localhost:5000")
        XCTAssertNil(APIClient.normalise("http://rebel.example.com"), "plain http only allowed for local servers")
        XCTAssertNil(APIClient.normalise("ftp://x"))
        XCTAssertNil(APIClient.normalise("   "))
    }
}

final class IntervalTests: XCTestCase {
    private let runWalk = Structure(type: "intervals", warmupSec: 300, cooldownSec: 300, reps: 3,
                                    segments: [Segment(kind: "run", sec: 60), Segment(kind: "walk", sec: 90)])

    func testTimelineSkipsTrailingRecovery() {
        let tl = Intervals.timeline(runWalk)
        XCTAssertEqual(tl.map(\.kind), ["warmup", "run", "walk", "run", "walk", "run", "cooldown", "free"])
        XCTAssertEqual(tl.first?.label, "Warm-up walk")
        XCTAssertEqual(tl.last?.end, nil)
        XCTAssertEqual(tl[6].start, 300 + 60 * 3 + 90 * 2)
    }

    func testPhaseLookupAndCues() {
        let tl = Intervals.timeline(runWalk)
        let p = Intervals.phase(at: 330, in: tl)
        XCTAssertEqual(p?.phase.kind, "run")
        XCTAssertEqual(p?.remaining ?? 0, 30, accuracy: 0.001)
        XCTAssertEqual(Intervals.cue(tl[1]), "Run for 1 minute. Rep 1 of 3")
        XCTAssertEqual(Intervals.cue(tl[2]), "Walk for 1 minute 30 seconds")
        XCTAssertEqual(Intervals.phase(at: 99_999, in: tl)?.phase.kind, "free")
        XCTAssertTrue(Intervals.timeline(nil).isEmpty)
        XCTAssertTrue(Intervals.timeline(Structure(type: "tempo")).isEmpty)
    }
}

final class GeoTests: XCTestCase {
    func testPolylineDecode() {
        let pts = Geo.decodePolyline("_p~iF~ps|U_ulLnnqC_mqNvxq`@")
        XCTAssertEqual(pts.count, 3)
        XCTAssertEqual(pts[0].latitude, 38.5, accuracy: 1e-5)
        XCTAssertEqual(pts[0].longitude, -120.2, accuracy: 1e-5)
        XCTAssertEqual(pts[2].latitude, 43.252, accuracy: 1e-5)
        XCTAssertEqual(pts[2].longitude, -126.453, accuracy: 1e-5)
    }

    func testHaversine() {
        // One degree of latitude ≈ 111.2 km
        XCTAssertEqual(Geo.haversine(0, 0, 1, 0), 111_195, accuracy: 50)
    }
}

final class TrackerTests: XCTestCase {
    func testFilterRejectsInaccurateJitterAndSpikes() {
        XCTAssertNil(RunTracker.accept(prev: nil, lat: 32, lon: 34, t: 0, accuracy: 45), "inaccurate fix")
        XCTAssertEqual(RunTracker.accept(prev: nil, lat: 32, lon: 34, t: 0, accuracy: 5), 0)
        let p = TrackPoint(lat: 32, lon: 34, t: 0)
        XCTAssertNil(RunTracker.accept(prev: p, lat: 32.00001, lon: 34, t: 1000, accuracy: 5), "sub-accuracy jitter")
        XCTAssertNil(RunTracker.accept(prev: p, lat: 32.001, lon: 34, t: 1000, accuracy: 5), "111 m in 1 s is a spike")
        let d = RunTracker.accept(prev: p, lat: 32.0001, lon: 34, t: 4000, accuracy: 5)
        XCTAssertEqual(d ?? 0, 11.1, accuracy: 0.2)
    }

    func testRollingPace() {
        // 3 m/s for 30 s → ~333 s/km
        let seg = (0...10).map { TrackPoint(lat: 32 + Double($0) * 9 / 111_195, lon: 34, t: $0 * 3000) }
        XCTAssertEqual(RunTracker.rollingPace(seg) ?? 0, 333.6, accuracy: 3)
        XCTAssertNil(RunTracker.rollingPace(Array(seg.prefix(2))))
    }

    func testTrackPointCompactEncoding() throws {
        let pts = [TrackPoint(lat: 1.5, lon: 2.5, t: 1000, alt: 12.34), TrackPoint(lat: 1, lon: 2, t: 2000)]
        let data = try JSONEncoder().encode(pts)
        XCTAssertEqual(String(data: data, encoding: .utf8), "[[1.5,2.5,1000,12.3],[1,2,2000]]")
        let back = try JSONDecoder().decode([TrackPoint].self, from: data)
        XCTAssertEqual(back[1], pts[1])
        XCTAssertEqual(back[0].alt ?? 0, 12.3, accuracy: 0.001)
    }

    func testMovingTimeExcludesPauses() {
        let t = RunTracker()
        t.setGPSEnabled(false)
        let start = Date(timeIntervalSince1970: 1_000_000)
        t.start(mission: nil, now: start)
        t.pause(now: start.addingTimeInterval(600))
        t.resume(now: start.addingTimeInterval(900))
        t.finish(now: start.addingTimeInterval(1500))
        XCTAssertEqual(t.movingSec(), 1200, accuracy: 0.001)
        XCTAssertEqual(t.elapsedSec(), 1500, accuracy: 0.001)
        XCTAssertEqual(t.snap.segments.count, 2)
        t.discard()
        XCTAssertNil(TrackerStore.load())
    }
}

final class CrewTests: XCTestCase {
    func testCastLoadsFromBundle() {
        XCTAssertEqual(Crew.all.count, 15)
        XCTAssertEqual(Crew.get("brakka")?.planet, "forge")
        XCTAssertEqual(Crew.get("juno")?.name, "Quartermaster Juno Pell")
        XCTAssertTrue(Crew.met(reached: [], seen: []).contains("juno"))
        XCTAssertEqual(Crew.ally(of: "dunerra")?.code, "sabo")
        XCTAssertEqual(Crew.boss(of: "aurelia")?.code, "vane")
        XCTAssertEqual(Crew.planetOrder.first, "dunerra")
        XCTAssertEqual(Crew.fill("Hello {name}", name: "Han Runner"), "Hello Han")
    }

    func testStoryOrder() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "dashboard", withExtension: "json"))
        let d = try APIClient.shared.decoder.decode(Dashboard.self, from: Data(contentsOf: url))
        XCTAssertEqual(Crew.nextStoryEvent(d, seen: [], name: "Pilot")?.code, "intro")
        XCTAssertEqual(Crew.nextStoryEvent(d, seen: ["intro"], name: "Pilot")?.code, "arrive_dunerra")
        XCTAssertNil(Crew.nextStoryEvent(d, seen: ["intro", "arrive_dunerra"], name: "Pilot"))
        let met = Crew.met(reached: ["dunerra"], seen: [])
        XCTAssertTrue(met.isSuperset(of: ["bx42", "vela", "vane", "sabo", "grusk"]))
        XCTAssertFalse(met.contains("kiri"))
    }

    func testForgeStory() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "dashboard_forge", withExtension: "json"))
        let d = try APIClient.shared.decoder.decode(Dashboard.self, from: Data(contentsOf: url))
        XCTAssertTrue(d.isBodyweightFocus)
        let arrive = Crew.nextStoryEvent(d, seen: ["intro"], name: "Pilot")
        XCTAssertEqual(arrive?.code, "arrive_forge")
        XCTAssertEqual(arrive?.speaker.code, "brakka")
        XCTAssertNil(arrive?.intercept)
        XCTAssertNil(Crew.nextStoryEvent(d, seen: ["intro", "arrive_forge"], name: "Pilot"))
        XCTAssertTrue(Crew.met(reached: [], seen: ["arrive_forge"]).contains("brakka"))
        XCTAssertFalse(Crew.met(reached: [], seen: []).contains("brakka"))
    }

    func testSoundtrackSlots() {
        XCTAssertEqual(SoundtrackSlot.forKind("long"), .long)
        XCTAssertEqual(SoundtrackSlot.forKind("hills"), .quality)
        XCTAssertEqual(SoundtrackSlot.forKind("runwalk"), .easy)
        XCTAssertEqual(SoundtrackSlot.forKind(nil), .easy)
    }
}

final class AuthPlumbingTests: XCTestCase {
    func testBase64URL() {
        let d = Data([0xfb, 0xff, 0x00, 0x10])
        XCTAssertEqual(Base64URL.encode(d), "-_8AEA")
        XCTAssertEqual(Base64URL.decode("-_8AEA"), d)
    }

    func testSpotifyCallbackParsing() {
        XCTAssertEqual(SpotifyAuth.parse(URL(string: "rebelrun://spotify?result=connected")!), .connected)
        XCTAssertEqual(SpotifyAuth.parse(URL(string: "rebelrun://spotify?result=denied")!), .denied)
        XCTAssertEqual(SpotifyAuth.parse(URL(string: "rebelrun://evil?result=connected")!), .error)
        XCTAssertEqual(SpotifyAuth.parse(URL(string: "https://spotify?result=connected")!), .error)
    }

    func testCookieJarKeepsOnlyRebelRunCookies() throws {
        let jar = CookieJar()
        let url = URL(string: "https://rebel.example.com/api/auth/login")!
        jar.bind(to: url)
        jar.clear()
        let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
            "Set-Cookie": "__Host-rebelrun_session=abc; Path=/; Secure; HttpOnly; SameSite=Lax",
        ])!
        jar.update(from: resp, url: url)
        let resp2 = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
            "Set-Cookie": "__Host-rebelrun_csrf=tok123; Path=/; Secure; SameSite=Strict",
        ])!
        jar.update(from: resp2, url: url)
        let resp3 = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
            "Set-Cookie": "tracker=1; Path=/",
        ])!
        jar.update(from: resp3, url: url)
        XCTAssertTrue(jar.hasSession)
        XCTAssertEqual(jar.csrfToken, "tok123")
        XCTAssertFalse(jar.cookieHeader?.contains("tracker") ?? true)
        // Moving to a different server drops the old cookies.
        jar.bind(to: URL(string: "https://other.example.com")!)
        XCTAssertFalse(jar.hasSession)
    }
}
