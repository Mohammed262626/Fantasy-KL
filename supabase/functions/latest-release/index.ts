// Latest GitHub release, proxied so the app never ships a GitHub token.
// Deploy with:
//   supabase functions deploy latest-release --no-verify-jwt
//   supabase secrets set GITHUB_TOKEN=ghp_… GITHUB_REPO=owner/repo
//
// Returns { version, tag, url, notes, published_at } or { version: null }.
// The Flutter client falls back to the public GitHub API when this is absent.

import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, x-client-info, apikey",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json", "Cache-Control": "public, max-age=300" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  // The Supabase Dart client (FunctionsClient.invoke) sends POST by default and
  // the body is ignored here, so accept POST as well as GET.
  if (req.method !== "GET" && req.method !== "POST") {
    return json({ version: null, error: "method_not_allowed" }, 405);
  }

  const repo = Deno.env.get("GITHUB_REPO") ?? "Mohammed262626/Fantasy-KL";
  const token = Deno.env.get("GITHUB_TOKEN") ?? "";

  const headers: Record<string, string> = {
    Accept: "application/vnd.github+json",
    "User-Agent": "kamsa-fantasy-update-check",
  };
  if (token) headers.Authorization = `Bearer ${token}`;

  try {
    const res = await fetch(`https://api.github.com/repos/${repo}/releases/latest`, { headers });
    if (res.status === 404) return json({ version: null, error: "no_release" });
    if (!res.ok) return json({ version: null, error: `github_${res.status}` });

    const r = await res.json();
    const tag = String(r.tag_name ?? "");
    const version = tag.replace(/^v/i, "");
    if (!version) return json({ version: null, error: "no_tag" });

    // the app downloads the APK itself, so it needs the asset list
    const assets = Array.isArray(r.assets)
      ? r.assets.map((a: any) => ({
        name: a.name ?? "",
        url: a.browser_download_url ?? "",
        size: a.size ?? 0,
      })).filter((a: any) => a.name && a.url)
      : [];

    return json({
      version,
      tag,
      url: r.html_url ?? "",
      notes: r.body ?? "",
      published_at: r.published_at ?? null,
      assets,
    });
  } catch (e) {
    return json({ version: null, error: `fetch_failed: ${String(e)}` });
  }
});