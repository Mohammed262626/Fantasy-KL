// KaMSA Fantasy — push sender (Firebase Cloud Messaging, HTTP v1).
//
// POST, authenticated either by an admin JWT or by the internal
// `x-kamsa-secret` header (used by publish-gameweek and the deadline timer).
//
//   { "kind": "results",   "gameweekId": "…" }        personalised results
//   { "kind": "uni-results", "gameweekId": "…" }      university GW results
//   { "kind": "deadline",  "gameweekId": "…", "window": "24h" | "1h" }
//   { "kind": "deadline-scan" }                       5-min timer: next GW in
//                                                     both leagues, whichever
//                                                     windows are due
//   { "kind": "uni-notify-scan" }                     5-min timer: push the
//                                                     university in-app inbox
//   { "kind": "broadcast", "title": "…", "body": "…", "route": "/" }
//
// Secrets:
//   FCM_SERVICE_ACCOUNT   the Firebase service-account JSON (single line)
//   PUSH_SHARED_SECRET    shared secret for internal callers (optional)
//
// Without FCM_SERVICE_ACCOUNT every call returns { ok: false, reason:
// "push_not_configured" } and the app keeps using local notifications.

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient, type SupabaseClient } from "jsr:@supabase/supabase-js@2";
import { importPKCS8, SignJWT } from "jsr:@panva/jose@6";
import {
  buildMessage,
  chunk,
  deadlineMessage,
  dueDeadlineWindows,
  isDeadToken,
  mapLimit,
  resultMessage,
  type PushPayload,
} from "./fcm.ts";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, x-client-info, apikey, x-kamsa-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

type ServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri?: string;
};

let cachedAccount: ServiceAccount | null = null;
let cachedToken: { value: string; expiresAt: number } | null = null;

function serviceAccount(): ServiceAccount | null {
  if (cachedAccount) return cachedAccount;
  const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!raw) return null;
  try {
    const parsed = JSON.parse(raw) as ServiceAccount;
    if (!parsed.project_id || !parsed.client_email || !parsed.private_key) return null;
    cachedAccount = parsed;
    return parsed;
  } catch {
    return null;
  }
}

async function accessToken(account: ServiceAccount): Promise<string> {
  const now = Date.now();
  if (cachedToken && cachedToken.expiresAt > now + 60_000) return cachedToken.value;

  const tokenUri = account.token_uri ?? "https://oauth2.googleapis.com/token";
  const key = await importPKCS8(account.private_key, "RS256");
  const assertion = await new SignJWT({
    scope: "https://www.googleapis.com/auth/firebase.messaging",
  })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(account.client_email)
    .setAudience(tokenUri)
    .setIssuedAt(Math.floor(now / 1000))
    .setExpirationTime(Math.floor(now / 1000) + 3600)
    .sign(key);

  const res = await fetch(tokenUri, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!res.ok) throw new Error(`oauth_failed_${res.status}`);

  const data = await res.json() as { access_token?: string; expires_in?: number };
  if (!data.access_token) throw new Error("oauth_no_token");

  cachedToken = {
    value: data.access_token,
    expiresAt: now + (data.expires_in ?? 3600) * 1000,
  };
  return cachedToken.value;
}

type SendResult = { ok: boolean; dropped: string[]; failed: number };

async function sendToTokens(
  db: SupabaseClient,
  tokens: { token: string; user_id: string }[],
  payloadFor: (row: { token: string; user_id: string }) => PushPayload,
): Promise<SendResult> {
  const account = serviceAccount();
  if (!account || tokens.length === 0) return { ok: true, dropped: [], failed: 0 };

  const bearer = await accessToken(account);
  const endpoint = `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`;
  const dropped: string[] = [];
  let failed = 0;

  for (const batch of chunk(tokens, 20)) {
    await mapLimit(batch, 10, async (row) => {
      try {
        const res = await fetch(endpoint, {
          method: "POST",
          headers: {
            Authorization: `Bearer ${bearer}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify(buildMessage(row.token, payloadFor(row))),
        });
        if (!res.ok) {
          const text = await res.text();
          if (isDeadToken(res.status, text)) dropped.push(row.token);
          else failed++;
        }
      } catch {
        failed++;
      }
    });
  }

  if (dropped.length > 0) {
    await db.from("device_tokens").delete().in("token", dropped);
  }

  return { ok: true, dropped, failed };
}

type TokenScope = "all" | "squad-owners";

/** Device tokens to notify: every device, or only university squad owners. */
async function scopedTokens(
  db: SupabaseClient,
  scope: TokenScope,
): Promise<{ token: string; user_id: string }[]> {
  const { data: tokens } = await db.from("device_tokens").select("token, user_id");
  const all = (tokens ?? []) as { token: string; user_id: string }[];
  if (scope === "all") return all;

  const { data: squads } = await db.from("uni_squads").select("user_id");
  const owners = new Set(((squads ?? []) as any[]).map((s) => s.user_id));
  return all.filter((t) => owners.has(t.user_id));
}

type ScanOptions = {
  /** Gameweek table: "gameweeks" (legacy) or "uni_gameweeks". */
  table: string;
  /** De-dup table exposed via PostgREST: "push_marks" or "uni_push_marks". */
  marks: string;
  /** Deadline column: "deadline_at" (legacy) or "deadline". */
  timeColumn: string;
  /** Optional "not yet started" filter, e.g. legacy is_published = false. */
  notFinished?: string;
  notFinishedValue?: unknown;
  tokens: TokenScope;
};

/**
 * Sends whichever deadline-reminder windows are due for the next gameweek in
 * one league, recording each window in its marks table so it fires once. Returns
 * the windows sent and the gameweek number they belonged to.
 */
async function scanDeadlines(
  db: SupabaseClient,
  opts: ScanOptions,
): Promise<{ sent: string[]; gameweek?: number; targets: number; failed: number; pruned: number }> {
  let query = db
    .from(opts.table)
    .select(`id, number, ${opts.timeColumn}`)
    .gt(opts.timeColumn, new Date().toISOString())
    .order(opts.timeColumn, { ascending: true })
    .limit(1);
  if (opts.notFinished) query = query.eq(opts.notFinished, opts.notFinishedValue);

  const { data: gw } = await query.maybeSingle();
  if (!gw) return { sent: [], targets: 0, failed: 0, pruned: 0 };

  const deadline = new Date((gw as any)[opts.timeColumn] as string).getTime();
  const due = dueDeadlineWindows(deadline, Date.now());
  const sent: string[] = [];
  let targets = 0;
  let failed = 0;
  let pruned = 0;
  for (const window of due) {
    const { data: mark } = await db
      .from(opts.marks)
      .select("gameweek_id")
      .eq("gameweek_id", (gw as any).id).eq("reminder", window)
      .maybeSingle();
    if (mark) continue; // already reminded for this window

    const tokens = await scopedTokens(db, opts.tokens);
    const result = await sendToTokens(
      db,
      tokens,
      () => deadlineMessage((gw as any).number, window),
    );
    targets += tokens.length;
    failed += result.failed;
    pruned += result.dropped.length;
    await db.from(opts.marks).insert({ gameweek_id: (gw as any).id, reminder: window });
    sent.push(window);
  }
  return { sent, gameweek: (gw as any).number, targets, failed, pruned };
}

// ---------------------------------------------------------------------------

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const db: SupabaseClient = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  try {
    // ---- authorisation
    const secret = Deno.env.get("PUSH_SHARED_SECRET") ?? "";
    const internal = secret.length > 0 && req.headers.get("x-kamsa-secret") === secret;

    if (!internal) {
      const authHeader = req.headers.get("Authorization") ?? "";
      if (!authHeader.startsWith("Bearer ")) return json({ error: "missing_token" }, 401);

      const userClient = createClient(
        Deno.env.get("SUPABASE_URL")!,
        Deno.env.get("SUPABASE_ANON_KEY")!,
        { global: { headers: { Authorization: authHeader } } },
      );
      const { data: userData, error: userErr } = await userClient.auth.getUser();
      if (userErr || !userData?.user) return json({ error: "invalid_token" }, 401);

      const { data: profile } = await db
        .from("profiles").select("role").eq("id", userData.user.id).single();
      if (profile?.role !== "admin") return json({ error: "admin_only" }, 403);
    }

    if (!serviceAccount()) {
      return json({ ok: false, reason: "push_not_configured" }, 503);
    }

    const body = await req.json() as {
      kind?: string;
      gameweekId?: string;
      window?: "24h" | "1h";
      title?: string;
      body?: string;
      route?: string;
    };

    const kind = body.kind ?? "broadcast";

    // ---- results: one message per manager with their own points
    if (kind === "results") {
      if (!body.gameweekId) return json({ error: "gameweekId_required" }, 400);

      const { data: gw } = await db
        .from("gameweeks")
        .select("number, is_published").eq("id", body.gameweekId).single();
      if (!gw) return json({ error: "gameweek_not_found" }, 404);

      const { data: rows, error } = await db
        .from("entry_gameweek_results")
        .select("total_points, entries!inner(user_id)")
        .eq("gameweek_id", body.gameweekId);
      if (error) return json({ error: error.message }, 500);

      const pointsByUser = new Map<string, number>();
      for (const r of (rows ?? []) as any[]) {
        const uid = r.entries?.user_id;
        if (uid) pointsByUser.set(uid, r.total_points ?? 0);
      }

      const { data: tokens } = await db
        .from("device_tokens").select("token, user_id");
      const targets = (tokens ?? []).filter((t: any) => pointsByUser.has(t.user_id));

      const sent = await sendToTokens(
        db,
        targets as any[],
        (row) => resultMessage(gw.number, pointsByUser.get(row.user_id) ?? 0),
      );
      return json({ ok: true, kind, gameweek: gw.number, ...summarise(targets.length, sent) });
    }

    // ---- deadline reminder: everyone with a device
    if (kind === "deadline") {
      if (!body.gameweekId) return json({ error: "gameweekId_required" }, 400);
      const window = body.window === "1h" ? "1h" : "24h";

      const { data: gw } = await db
        .from("gameweeks")
        .select("number, deadline_at, is_published").eq("id", body.gameweekId).single();
      if (!gw) return json({ error: "gameweek_not_found" }, 404);

      const { data: tokens } = await db.from("device_tokens").select("token, user_id");
      const sent = await sendToTokens(
        db,
        (tokens ?? []) as any[],
        () => deadlineMessage(gw.number, window),
      );
      return json({ ok: true, kind, window, ...summarise((tokens ?? []).length, sent) });
    }

    // ---- deadline-scan: called by the systemd timer every 5 minutes. Scans the
    // legacy league and the university league (they have separate gameweek
    // tables) and sends whichever reminder windows are now due, exactly once
    // each (tracked in app.push_marks / app.uni_push_marks).
    if (kind === "deadline-scan") {
      const legacy = await scanDeadlines(db, {
        table: "gameweeks",
        marks: "push_marks",
        timeColumn: "deadline_at",
        notFinished: "is_published",
        notFinishedValue: false,
        tokens: "all",
      });
      const uni = await scanDeadlines(db, {
        table: "uni_gameweeks",
        marks: "uni_push_marks",
        timeColumn: "deadline",
        tokens: "squad-owners",
      });
      return json({
        ok: true,
        kind,
        sent: legacy.sent,
        gameweek: legacy.gameweek,
        legacyTargets: legacy.targets,
        legacyFailed: legacy.failed,
        legacyPruned: legacy.pruned,
        uniSent: uni.sent,
        uniGameweek: uni.gameweek,
        uniTargets: uni.targets,
        uniFailed: uni.failed,
        uniPruned: uni.pruned,
      });
    }

    // ---- uni-results: one message per manager with their university GW points
    if (kind === "uni-results") {
      if (!body.gameweekId) return json({ error: "gameweekId_required" }, 400);

      const { data: gw } = await db
        .from("uni_gameweeks")
        .select("number").eq("id", body.gameweekId).single();
      if (!gw) return json({ error: "gameweek_not_found" }, 404);

      const { data: rows, error } = await db
        .from("uni_squad_results")
        .select("total_points, uni_squads!inner(user_id)")
        .eq("gameweek_id", body.gameweekId);
      if (error) return json({ error: error.message }, 500);

      const pointsByUser = new Map<string, number>();
      for (const r of (rows ?? []) as any[]) {
        const uid = r.uni_squads?.user_id;
        if (uid) pointsByUser.set(uid, r.total_points ?? 0);
      }

      const { data: tokens } = await db
        .from("device_tokens").select("token, user_id");
      const targets = (tokens ?? []).filter((t: any) => pointsByUser.has(t.user_id));

      const sent = await sendToTokens(
        db,
        targets as any[],
        (row) => resultMessage(gw.number, pointsByUser.get(row.user_id) ?? 0),
      );
      return json({ ok: true, kind, gameweek: gw.number, ...summarise(targets.length, sent) });
    }

    // ---- uni-notify-scan: deliver the university in-app notifications that
    // have not been pushed yet, honouring each manager's per-type switches.
    // Called by the systemd timer (like deadline-scan); marking pushed_at keeps
    // a repeat run a no-op.
    if (kind === "uni-notify-scan") {
      const { data: rows, error } = await db
        .from("uni_notifications")
        .select("id, user_id, kind, title, body, route")
        .is("pushed_at", null)
        .order("created_at", { ascending: true })
        .limit(200);
      if (error) return json({ error: error.message }, 500);

      const pending = (rows ?? []) as any[];
      if (pending.length === 0) return json({ ok: true, kind, sent: 0 });

      const { data: prefRows } = await db
        .from("uni_notification_prefs").select("*");
      const prefsByUser = new Map<string, Record<string, boolean>>();
      for (const p of (prefRows ?? []) as any[]) prefsByUser.set(p.user_id, p);

      const { data: tokenRows } = await db
        .from("device_tokens").select("token, user_id");
      const tokensByUser = new Map<string, string[]>();
      for (const t of (tokenRows ?? []) as any[]) {
        const list = tokensByUser.get(t.user_id) ?? [];
        list.push(t.token);
        tokensByUser.set(t.user_id, list);
      }

      const handled: string[] = [];
      let sent = 0;
      let muted = 0;
      for (const n of pending) {
        const pref = prefsByUser.get(n.user_id);
        const enabled = !pref || pref[n.kind] !== false;
        const tokens = tokensByUser.get(n.user_id) ?? [];
        if (enabled && tokens.length > 0) {
          await sendToTokens(
            db,
            tokens.map((token) => ({ token, user_id: n.user_id })),
            () => ({ title: n.title, body: n.body ?? "", route: n.route ?? "/" }),
          );
          sent++;
        } else if (!enabled) {
          muted++;
        }
        handled.push(n.id);
      }

      if (handled.length > 0) {
        await db
          .from("uni_notifications")
          .update({ pushed_at: new Date().toISOString() })
          .in("id", handled);
      }
      return json({ ok: true, kind, pending: pending.length, sent, muted });
    }

    // ---- broadcast
    if (!body.title) return json({ error: "title_required" }, 400);
    const payload: PushPayload = {
      title: body.title,
      body: body.body ?? "",
      route: body.route ?? "/",
    };

    const { data: tokens } = await db.from("device_tokens").select("token, user_id");
    const sent = await sendToTokens(db, (tokens ?? []) as any[], () => payload);
    return json({ ok: true, kind: "broadcast", ...summarise((tokens ?? []).length, sent) });
  } catch (e) {
    return json({ error: `push_failure: ${String(e)}` }, 500);
  }
});

function summarise(targets: number, sent: SendResult) {
  return {
    targets,
    failed: sent.failed,
    pruned: sent.dropped.length,
  };
}