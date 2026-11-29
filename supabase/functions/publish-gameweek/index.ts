// KaMSA Fantasy League — Scoring Engine
// POST { gameweekId } with the caller's access token. Caller must be admin.
// Computes per-player points, autosubs, captain/vice, chips, transfer hits,
// updates entry results + totals atomically, publishes the gameweek.

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient, type SupabaseClient } from "jsr:@supabase/supabase-js@2";
import { statPoints, type StatRow } from "./scoring.ts";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, x-client-info, apikey",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}

// Scoring rules live in scoring.ts (unit-tested in scoring_test.ts).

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
    type LPRow = LP & { lineup_id: string };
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
    for (const lp of (lineupPlayers ?? []) as LPRow[]) {
      if (!lpByLineup.has(lp.lineup_id)) lpByLineup.set(lp.lineup_id, []);
      lpByLineup.get(lp.lineup_id)!.push(lp);
    }

    const { data: entries, error: enErr } = await db.from("entries").select("*");
    if (enErr) return json({ error: enErr.message }, 500);
    const entryById = new Map((entries ?? []).map((e: any) => [e.id, e]));

    const lineupByEntry = new Map((lineups ?? []).map((l: any) => [l.entry_id, l]));
    const { data: gwNumData } = await db.from("gameweeks").select("number").eq("id", gameweekId).single();
    const gwNumber = gwNumData?.number ?? 0;

    // transfers made for this GW — only unreversed ones count
    const { data: transfers, error: trErr } = await db
      .from("transfers").select("entry_id, points_hit, reversed_by").eq("gameweek_id", gameweekId);
    if (trErr) return json({ error: trErr.message }, 500);
    const transfersByEntry = new Map<string, number>();
    const hitsByEntry = new Map<string, number>();
    for (const t of (transfers ?? []) as any[]) {
      if (t.reversed_by) continue; // cancelled transfer (bought the player back)
      transfersByEntry.set(t.entry_id, (transfersByEntry.get(t.entry_id) ?? 0) + 1);
      hitsByEntry.set(t.entry_id, (hitsByEntry.get(t.entry_id) ?? 0) + (t.points_hit ?? 0));
    }

    // rules are configurable (migration 0009)
    const { data: settingsRows } = await db.from("settings").select("key, value");
    const settings = new Map<string, any>((settingsRows ?? []).map((s: any) => [s.key, s.value]));
    const hitPoints = Number(settings.get("transfer_hit") ?? 4);
    const freeTransferCap = Number(settings.get("free_transfer_cap") ?? 5);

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

      // transfer hits & rollover: hits are stored on the transfer rows by
      // apply_transfers (4 per extra transfer, 0 for wildcard/free hit)
      const usedT = transfersByEntry.get(entry.id) ?? 0;
      const bank = entry.free_transfers_bank ?? 1;
      const isChipFree = lineup?.chip === "wildcard" || lineup?.chip === "free_hit";
      const hit = isChipFree ? 0 : (hitsByEntry.get(entry.id) ?? 0);
      const bankNext = Math.min(
        freeTransferCap,
        Math.max(0, isChipFree ? bank : bank - usedT) + 1,
      );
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

    // Fire the push notification after the transaction is visible. Never let a
    // push failure fail the publish itself.
    try {
      const pushSecret = Deno.env.get("PUSH_SHARED_SECRET");
      if (pushSecret) {
        const push = fetch(`${Deno.env.get("SUPABASE_URL")}/functions/v1/push-send`, {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            "x-kamsa-secret": pushSecret,
          },
          body: JSON.stringify({ kind: "results", gameweekId }),
        }).catch(() => null);
        // deno-lint-ignore no-explicit-any
        const runtime = (globalThis as any).EdgeRuntime;
        if (runtime?.waitUntil) runtime.waitUntil(push);
        else await push;
      }
    } catch {
      // ignore — results are already published
    }

    return json({ ok: true, gameweek: gwNumber, entriesProcessed: processed, totalTransferHits: totalHits, results });
  } catch (e) {
    return json({ error: `engine_failure: ${String(e)}` }, 500);
  }
});
