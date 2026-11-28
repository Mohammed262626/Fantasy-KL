// Unit tests for the pure scoring math used by publish-gameweek.
// Run: deno test supabase/functions/publish-gameweek/scoring_test.ts

import { assertEquals } from "jsr:@std/assert@1";
import {
  cleanSheetValue,
  goalValue,
  RULES,
  statPoints,
  type StatRow,
} from "./scoring.ts";

function stat(overrides: Partial<StatRow> = {}): StatRow {
  return {
    id: "stat-1",
    player_id: "player-1",
    played: true,
    was_starter: true,
    goals: 0,
    own_goals: 0,
    assists: 0,
    saves: 0,
    conceded: 0,
    yellow_cards: 0,
    red_cards: 0,
    motm: false,
    ...overrides,
  };
}

Deno.test("rules table matches migration 0006", () => {
  assertEquals(RULES, {
    appearance: 1,
    assist: 3,
    motm: 3,
    own_goal: 0,
    yellow: -2,
    red: -5,
    saves_per3: 1,
    conceded_per2: -1,
    gk_goal: 6,
    def_goal: 6,
    mid_goal: 5,
    fwd_goal: 4,
    clean_sheet_gk: 4,
    clean_sheet_def: 4,
    clean_sheet_mid: 1,
  });
});

Deno.test("appearance is +1 for every position", () => {
  for (const pos of ["GK", "DEF", "MID", "FWD"]) {
    // conceded:1 keeps the clean-sheet bonus out of the comparison
    assertEquals(statPoints(stat({ conceded: 1 }), pos), 1, pos);
  }
});

Deno.test("a player who did not appear scores 0", () => {
  assertEquals(statPoints(stat({ played: false }), "MID"), 0);
});

Deno.test("goal values are position-aware", () => {
  assertEquals(goalValue("GK"), 6);
  assertEquals(goalValue("DEF"), 6);
  assertEquals(goalValue("MID"), 5);
  assertEquals(goalValue("FWD"), 4);
  assertEquals(goalValue("OUT"), 4);

  assertEquals(statPoints(stat({ goals: 1, conceded: 1 }), "GK"), 7);
  assertEquals(statPoints(stat({ goals: 1, conceded: 1 }), "DEF"), 7);
  assertEquals(statPoints(stat({ goals: 1, conceded: 1 }), "MID"), 6);
  assertEquals(statPoints(stat({ goals: 1, conceded: 1 }), "FWD"), 5);
  assertEquals(statPoints(stat({ goals: 2, conceded: 1 }), "MID"), 11);
});

Deno.test("clean sheets are 4/4/1/0", () => {
  assertEquals(cleanSheetValue("GK"), 4);
  assertEquals(cleanSheetValue("DEF"), 4);
  assertEquals(cleanSheetValue("MID"), 1);
  assertEquals(cleanSheetValue("FWD"), 0);

  assertEquals(statPoints(stat(), "GK"), 1 + 4);
  assertEquals(statPoints(stat(), "DEF"), 1 + 4);
  assertEquals(statPoints(stat(), "MID"), 1 + 1);
  assertEquals(statPoints(stat(), "FWD"), 1);
});

Deno.test("no clean sheet when a goal is conceded", () => {
  assertEquals(statPoints(stat({ conceded: 1 }), "GK"), 1);
  assertEquals(statPoints(stat({ conceded: 1 }), "DEF"), 1);
  assertEquals(statPoints(stat({ conceded: 1 }), "MID"), 1);
});

Deno.test("conceded points: -1 per 2, GK/DEF only", () => {
  assertEquals(statPoints(stat({ conceded: 2 }), "GK"), 1 - 1);
  assertEquals(statPoints(stat({ conceded: 3 }), "DEF"), 1 - 1);
  assertEquals(statPoints(stat({ conceded: 4 }), "GK"), 1 - 2);
  assertEquals(statPoints(stat({ conceded: 5 }), "MID"), 1);
  assertEquals(statPoints(stat({ conceded: 5 }), "FWD"), 1);
});

Deno.test("saves: +1 per 3, GK only", () => {
  // conceded:1 disables the clean sheet so the saves are isolated
  assertEquals(statPoints(stat({ saves: 2, conceded: 1 }), "GK"), 1);
  assertEquals(statPoints(stat({ saves: 3, conceded: 1 }), "GK"), 2);
  assertEquals(statPoints(stat({ saves: 7, conceded: 1 }), "GK"), 1 + 2);
  assertEquals(statPoints(stat({ saves: 9, conceded: 1 }), "DEF"), 1);
  assertEquals(statPoints(stat({ saves: 9, conceded: 1 }), "MID"), 1);
});

Deno.test("assist, MOTM and cards", () => {
  assertEquals(statPoints(stat({ assists: 1 }), "MID"), 1 + 1 + 3);
  assertEquals(statPoints(stat({ motm: true }), "FWD"), 1 + 3);
  assertEquals(statPoints(stat({ yellow_cards: 1 }), "MID"), 1 + 1 - 2);
  assertEquals(statPoints(stat({ red_cards: 1 }), "DEF"), 1 + 4 - 5);
  assertEquals(
    statPoints(stat({ yellow_cards: 1, red_cards: 1 }), "GK"),
    1 + 4 - 2 - 5,
  );
});

Deno.test("own goals do not score", () => {
  assertEquals(statPoints(stat({ own_goals: 2 }), "DEF"), 1 + 4);
});

Deno.test("full GK line: goal, assist, CS, 6 saves, yellow", () => {
  const points = statPoints(
    stat({ goals: 1, assists: 1, saves: 6, yellow_cards: 1 }),
    "GK",
  );
  // appearance 1 + goal 6 + assist 3 + clean sheet 4 + saves 2 - yellow 2
  assertEquals(points, 14);
});

Deno.test("full MID line: goal, assist, CS, yellow", () => {
  const points = statPoints(
    stat({ goals: 1, assists: 1, yellow_cards: 1 }),
    "MID",
  );
  // appearance 1 + goal 5 + assist 3 + clean sheet 1 - yellow 2
  assertEquals(points, 8);
});

Deno.test("unknown position falls back to forward scoring", () => {
  assertEquals(statPoints(stat({ goals: 1 }), "OUT"), 5);
  assertEquals(statPoints(stat(), "OUT"), 1);
});