import { describe, expect, it } from "vitest";
import { adviceDay, weekRange } from "./extras";

describe("weekly report labels", () => {
  it("labels a week inside one month and across months", () => {
    expect(weekRange("2026-12-07", "2026-12-13")).toMatch(/^7–13 \S+$/);
    expect(weekRange("2026-12-28", "2027-01-03")).toMatch(/^28 \S+ – 3 \S+$/);
  });
});

describe("heat advice day", () => {
  it("says today, tomorrow or the weekday", () => {
    expect(adviceDay("2026-12-19", "2026-12-19")).toBe("today");
    expect(adviceDay("2026-12-20", "2026-12-19")).toBe("tomorrow");
    expect(adviceDay("2026-12-31", "2026-12-30")).toBe("tomorrow");
    expect(adviceDay("2026-12-22", "2026-12-19")).not.toMatch(/today|tomorrow/);
  });
});
