/**
 * Runs the same price through public.calc_price and src/lib/domain/pricing.ts
 * and fails on any disagreement. The parent sees the TypeScript figure while
 * choosing and is charged the SQL one, so the two must match to the halala.
 *
 *   NODE_PATH=... node supabase/tools/compare_pricing.js
 */
const { Client } = require("pg");

const PG = { host: process.env.PGHOST || "/home/claude/pgrun", user: "postgres", database: "masar" };

/** Mirror of calcPrice in src/lib/domain/pricing.ts, kept deliberately literal. */
function calcPriceTs(a, s) {
  const round = Math.round;
  const line = a.days * a.rateH * a.units + a.days * (a.attendantFeeH ?? 0);
  const sibPct = a.siblingPct ?? 0;
  const sib = sibPct > 0 && a.units > 1 ? round((a.days * a.rateH * (a.units - 1) * sibPct) / 100) : 0;
  const t1 = a.t1Days ?? s.t1Days;
  const t2 = a.t2Days ?? s.t2Days;
  const pct = a.days > t2 && a.t2Pct > 0 ? a.t2Pct : a.days > t1 && a.t1Pct > 0 ? a.t1Pct : 0;
  const disc = round((line * pct) / 100);
  const drv = line - sib - disc;
  const fee = round((drv * s.feeBp) / 10000);
  const vat = round((drv * s.vatBp) / 10000) + (s.vatOnFee ? round((fee * s.vatBp) / 10000) : 0);
  return { lineH: line, discountPct: pct, discountH: disc, siblingPct: sibPct, siblingH: sib, driverH: drv, vatH: vat, feeH: fee, totalH: drv + vat + fee };
}

const CASES = [];
// A spread wide enough to catch rounding drift, not a tidy set of round numbers.
for (const rateH of [1500, 2500, 3333, 5000, 7777, 12500]) {
  for (const units of [1, 2, 3, 7]) {
    for (const days of [1, 5, 10, 11, 20, 21, 22, 44]) {
      for (const [t1Pct, t2Pct] of [[0, 0], [5, 10], [3, 7], [20, 20]]) {
        for (const [t1Days, t2Days] of [[10, 20], [5, 15], [1, 2]]) {
          for (const siblingPct of [0, 10, 15]) {
            CASES.push({ rateH, units, days, attendantFeeH: 0, t1Pct, t2Pct, t1Days, t2Days, siblingPct });
          }
        }
      }
    }
  }
}
// And a few with the whole-bus attendant fee in play.
for (const attendantFeeH of [1000, 2500]) {
  CASES.push({ rateH: 30000, units: 1, days: 20, attendantFeeH, t1Pct: 5, t2Pct: 10, t1Days: 10, t2Days: 20, siblingPct: 0 });
  CASES.push({ rateH: 30000, units: 1, days: 21, attendantFeeH, t1Pct: 5, t2Pct: 10, t1Days: 10, t2Days: 20, siblingPct: 0 });
}

(async () => {
  const c = new Client(PG);
  await c.connect();

  const sr = await c.query(`select public.pricing_settings() as s`);
  const raw = sr.rows[0].s;
  const s = { vatBp: raw.vatBp, feeBp: raw.feeBp, vatOnFee: raw.vatOnFee, t1Days: raw.t1Days, t2Days: raw.t2Days };
  process.stderr.write(`settings: ${JSON.stringify(s)}\n`);

  const FIELDS = ["lineH", "discountPct", "discountH", "siblingPct", "siblingH", "driverH", "vatH", "feeH", "totalH"];
  let bad = 0;

  for (const a of CASES) {
    const r = await c.query(
      `select public.calc_price($1::bigint, $2::int, $3::int, $4::bigint, $5::int, $6::int, $7::int, $8::int, $9::int) as p`,
      [a.rateH, a.units, a.days, a.attendantFeeH, a.t1Pct, a.t2Pct, a.t1Days, a.t2Days, a.siblingPct],
    );
    const sql = r.rows[0].p;
    const ts = calcPriceTs(a, s);
    for (const f of FIELDS) {
      if (Number(sql[f]) !== Number(ts[f])) {
        bad++;
        if (bad <= 10) {
          process.stderr.write(`MISMATCH ${f}: sql=${sql[f]} ts=${ts[f]} for ${JSON.stringify(a)}\n`);
        }
        break;
      }
    }
  }

  await c.end();
  process.stderr.write(`${CASES.length} cases checked, ${bad} mismatched\n`);
  process.exit(bad ? 1 : 0);
})().catch((e) => {
  process.stderr.write(`FAILED: ${e.message}\n`);
  process.exit(1);
});
