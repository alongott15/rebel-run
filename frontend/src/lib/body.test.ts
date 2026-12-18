import { describe, expect, it } from "vitest";
import { kg, PACES, rateLabel, trendWord } from "./body";
import { CREW, metCharacters } from "./crew";

describe("weight journey helpers", () => {
  it("labels the weekly rate without false precision", () => {
    expect(rateLabel(null)).toMatch(/Not enough/);
    expect(rateLabel(0.02)).toBe("Holding steady");
    expect(rateLabel(-0.4)).toBe("−0.40 kg / week");
    expect(rateLabel(0.25)).toBe("+0.25 kg / week");
  });
  it("describes the trend in words for trend-only mode", () => {
    expect(trendWord(-0.3)).toBe("Descending");
    expect(trendWord(0)).toBe("Steady");
    expect(trendWord(0.3)).toBe("Climbing");
    expect(kg(81.234)).toBe("81.2");
    expect(kg(null)).toBe("—");
  });
  it("offers only safe paces", () => {
    expect(Math.max(...PACES)).toBeLessThanOrEqual(0.75);
  });
  it("the galley quartermaster is part of the crew from the start", () => {
    expect(CREW.juno.faction).toBe("rebel");
    expect(metCharacters(new Set(), []).has("juno")).toBe(true);
  });
});
