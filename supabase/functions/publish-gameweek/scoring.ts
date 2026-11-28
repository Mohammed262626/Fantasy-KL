// KaMSA Fantasy — pure scoring math.
//
// Extracted from publish-gameweek/index.ts so it can be unit-tested without a
// database or the edge runtime. Keep in sync with migration 0006 and with
// app/lib (Rules screen reads the same numbers from app.scoring_rules).

export const RULES: Record<string, number> = {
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
};

export type StatRow = {
  id: string;
  player_id: string;
  played: boolean;
  was_starter: boolean;
  goals: number;
  own_goals: number;
  assists: number;
  saves: number;
  conceded: number;
  yellow_cards: number;
  red_cards: number;
  motm: boolean;
};

/** Goals are worth more the deeper the position (FPL-style). */
export function goalValue(position: string): number {
  switch (position) {
    case "GK":
      return RULES.gk_goal;
    case "DEF":
      return RULES.def_goal;
    case "MID":
      return RULES.mid_goal;
    default:
      return RULES.fwd_goal;
  }
}

/** Clean sheets: GK/DEF keep the full bonus, MID a token, FWD none. */
export function cleanSheetValue(position: string): number {
  switch (position) {
    case "GK":
      return RULES.clean_sheet_gk;
    case "DEF":
      return RULES.clean_sheet_def;
    case "MID":
      return RULES.clean_sheet_mid;
    default:
      return 0;
  }
}

export function statPoints(s: StatRow, position: string): number {
  let p = 0;
  if (s.played) p += RULES.appearance;
  p += s.goals * goalValue(position);
  p += s.assists * RULES.assist;
  if (s.played && s.conceded === 0) p += cleanSheetValue(position);
  if (position === "GK") p += Math.floor(s.saves / 3) * RULES.saves_per3;
  if (position === "GK" || position === "DEF") {
    p += Math.floor(s.conceded / 2) * RULES.conceded_per2;
  }
  p += s.yellow_cards * RULES.yellow + s.red_cards * RULES.red;
  if (s.motm) p += RULES.motm;
  return p;
}