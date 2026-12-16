import { createClient } from "npm:@supabase/supabase-js@2";

// TokenCentral sync edge function. Verifies a GAK bearer token, then serves that user's own rows with
// the service role. The database grants anon/authenticated nothing, so this function is the only
// way in.

const GAK_BASE = Deno.env.get("GAK_BASE_URL") ?? "https://auth.ganidhu.com";

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" },
  });
}

type GakIdentity = { userId: string; name?: string | null; email?: string | null; verified: "session" | "userinfo" };

class UpstreamError extends Error {}

// A device-flow token verifies through /v1/app/session with its client binding, which proves GAK
// issued it to TokenCentral. A web OIDC token has no binding and verifies through userinfo only, so
// it is accepted for reads but never for writes: any other GAK client could present one.
// Network failures and 5xx answers from GAK throw UpstreamError instead of reading as a revoked
// token, so an outage never signs clients out.
async function verifyGakToken(token: string, clientId: string | null): Promise<GakIdentity | null> {
  if (clientId) {
    let res: Response;
    try {
      res = await fetch(`${GAK_BASE}/v1/app/session`, {
        headers: { Authorization: `Bearer ${token}`, "X-GAK-Client-ID": clientId },
      });
    } catch (error) {
      throw new UpstreamError(`gak session unreachable: ${error}`);
    }
    if (res.status >= 500) throw new UpstreamError(`gak session ${res.status}`);
    if (res.ok) {
      const body = await res.json();
      if (body?.ok && body.user?.id) {
        return { userId: body.user.id, name: body.user.name ?? null, email: body.user.email ?? null, verified: "session" };
      }
    }
  }
  let res: Response;
  try {
    res = await fetch(`${GAK_BASE}/api/auth/oauth2/userinfo`, {
      headers: { Authorization: `Bearer ${token}` },
    });
  } catch (error) {
    throw new UpstreamError(`gak userinfo unreachable: ${error}`);
  }
  if (res.status >= 500) throw new UpstreamError(`gak userinfo ${res.status}`);
  if (res.ok) {
    const body = await res.json();
    const id = body?.sub ?? body?.id;
    if (id) return { userId: String(id), name: body.name ?? null, email: body.email ?? null, verified: "userinfo" };
  }
  return null;
}

function serviceClient() {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) throw new Error("supabase env missing");
  return createClient(url, key);
}

function cleanText(value: unknown, max: number): string | null {
  if (typeof value !== "string") return null;
  const trimmed = value.trim();
  return trimmed ? trimmed.slice(0, max) : null;
}

async function handlePush(db: ReturnType<typeof serviceClient>, userId: string, body: any) {
  const device = body?.device ?? {};
  const deviceId = cleanText(device.deviceId, 120);
  if (!deviceId) return json({ ok: false, error: "device_id_required" }, 400);
  const deviceName = cleanText(device.name, 100);
  if (!deviceName) return json({ ok: false, error: "device_name_required" }, 400);

  const { error: deviceError } = await db.from("devices").upsert({
    user_id: userId,
    device_id: deviceId,
    name: deviceName,
    platform: cleanText(device.platform, 60) ?? "unknown",
    app_version: cleanText(device.appVersion, 80),
    last_seen_at: new Date().toISOString(),
  });
  if (deviceError) return json({ ok: false, error: deviceError.message }, 500);

  const accounts = Array.isArray(body?.accounts) ? body.accounts : [];
  if (accounts.length > 100) return json({ ok: false, error: "too_many_accounts" }, 400);
  const pushedKeys: string[] = [];

  for (const account of accounts) {
    const key = cleanText(account?.key, 160);
    const kind = cleanText(account?.providerKind, 60);
    const name = cleanText(account?.displayName, 160);
    const lines = account?.lines;
    if (!key || !kind || !name || !Array.isArray(lines)) continue;
    if (JSON.stringify(lines).length > 200_000) continue;
    pushedKeys.push(key);

    const { error: accountError } = await db.from("accounts").upsert({
      user_id: userId,
      account_key: key,
      device_id: deviceId,
      provider_kind: kind,
      display_name: name,
      plan: cleanText(account?.plan, 120),
      updated_at: new Date().toISOString(),
    });
    if (accountError) return json({ ok: false, error: accountError.message }, 500);

    const refreshedAt = typeof account?.refreshedAt === "string" ? account.refreshedAt : new Date().toISOString();
    const { error: snapshotError } = await db.from("snapshots").upsert({
      user_id: userId,
      account_key: key,
      lines,
      refreshed_at: refreshedAt,
      updated_at: new Date().toISOString(),
    });
    if (snapshotError) return json({ ok: false, error: snapshotError.message }, 500);

    const days = account?.history?.days;
    if (days && typeof days === "object" && !Array.isArray(days)) {
      const rows = [];
      for (const [day, value] of Object.entries(days)) {
        if (!/^\d{4}-\d{2}-\d{2}$/.test(day) || rows.length >= 400) continue;
        const totals = (value as any)?.totals;
        if (!totals || typeof totals !== "object") continue;
        if (JSON.stringify(value).length > 100_000) continue;
        rows.push({
          user_id: userId,
          account_key: key,
          day,
          totals,
          by_model: (value as any)?.byModel ?? null,
        });
      }
      if (rows.length > 0) {
        const { error: daysError } = await db.from("usage_days").upsert(rows);
        if (daysError) return json({ ok: false, error: daysError.message }, 500);
      }
    }
  }

  // Accounts this device no longer carries are removed, so the web side never shows stale rows.
  if (Array.isArray(body?.accounts)) {
    const { data: existing } = await db
      .from("accounts")
      .select("account_key")
      .eq("user_id", userId)
      .eq("device_id", deviceId);
    const stale = (existing ?? [])
      .map((row: any) => row.account_key as string)
      .filter((key: string) => !pushedKeys.includes(key));
    if (stale.length > 0) {
      await db.from("accounts").delete().eq("user_id", userId).eq("device_id", deviceId).in("account_key", stale);
    }
  }

  return json({ ok: true, accounts: pushedKeys.length });
}

async function handleLatest(db: ReturnType<typeof serviceClient>, userId: string) {
  const [{ data: accounts, error: accountsError }, { data: snapshots, error: snapshotsError }, { data: devices, error: devicesError }] =
    await Promise.all([
      db.from("accounts").select("*").eq("user_id", userId),
      db.from("snapshots").select("*").eq("user_id", userId),
      db.from("devices").select("*").eq("user_id", userId),
    ]);
  if (accountsError) return json({ ok: false, error: accountsError.message }, 500);
  if (snapshotsError) return json({ ok: false, error: snapshotsError.message }, 500);
  if (devicesError) return json({ ok: false, error: devicesError.message }, 500);
  const byKey = new Map((snapshots ?? []).map((row: any) => [row.account_key, row]));
  return json({
    ok: true,
    devices: devices ?? [],
    accounts: (accounts ?? []).map((account: any) => ({
      ...account,
      snapshot: byKey.get(account.account_key) ?? null,
    })),
  });
}

async function handleHistory(db: ReturnType<typeof serviceClient>, userId: string, url: URL) {
  const days = Math.min(Math.max(parseInt(url.searchParams.get("days") ?? "30", 10) || 30, 1), 120);
  const since = new Date(Date.now() - days * 86_400_000).toISOString().slice(0, 10);
  const accountKey = cleanText(url.searchParams.get("account"), 160);
  let query = db.from("usage_days").select("*").eq("user_id", userId).gte("day", since).order("day");
  if (accountKey) query = query.eq("account_key", accountKey);
  const { data, error } = await query;
  if (error) return json({ ok: false, error: error.message }, 500);
  return json({ ok: true, days: data ?? [] });
}

function cors(res: Response): Response {
  const headers = new Headers(res.headers);
  headers.set("Access-Control-Allow-Origin", "*");
  headers.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  headers.set("Access-Control-Allow-Headers", "authorization, x-gak-client-id, content-type");
  return new Response(res.body, { status: res.status, headers });
}

async function route(req: Request): Promise<Response> {
  const url = new URL(req.url);
  // The function name prefix is stripped by Supabase routing; accept it either way.
  const path = url.pathname.replace(/^\/tokencentral-sync/, "") || "/";
  if (path === "/health") return json({ ok: true });

  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer /i, "").trim();
  if (!token) return json({ ok: false, error: "unauthorized" }, 401);
  const clientId = (req.headers.get("x-gak-client-id") ?? "").trim() || null;
  let identity: GakIdentity | null;
  try {
    identity = await verifyGakToken(token, clientId);
  } catch (error) {
    if (error instanceof UpstreamError) return json({ ok: false, error: "identity_upstream_unavailable" }, 503);
    throw error;
  }
  if (!identity) return json({ ok: false, error: "unauthorized" }, 401);

  const db = serviceClient();
  if (req.method === "POST" && path === "/push") {
    let body: any;
    try {
      body = await req.json();
    } catch {
      return json({ ok: false, error: "invalid_body" }, 400);
    }
    if (identity.verified !== "session") return json({ ok: false, error: "writes_require_device_session" }, 403);
    if (JSON.stringify(body).length > 1_000_000) return json({ ok: false, error: "body_too_large" }, 413);
    return await handlePush(db, identity.userId, body);
  }
  if (req.method === "GET" && path === "/latest") return await handleLatest(db, identity.userId);
  if (req.method === "GET" && path === "/history") return await handleHistory(db, identity.userId, url);

  return json({ ok: false, error: "not_found" }, 404);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return cors(new Response(null, { status: 204, headers: { "Access-Control-Max-Age": "86400" } }));
  }
  return cors(await route(req));
});
