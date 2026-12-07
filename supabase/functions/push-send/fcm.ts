// Pure helpers for the FCM v1 HTTP API — no network, unit-tested in fcm_test.ts.

export type PushPayload = {
  title: string;
  body: string;
  /** Client route to open on tap, e.g. "/standings" or "/pitch". */
  route?: string;
  data?: Record<string, string>;
};

export type FcmMessage = {
  message: {
    token: string;
    notification: { title: string; body: string };
    data: Record<string, string>;
    android: {
      priority: "HIGH" | "NORMAL";
      notification: { channel_id: string; sound: string };
    };
  };
};

/** Android channel created by the Flutter app (see PushService). */
export const KAMSA_CHANNEL = "kamsa_default";

/**
 * FCM `data` values must be strings; nulls are dropped rather than stringified
 * to "null" (which the client would happily render).
 */
export function encodeData(data?: Record<string, string>): Record<string, string> {
  const out: Record<string, string> = {};
  for (const [k, v] of Object.entries(data ?? {})) {
    if (typeof v === "string" && v.length > 0) out[k] = v;
  }
  return out;
}

export function buildMessage(token: string, payload: PushPayload): FcmMessage {
  if (!token) throw new Error("empty_token");
  if (!payload.title) throw new Error("empty_title");

  return {
    message: {
      token,
      notification: { title: payload.title, body: payload.body ?? "" },
      data: encodeData({ ...payload.data, route: payload.route ?? "/" }),
      android: {
        priority: "HIGH",
        notification: { channel_id: KAMSA_CHANNEL, sound: "default" },
      },
    },
  };
}

/**
 * FCM reports a deleted/uninstalled token as 404 UNREGISTERED, or as a 400
 * INVALID_ARGUMENT mentioning the registration token. Those rows are pruned;
 * every other failure is retried on the next push.
 */
export function isDeadToken(status: number, body: string): boolean {
  if (status === 404) return true;
  const b = body.toLowerCase();
  return (
    b.includes("unregistered") ||
    b.includes("registration-token-not-registered") ||
    (status === 400 && b.includes("invalid registration token"))
  );
}

export function chunk<T>(items: T[], size: number): T[][] {
  if (size <= 0) throw new Error("bad_chunk_size");
  const out: T[][] = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}

/** Runs `fn` over `items` with a fixed concurrency, preserving result order. */
export async function mapLimit<T, R>(
  items: T[],
  limit: number,
  fn: (item: T) => Promise<R>,
): Promise<R[]> {
  const results = new Array<R>(items.length);
  let next = 0;
  const workers = Array.from({ length: Math.max(1, Math.min(limit, items.length)) }, async () => {
    while (true) {
      const i = next++;
      if (i >= items.length) return;
      results[i] = await fn(items[i]);
    }
  });
  await Promise.all(workers);
  return results;
}

export function resultMessage(gwNumber: number, points: number): PushPayload {
  return {
    title: `نتائج الجولة ${gwNumber} نزلت`,
    body: points > 0
      ? `جبت ${points} نقطة في الجولة ${gwNumber}. شوف ترتيبك.`
      : `الجولة ${gwNumber} انتهت — افتح الترتيب وشوف وضعك.`,
    route: "/standings",
    data: { kind: "results", gw: String(gwNumber) },
  };
}

export function deadlineMessage(gwNumber: number, window: "24h" | "1h"): PushPayload {
  const when = window === "1h" ? "ساعة" : "يوم";
  return {
    title: `باقي ${when} على إقفال التشكيلة`,
    body: `الجولة ${gwNumber} بتقفل قريب — ظبّط تشكيلتك وكابتنك قبل ما يفوتك القطار.`,
    route: "/pitch",
    data: { kind: "deadline", gw: String(gwNumber), window },
  };
}

/**
 * Reminder windows that are due for a gameweek closing at [deadlineAt]
 * (epoch ms) at time [now] (epoch ms). Empty when the deadline is more than a
 * day away or already passed.
 */
export function dueDeadlineWindows(
  deadlineAt: number,
  now: number,
): ("24h" | "1h")[] {
  const due: ("24h" | "1h")[] = [];
  if (now >= deadlineAt) return due;
  if (now >= deadlineAt - 24 * 3600_000) due.push("24h");
  if (now >= deadlineAt - 1 * 3600_000) due.push("1h");
  return due;
}