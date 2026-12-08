import { NextRequest, NextResponse } from "next/server";
import { createClient } from "@supabase/supabase-js";

/**
 * POST /api/notify   headers: Authorization: Bearer <driver's access token>
 *                    body: { tripId }
 *
 * Sends the WhatsApp (or SMS) messages a trip produced: "set off", "5 minutes
 * away", "arrived", "on board", "dropped off". The database decides who gets
 * what; this route only delivers. It acts as the signed-in driver, so a driver
 * can only send their own trip's messages.
 *
 * Needs, in Vercel → Settings → Environment Variables (never NEXT_PUBLIC_):
 *   TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, and
 *   TWILIO_WHATSAPP_FROM  e.g. whatsapp:+14155238886 (Twilio sandbox), or
 *   TWILIO_SMS_FROM       e.g. +1XXXXXXXXXX
 * Without them nothing is sent and the in-app notifications still work.
 */

const SID = process.env.TWILIO_ACCOUNT_SID;
const TOKEN = process.env.TWILIO_AUTH_TOKEN;
const WA_FROM = process.env.TWILIO_WHATSAPP_FROM;
const SMS_FROM = process.env.TWILIO_SMS_FROM;

async function send(to: string, body: string): Promise<string | null> {
  const from = WA_FROM ? (WA_FROM.startsWith("whatsapp:") ? WA_FROM : `whatsapp:${WA_FROM}`) : SMS_FROM!;
  const res = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${SID}/Messages.json`, {
    method: "POST",
    headers: {
      authorization: `Basic ${Buffer.from(`${SID}:${TOKEN}`).toString("base64")}`,
      "content-type": "application/x-www-form-urlencoded",
    },
    body: new URLSearchParams({ From: from, To: WA_FROM ? `whatsapp:${to}` : to, Body: body }),
  });
  if (res.ok) return null;
  const j = (await res.json().catch(() => ({}))) as { message?: string; code?: number };
  return `${j.code ?? res.status}: ${j.message ?? "failed"}`.slice(0, 200);
}

export async function POST(req: NextRequest) {
  const auth = req.headers.get("authorization") ?? "";
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const anon = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!auth.startsWith("Bearer ") || !url || !anon) return NextResponse.json({ sent: 0, skipped: "unauthorised" }, { status: 401 });
  let tripId = "";
  try {
    tripId = String(((await req.json()) as { tripId?: string }).tripId ?? "");
  } catch {
    /* handled below */
  }
  if (!/^[0-9a-f-]{36}$/i.test(tripId)) return NextResponse.json({ sent: 0, skipped: "invalid" }, { status: 400 });
  if (!SID || !TOKEN || !(WA_FROM || SMS_FROM)) return NextResponse.json({ sent: 0, skipped: "not_configured" });

  const sb = createClient(url.replace(/\/+$/, "").replace(/\/rest\/v1$/, ""), anon, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: auth } },
  });
  const { data, error } = await sb.rpc("trip_outbox", { p_trip: tripId });
  if (error) return NextResponse.json({ sent: 0, skipped: "not_found" }, { status: 404 });
  const rows = (data ?? []) as { id: number; phone: string; body: string }[];

  const ok: number[] = [];
  const failed: { id: number; error: string }[] = [];
  for (const r of rows.slice(0, 20)) {
    const err = await send(r.phone, r.body);
    if (err) failed.push({ id: r.id, error: err });
    else ok.push(r.id);
  }
  if (ok.length) await sb.rpc("outbox_done", { p_trip: tripId, p_ids: ok, p_error: null });
  for (const f of failed) await sb.rpc("outbox_done", { p_trip: tripId, p_ids: [f.id], p_error: f.error });
  return NextResponse.json({ sent: ok.length, failed: failed.length });
}
