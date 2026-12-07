import {
  buildMessage,
  chunk,
  deadlineMessage,
  dueDeadlineWindows,
  encodeData,
  isDeadToken,
  KAMSA_CHANNEL,
  mapLimit,
  resultMessage,
} from "./fcm.ts";

function assertEquals(actual: unknown, expected: unknown) {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) throw new Error(`expected ${e}, got ${a}`);
}

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

Deno.test("buildMessage carries title/body/route on the kamsa channel", () => {
  const msg = buildMessage("tok123", {
    title: "نتائج الجولة 4 نزلت",
    body: "جبت 51 نقطة",
    route: "/standings",
    data: { kind: "results" },
  });

  assertEquals(msg.message.token, "tok123");
  assertEquals(msg.message.notification.title, "نتائج الجولة 4 نزلت");
  assertEquals(msg.message.notification.body, "جبت 51 نقطة");
  assertEquals(msg.message.data, { kind: "results", route: "/standings" });
  assertEquals(msg.message.android.priority, "HIGH");
  assertEquals(msg.message.android.notification.channel_id, KAMSA_CHANNEL);
});

Deno.test("buildMessage defaults the route and rejects empty input", () => {
  const msg = buildMessage("t", { title: "x", body: "" });
  assertEquals(msg.message.data.route, "/");

  let threw = false;
  try {
    buildMessage("", { title: "x", body: "y" });
  } catch {
    threw = true;
  }
  assert(threw, "empty token must throw");

  threw = false;
  try {
    buildMessage("t", { title: "", body: "y" });
  } catch {
    threw = true;
  }
  assert(threw, "empty title must throw");
});

Deno.test("encodeData drops nulls and non-strings", () => {
  assertEquals(
    encodeData({ a: "1", b: "", c: undefined as unknown as string }),
    { a: "1" },
  );
});

Deno.test("isDeadToken only prunes genuinely dead registrations", () => {
  assert(isDeadToken(404, ""), "404 is dead");
  assert(isDeadToken(404, "Requested entity was not found."), "404 body is dead");
  assert(
    isDeadToken(400, '... "errorCode": "UNREGISTERED" ...'),
    "UNREGISTERED is dead",
  );
  assert(!isDeadToken(429, "quota"), "quota is retryable");
  assert(!isDeadToken(500, "backend error"), "5xx is retryable");
  assert(!isDeadToken(400, "INVALID_ARGUMENT: bad topic"), "other 400s are retryable");
});

Deno.test("chunk splits evenly and keeps order", () => {
  assertEquals(chunk([1, 2, 3, 4, 5], 2), [[1, 2], [3, 4], [5]]);
  assertEquals(chunk([], 2), []);
});

Deno.test("mapLimit respects the limit and keeps result order", async () => {
  let active = 0;
  let peak = 0;
  const out = await mapLimit([1, 2, 3, 4, 5, 6, 7], 3, async (n) => {
    active++;
    peak = Math.max(peak, active);
    await new Promise((r) => setTimeout(r, 1));
    active--;
    return n * 2;
  });
  assertEquals(out, [2, 4, 6, 8, 10, 12, 14]);
  assert(peak <= 3, `peak concurrency was ${peak}`);
});

Deno.test("resultMessage phrases scores humanly", () => {
  const scored = resultMessage(4, 51);
  assertEquals(scored.title, "نتائج الجولة 4 نزلت");
  assert(scored.body.includes("51"), "body mentions the points");
  assertEquals(scored.route, "/standings");

  const zero = resultMessage(4, 0);
  assert(!zero.body.includes("0 "), "zero is not phrased as a score");
});

Deno.test("deadlineMessage uses the right window", () => {
  assertEquals(deadlineMessage(5, "1h").title, "باقي ساعة على إقفال التشكيلة");
  assertEquals(deadlineMessage(5, "24h").title, "باقي يوم على إقفال التشكيلة");
  assertEquals(deadlineMessage(5, "1h").route, "/pitch");
});

Deno.test("dueDeadlineWindows fires each window once, in order", () => {
  const H = 3600_000;
  const deadline = 100 * H;
  // More than a day out: nothing due yet.
  assertEquals(dueDeadlineWindows(deadline, deadline - 25 * H), []);
  // Inside 24h but outside 1h.
  assertEquals(dueDeadlineWindows(deadline, deadline - 23 * H), ["24h"]);
  assertEquals(dueDeadlineWindows(deadline, deadline - 2 * H), ["24h"]);
  // Inside the last hour: both windows are due (the scanner skips the 24h one
  // if it was already marked sent).
  assertEquals(dueDeadlineWindows(deadline, deadline - 30 * 60_000), ["24h", "1h"]);
  // Past the deadline: silent.
  assertEquals(dueDeadlineWindows(deadline, deadline + H), []);
});