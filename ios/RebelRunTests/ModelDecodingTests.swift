import XCTest
@testable import RebelRun

/// Decodes JSON captured from the real Flask API (backend/tools/export_ios_fixtures.py).
final class ModelDecodingTests: XCTestCase {
    private func fixture<T: Decodable>(_ name: String, as: T.Type = T.self) throws -> T {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"), "missing fixture \(name)")
        return try APIClient.shared.decoder.decode(T.self, from: Data(contentsOf: url))
    }

    func testUser() throws {
        let u: User = try fixture("user")
        XCTAssertEqual(u.displayName, "Fixture Pilot")
        XCTAssertEqual(u.firstName, "Fixture")
        XCTAssertFalse(u.profile.onboarded)
    }

    func testPlanAndPreview() throws {
        let p: Plan = try fixture("plan")
        XCTAssertGreaterThan(p.workouts.count, 50)
        XCTAssertEqual(p.summary.phases.first?.planet, "dunerra")
        XCTAssertNotNil(p.summary.paces)
        let preview: PlanPreview = try fixture("plan_preview")
        XCTAssertGreaterThan(preview.summary.weeks, 10)
    }

    func testDashboard() throws {
        let d: Dashboard = try fixture("dashboard")
        XCTAssertNotNil(d.plan)
        XCTAssertEqual(d.recovery.today?.sleep, 4)
        XCTAssertGreaterThan(d.game.xp, 0)
        XCTAssertFalse(Droid.message(d, name: "Fixture Pilot").isEmpty)
    }

    func testRunsAndDetail() throws {
        let list: RunList = try fixture("runs")
        XCTAssertEqual(list.runs.count, 2)
        let detail: RunDetail = try fixture("run_detail")
        XCTAssertTrue(detail.hasRoute)
        XCTAssertGreaterThan(Geo.decodePolyline(detail.route ?? "").count, 10)
        let saved: RunSaveResponse = try fixture("run_save")
        XCTAssertNotNil(saved.reward)
        XCTAssertFalse(saved.duplicate)
    }

    func testGameStatsHangarSpotifySessions() throws {
        let g: GameState = try fixture("game")
        XCTAssertEqual(g.planets.count, 6)
        let s: Stats = try fixture("stats")
        XCTAssertFalse(s.weeks.isEmpty)
        let h: Hangar = try fixture("hangar")
        XCTAssertTrue(h.items.contains { $0.code == "droid_classic" && $0.owned })
        let sp: SpotifyStatus = try fixture("spotify_status")
        XCTAssertFalse(sp.connected)
        let sess: SessionList = try fixture("sessions")
        XCTAssertEqual(sess.sessions.filter(\.current).count, 1)
        let c: CheckInResponse = try fixture("checkin")
        XCTAssertEqual(c.today?.level, "green")
    }

    func testWeightJourney() throws {
        let b: BodyState = try fixture("body")
        XCTAssertTrue(b.settings.enabled)
        XCTAssertTrue(b.settings.showNumbers)
        XCTAssertEqual(b.settings.goalWeightKg, 78)
        XCTAssertGreaterThan(b.points.count, 20)
        XCTAssertNotNil(b.trendKg)
        XCTAssertFalse(b.goal?.reached ?? true)
        let fuel = try XCTUnwrap(b.fuel)
        XCTAssertEqual(fuel.carbsG.count, 2)
        XCTAssertGreaterThan(fuel.targetKcal, 1200)
        XCTAssertFalse(fuel.tips.isEmpty)
        let w: WeighInResponse = try fixture("weigh_in")
        XCTAssertEqual(w.body.latest?.weightKg, 82.3)
        let d: Dashboard = try fixture("dashboard")
        XCTAssertEqual(d.body?.settings.enabled, true)
        XCTAssertNotNil(d.body?.fuel)
        XCTAssertEqual(BodyFmt.rate(-0.4), "−0.40 kg / week")
        XCTAssertEqual(BodyFmt.rate(0.01), "Holding steady")
        XCTAssertEqual(BodyFmt.trendWord(-0.3), "Descending")
        XCTAssertEqual(BodyFmt.parseKg("81,6"), 81.6)
    }

    func testTrainingSessions() throws {
        let list: RoutineList = try fixture("routines")
        XCTAssertTrue(list.routines.contains { $0.kind == "strength" })
        XCTAssertTrue(list.routines.contains { $0.kind == "mobility" })
        let detail: RoutineDetail = try fixture("routine_detail")
        XCTAssertEqual(detail.routine.code, "strength_a")
        XCTAssertFalse(detail.steps.isEmpty)
        XCTAssertEqual(SessionEngine.cue(detail.steps[0]), "\(detail.steps[0].name). \(detail.steps[0].cue)")
        let saved: SessionSaveResponse = try fixture("session_save")
        XCTAssertEqual(saved.reward?.xpGained, 15)
        let history: TrainingSessionList = try fixture("training_sessions")
        XCTAssertEqual(history.counts.mobility, 1)
        XCTAssertEqual(history.sessions.first?.routine, "nimbara_flow")
    }

    @MainActor
    func testSessionEngineProgress() throws {
        let detail: RoutineDetail = try fixture("routine_detail")
        let engine = SessionEngine(routine: detail.routine, steps: detail.steps)
        XCTAssertEqual(engine.stage, .ready)
        XCTAssertEqual(engine.left, detail.steps[0].seconds)
        XCTAssertEqual(engine.progress, 0, accuracy: 0.0001)
        XCTAssertEqual(engine.total, detail.steps.reduce(0) { $0 + $1.seconds })
    }

    func testForgeState() throws {
        let pitch: ForgeState = try fixture("forge_pitch")
        XCTAssertFalse(pitch.isBodyweight)
        XCTAssertNil(pitch.block)
        XCTAssertEqual(pitch.levels.count, 8)
        XCTAssertEqual(pitch.levels.first?.ladder.count, 6)
        XCTAssertEqual(pitch.trialProtocol.stepTestBpm, 96)
        XCTAssertEqual(pitch.trialProtocol.pushupVariants.map(\.code), ["wall", "incline", "knee", "full"])
        XCTAssertEqual(pitch.trialProtocol.steps.first?.type, "warmup")

        let f: ForgeState = try fixture("forge")
        XCTAssertTrue(f.isBodyweight)
        XCTAssertEqual(f.settings, ForgeSettings(days: 3, runs: 2, minutes: 30, jumps: false))
        XCTAssertEqual(f.block?.number, 1)
        let next = try XCTUnwrap(f.nextSession)
        XCTAssertTrue(next.mission.isForge)
        XCTAssertFalse(next.mission.isRun)
        XCTAssertEqual(next.routine?.program, "forge")
        XCTAssertEqual(next.routine?.moves?.isEmpty, false)
        XCTAssertEqual(ForgeFmt.routineCode(next.mission), next.routine?.code)
        let trial = try XCTUnwrap(f.nextTrial)
        XCTAssertTrue(trial.isTrial && trial.isForge && !trial.isRun && !trial.canLaunch)
        XCTAssertEqual(f.trials.first?.pushups, 14)
        XCTAssertEqual(f.trials.first?.levelsAfter["squat"], 3)
        XCTAssertEqual(f.counts.trials, 1)
    }

    func testForgeRoutineAndTrial() throws {
        let detail: RoutineDetail = try fixture("forge_routine")
        XCTAssertTrue(detail.routine.isForge)
        XCTAssertEqual(detail.steps.first?.type, "warmup")
        XCTAssertEqual(detail.steps.last?.type, "cooldown")
        let work = try XCTUnwrap(detail.steps.first { $0.type == "work" })
        XCTAssertNotNil(work.pattern)
        XCTAssertNotNil(work.level)
        XCTAssertNotNil(work.easier ?? work.harder)

        let r: TrialResult = try fixture("trial_result")
        XCTAssertTrue(r.trial.baseline)
        XCTAssertFalse(r.duplicate)
        XCTAssertEqual(r.changes.count, 8)
        XCTAssertGreaterThan(r.reward?.xpGained ?? 0, 0)
        XCTAssertEqual(ForgeFmt.defaultVariant(1), "wall")
        XCTAssertEqual(ForgeFmt.defaultVariant(3), "knee")
        XCTAssertEqual(ForgeFmt.defaultVariant(6), "full")
    }

    func testSwapMovesLaterStepsOfOnePattern() throws {
        let detail: RoutineDetail = try fixture("forge_routine")
        let f: ForgeState = try fixture("forge")
        let workIdx = try XCTUnwrap(detail.steps.firstIndex { $0.type == "work" && $0.pattern == "squat" })
        let pattern = "squat"
        let ladder = try XCTUnwrap(f.levels.first { $0.pattern == pattern }?.ladder)
        let before = try XCTUnwrap(detail.steps[workIdx].level)
        let swapped = SessionEngine.swapped(detail.steps, from: workIdx, pattern: pattern, delta: 1, ladder: ladder)
        XCTAssertEqual(swapped.count, detail.steps.count)
        for (old, new) in zip(detail.steps, swapped) where old.type == "work" && old.pattern == pattern {
            XCTAssertEqual(new.level, min(6, (old.level ?? 0) + 1))
            XCTAssertEqual(new.name, ladder[(new.level ?? 1) - 1].name)
            XCTAssertEqual(new.easier?.level, (new.level ?? 1) - 1)
        }
        for (old, new) in zip(detail.steps, swapped) where old.pattern != pattern {
            XCTAssertEqual(old, new)
        }
        XCTAssertEqual(swapped[workIdx].level, before + 1)
        // Steps before the current one stay as they were.
        let later = SessionEngine.swapped(detail.steps, from: detail.steps.count, pattern: pattern, delta: -1, ladder: ladder)
        XCTAssertEqual(later, detail.steps)
    }

    func testSteps() throws {
        let s: StepsState = try fixture("steps")
        XCTAssertEqual(s.today.steps, 8400)
        XCTAssertTrue(s.auto)
        XCTAssertNotNil(s.goal)
        XCTAssertNotNil(s.average7)
        XCTAssertFalse(s.days.isEmpty)
        let d: Dashboard = try fixture("dashboard_forge")
        XCTAssertEqual(d.steps?.today.steps, 8400)
        XCTAssertNotNil(d.week.forgePlanned)
        let marathon: Dashboard = try fixture("dashboard")
        XCTAssertFalse(marathon.isBodyweightFocus)
        XCTAssertNil(marathon.steps)
    }

    func testSoundtrackEncodesExplicitNulls() throws {
        let s = SoundtrackSettings(easy: SpotifyItem(uri: "spotify:playlist:37i9dQZF1DX8NTLI2TtZa6", name: "Run"), long: nil,
                                   quality: nil, race: nil, power: nil, autoplay: true, shuffle: false)
        let obj = try JSONSerialization.jsonObject(with: APIClient.shared.encoder.encode(s)) as? [String: Any]
        XCTAssertTrue(obj?["long"] is NSNull)
        XCTAssertEqual((obj?["easy"] as? [String: Any])?["uri"] as? String, "spotify:playlist:37i9dQZF1DX8NTLI2TtZa6")
        XCTAssertEqual(s.easy?.openURL.absoluteString, "https://open.spotify.com/playlist/37i9dQZF1DX8NTLI2TtZa6")
    }
}
