import { describe, expect, it } from "vitest";
import { defaultVariant, forgeSessionLink, isForgeMission, swapSteps } from "./forge";
import type { LadderRung, RoutineStep } from "./types";

const rung = (level: number, per_side = false): LadderRung => ({
  code: `sq${level}`, name: `Squat ${level}`, cue: `cue ${level}`, per_side, jump: false, level,
});
const ladder = [rung(1), rung(2), rung(3), rung(4, true), rung(5), rung(6)];

const work = (level: number, extra: Partial<RoutineStep> = {}): RoutineStep => ({
  type: "work", exercise: `sq${level}`, name: `Squat ${level}`, cue: `cue ${level}`, seconds: 40, side: null,
  round: 1, rounds: 3, pattern: "squat", level, offset: 0, easier: null, harder: null, ...extra,
});
const rest: RoutineStep = { type: "rest", exercise: "x", name: "Rest", cue: "", seconds: 20, side: null, round: 1, rounds: 3 };

describe("forge helpers", () => {
  it("recognises Forge missions", () => {
    expect(isForgeMission({ kind: "trial", structure: { type: "trial" } })).toBe(true);
    expect(isForgeMission({ kind: "strength", structure: { type: "forge" } })).toBe(true);
    expect(isForgeMission({ kind: "strength", structure: null })).toBe(false);
    expect(isForgeMission({ kind: "easy", structure: null })).toBe(false);
  });

  it("links a mission to its routine", () => {
    expect(forgeSessionLink({ id: "w1", structure: { routine: "forge_lower" } })).toBe("/forge/session/forge_lower?workout=w1");
    expect(forgeSessionLink({ id: "w2", structure: null })).toBe("/forge/session/forge_full_a?workout=w2");
  });

  it("suggests a push-up version from the push level", () => {
    expect([1, 2, 3, 4, 6].map(defaultVariant)).toEqual(["wall", "incline", "knee", "full", "full"]);
  });

  it("swaps the current and remaining steps of one pattern, not earlier ones", () => {
    const steps = [work(2), rest, work(2), rest, work(1, { pattern: "push" }), work(2)];
    const out = swapSteps(steps, 2, "squat", 1, ladder);
    expect(out[0].level).toBe(2);
    expect(out[2]).toMatchObject({ level: 3, name: "Squat 3", exercise: "sq3" });
    expect(out[2].easier?.name).toBe("Squat 2");
    expect(out[2].harder?.name).toBe("Squat 4");
    expect(out[4].level).toBe(1); // other pattern untouched
    expect(out[5].level).toBe(3);
  });

  it("clamps at the ends of the ladder and handles per-side moves", () => {
    expect(swapSteps([work(1)], 0, "squat", -1, ladder)[0].level).toBe(1);
    expect(swapSteps([work(6)], 0, "squat", 1, ladder)[0].level).toBe(6);
    const toSided = swapSteps([work(3)], 0, "squat", 1, ladder)[0];
    expect(toSided.cue).toContain("Switch sides halfway");
    const fromSided = swapSteps([work(4, { side: "left" })], 0, "squat", 1, ladder)[0];
    expect(fromSided.side).toBeNull();
  });
});
