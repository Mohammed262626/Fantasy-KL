// KaMSA Fantasy — push sender (Firebase Cloud Messaging, HTTP v1).
//
// POST, authenticated either by an admin JWT or by the internal
// `x-kamsa-secret` header (used by publish-gameweek and the deadline timer).
//
//   { "kind": "results",   "gameweekId": "…" }        personalised results
//   { "kind": "deadline",  "gameweekId": "…", "window": "24h" | "1h" }
//   { "kind": "deadline-scan" }                       hourly timer: next GW,
//                                                     whichever windows are due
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

    // ---- deadline-scan: called by the hourly systemd timer. Finds the next
    // gameweek and sends whichever reminder windows are now due, exactly once
    // each (tracked in app.push_marks).
    if (kind === "deadline-scan") {
      const { data: gw } = await db
        .from("gameweeks")
        .select("id, number, deadline_at, is_published")
        .eq("is_published", false)
        .gt("deadline_at", new Date().toISOString())
        .order("deadline_at", { ascending: true })
        .limit(1)
        .maybeSingle();
      if (!gw) return json({ ok: true, kind, sent: [] });

      const deadline = new Date(gw.deadline_at as string).getTime();
      const due = dueDeadlineWindows(deadline, Date.now());

      const sent: string[] = [];
      for (const window of due) {
        const { data: mark } = await db
          .from("push_marks")
          .select("gameweek_id")
          .eq("gameweek_id", gw.id).eq("reminder", window)
          .maybeSingle();
        if (mark) continue; // already reminded for this window

        const { data: tokens } = await db
          .from("device_tokens").select("token, user_id");
        await sendToTokens(
          db,
          (tokens ?? []) as any[],
          () => deadlineMessage(gw.number, window),
        );
        await db.from("push_marks")
          .insert({ gameweek_id: gw.id, reminder: window });
        sent.push(window);
      }
      return json({ ok: true, kind, gameweek: gw.number, sent });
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