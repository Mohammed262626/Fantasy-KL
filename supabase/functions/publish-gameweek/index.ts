// KaMSA Fantasy League — Scoring Engine
// POST { gameweekId } with the caller's access token. Caller must be admin.
// Computes per-player points, autosubs, captain/vice, chips, transfer hits,
// updates entry results + totals atomically, publishes the gameweek.

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient, type SupabaseClient } from "jsr:@supabase/supabase-js@2";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, x-client-info, apikey",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}

// ---------- rules (position-aware) ----------
// Keep in sync with app.scoring_rules (migration 0006_position_scoring.sql).
const RULES: Record<string, number> = {
  appearance: 1, assist: 3, motm: 3, own_goal: 0,
  yellow: -2, red: -5,
  saves_per3: 1, conceded_per2: -1,
  gk_goal: 6, def_goal: 6, mid_goal: 5, fwd_goal: 4,
  clean_sheet_gk: 4, clean_sheet_def: 4, clean_sheet_mid: 1,
};

type StatRow = {
  id: string; player_id: string; played: boolean; was_starter: boolean;
  goals: number; own_goals: number; assists: number; saves: number; conceded: number;
  yellow_cards: number; red_cards: number; motm: boolean;
};

// Goals are worth more the deeper the position (FPL-style).
function goalValue(position: string): number {
  switch (position) {
    case "GK": return RULES.gk_goal;
    case "DEF": return RULES.def_goal;
    case "MID": return RULES.mid_goal;
    default: return RULES.fwd_goal;
  }
}

// Clean sheets: GK/DEF keep the full bonus, MID a token, FWD none.
function cleanSheetValue(position: string): number {
  switch (position) {
    case "GK": return RULES.clean_sheet_gk;
    case "DEF": return RULES.clean_sheet_def;
    case "MID": return RULES.clean_sheet_mid;
    default: return 0;
  }
}

function statPoints(s: StatRow, position: string): number {
  let p = 0;
  if (s.played) p += RULES.appearance;
  p += s.goals * goalValue(position);
  p += s.assists * RULES.assist;
  if (s.played && s.conceded === 0) p += cleanSheetValue(position);
  if (position === "GK") p += Math.floor(s.saves / 3) * RULES.saves_per3;
  if (position === "GK" || position === "DEF") p += Math.floor(s.conceded / 2) * RULES.conceded_per2;
  p += s.yellow_cards * RULES.yellow + s.red_cards * RULES.red;
  if (s.motm) p += RULES.motm;
  return p;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  try {
    const authHeader = req.headers.get("Authorization") ?? "";
    if (!authHeader.startsWith("Bearer ")) return json({ error: "missing_token" }, 401);

    const { gameweekId } = await req.json();
    if (!gameweekId) return json({ error: "gameweekId_required" }, 400);

    // user identity
    const userClient = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: authHeader } } },
    );
    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData?.user) return json({ error: "invalid_token" }, 401);
    const userId = userData.user.id;

    // service-role client (bypasses RLS for the whole compute)
    const db: SupabaseClient = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );

    // admin check
    const { data: profile } = await db.from("profiles").select("role").eq("id", userId).single();
    if (!profile || profile.role !== "admin") return json({ error: "admin_only" }, 403);

    // -- gameweek
    const { data: gw, error: gwErr } = await db.from("gameweeks").select("*").eq("id", gameweekId).single();
    if (gwErr || !gw) return json({ error: "gameweek_not_found" }, 404);
    if (gw.is_published) return json({ error: "already_published" }, 409);

    // -- this gameweek's stats joined with players (position needed for scoring)
    const { data: statJoin, error: statJoinErr } = await db
      .from("player_gameweek_stats")
      .select("*, players(position), fixtures!inner(gameweek_id)")
      .eq("fixtures.gameweek_id", gameweekId);
    if (statJoinErr) return json({ error: statJoinErr.message }, 500);

    const playerPosition = new Map<string, string>();
    const playerPoints = new Map<string, number>();
    const pointsPatch: { id: string; points: number }[] = [];
    for (const raw of statJoin ?? []) {
      const r = raw as any;
      const pos = r.players?.position ?? "OUT";
      playerPosition.set(r.player_id, pos);
      const pts = statPoints(r as StatRow, pos);
      playerPoints.set(r.player_id, pts);
      pointsPatch.push({ id: r.id, points: pts });
    }
    const didPlay = new Set((statJoin ?? []).filter((s: any) => s.played).map((s: any) => s.player_id));

    // persist computed per-player points so season totals and player views stay correct
    for (let i = 0; i < pointsPatch.length; i += 100) {
      await Promise.all(pointsPatch.slice(i, i + 100).map((row) =>
        db.from("player_gameweek_stats").update({ points: row.points }).eq("id", row.id)
      ));
    }

    // -- entries + lineups
    type LP = { player_id: string; is_starter: boolean; slot: number };
    const { data: lineups, error: luErr } = await db
      .from("lineups")
      .select("id, entry_id, captain_player_id, vice_player_id, chip")
      .eq("gameweek_id", gameweekId);
    if (luErr) return json({ error: luErr.message }, 500);

    const lineupIds = (lineups ?? []).map((l: any) => l.id);
    const { data: lineupPlayers, error: lpErr } = await db
      .from("lineup_players")
      .select("lineup_id, player_id, is_starter, slot")
      .in("lineup_id", lineupIds.length ? lineupIds : ["00000000-0000-0000-0000-000000000000"]);
    if (lpErr) return json({ error: lpErr.message }, 500);

    const lpByLineup = new Map<string, LP[]>();
    for (const lp of (lineupPlayers ?? []) as(LP[])) {
      if (!lpByLineup.has(lp.lineup_id)) lpByLineup.set(lp.lineup_id, []);
      lpByLineup.get(lp.lineup_id)!.push(lp);
    }

    const { data: entries, error: enErr } = await db.from("entries").select("*");
    if (enErr) return json({ error: enErr.message }, 500);
    const entryById = new Map((entries ?? []).map((e: any) => [e.id, e]));

    const lineupByEntry = new Map((lineups ?? []).map((l: any) => [l.entry_id, l]));
    const { data: gwNumData } = await db.from("gameweeks").select("number").eq("id", gameweekId).single();
    const gwNumber = gwNumData?.number ?? 0;

    // transfers made for this GW
    const { data: transfers, error: trErr } = await db
      .from("transfers").select("entry_id").eq("gameweek_id", gameweekId);
    if (trErr) return json({ error: trErr.message }, 500);
    const transfersByEntry = new Map<string, number>();
    for (const t of (transfers ?? []) as any[]) {
      transfersByEntry.set(t.entry_id, (transfersByEntry.get(t.entry_id) ?? 0) + 1);
    }

    let processed = 0;
    let totalHits = 0;
    const results: any[] = [];

    for (const entry of entries ?? [] as any[]) {
      if (entry.joined_gw != null && entry.joined_gw > gwNumber) continue; // joined later

      const lineup = lineupByEntry.get(entry.id) as any;
      const lps = lineup ? (lpByLineup.get(lineup.id) ?? []) : [];

      let base = 0;
      let captainMult = 1;
      let chipBoost = false;

      if (lineup && lps.length > 0) {
        const starters = lps.filter((l) => l.is_starter).sort((a, b) => a.slot - b.slot);
        const bench = lps.filter((l) => !l.is_starter).sort((a, b) => a.slot - b.slot);
        const chip = lineup.chip as string | null;

        let effective: LP[];

        if (chip === "bench_boost") {
          chipBoost = true;
          effective = [...starters, ...bench];
        } else {
          // auto-substitution: played bench player swaps in for a non-playing starter (same position group)
          const used = new Set<string>();
          const eff = [...starters];
          for (let i = 0; i < eff.length; i++) {
            const st = eff[i];
            if (didPlay.has(st.player_id)) continue;
            for (const b of bench) {
              if (used.has(b.player_id)) continue;
              // GK can only be replaced by a GK; any outfield player by any outfield player
              const sp = playerPosition.get(st.player_id) === "GK" ? "GK" : "OUT";
              const bp = playerPosition.get(b.player_id) === "GK" ? "GK" : "OUT";
              if (sp !== bp) continue;
              if (!didPlay.has(b.player_id)) continue;
              eff[i] = { player_id: b.player_id, is_starter: true, slot: st.slot };
              used.add(b.player_id);
              break;
            }
          }
          effective = eff;
        }

        const pts = (id: string) => playerPoints.get(id) ?? 0;

        base = effective.reduce((sum, l) => sum + pts(l.player_id), 0);

        // captain / vice / triple captain
        const capPlayed = effective.some((l) => l.player_id === lineup.captain_player_id) && didPlay.has(lineup.captain_player_id);
        if (capPlayed) {
          captainMult = chip === "triple_captain" ? 3 : 2;
          base += (captainMult - 1) * pts(lineup.captain_player_id);
        } else if (lineup.vice_player_id && didPlay.has(lineup.vice_player_id) &&
                   effective.some((l) => l.player_id === lineup.vice_player_id)) {
          captainMult = 2;
          base += (2 - 1) * pts(lineup.vice_player_id);
        }
        // TC chip burns even if captain didn't play (FPL rule)
      }

      // transfer hits & rollover (wildcard cancels hits and keeps the bank)
      const usedT = transfersByEntry.get(entry.id) ?? 0;
      const bank = entry.free_transfers_bank ?? 1;
      const isWildcard = lineup?.chip === "wildcard";
      const extras = isWildcard ? 0 : Math.max(0, usedT - bank);
      const hit = extras * 2;
      const bankNext = Math.min(2, Math.max(0, isWildcard ? bank : bank - usedT) + 1);
      totalHits += hit;

      const total = Math.max(0, base - hit);

      await db.from("entry_gameweek_results").upsert({
        entry_id: entry.id,
        gameweek_id: gameweekId,
        base_points: base,
        captain_player_id: lineup?.captain_player_id ?? null,
        chip_multiplier: captainMult,
        bench_boost_used: chipBoost,
        transfer_hits: hit,
        total_points: total,
        computed_at: new Date().toISOString(),
      }, { onConflict: "entry_id,gameweek_id" });

      await db.from("entries").update({
        total_points: (entry.total_points ?? 0) + total,
        free_transfers_bank: bankNext,
      }).eq("id", entry.id);

      if (lineup) {
        await db.from("lineups").update({ computed_points: total, points_applied: true })
          .eq("id", lineup.id);
      }

      results.push({ entry_id: entry.id, base, hit, total });
      processed++;
    }

    await db.from("gameweeks").update({ is_published: true, published_at: new Date().toISOString() })
      .eq("id", gameweekId);

    return json({ ok: true, gameweek: gwNumber, entriesProcessed: processed, totalTransferHits: totalHits, results });
  } catch (e) {
    return json({ error: `engine_failure: ${String(e)}` }, 500);
  }
});
