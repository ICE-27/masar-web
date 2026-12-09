# Masar — the driver-page crash, and five changes to the service editor

Round after "Review round: 45 comments" (`4a4fefe`, live on ksamasar.com).

---

## 1. The crash: what it actually was

A parent clicking **View details** on any driver got

> Application error: a client-side exception has occurred while loading www.ksamasar.com

I reproduced it on the live site as a guest and read the console:

```
Uncaught TypeError: Cannot read properties of undefined (reading 'length')
  at service/page-b6f88ebd9b5eb922.js
```

Then I called the live `get_service` RPC directly and compared its payload with
what the page reads. The driver object came back with **no `reviews`, no
`rating`, no `ratings`, no `age`**, and the service with **no `nameAr`**:

| Field the page reads | Supplied by | On production |
|---|---|---|
| `driver.reviews` | `0004_reviews_and_ratings.sql` | **missing** |
| `driver.rating`, `driver.ratings`, `driver.age` | `0004` | **missing** |
| `service.nameAr`, `driver.bioAr` | `0007_arabic_and_districts.sql` | **missing** |
| `discounts.t1Days`, `t2Days` | `0006` | present |

So `driver.reviews.length` threw, and because that happens during render,
React unmounted the whole page rather than the reviews section.

**The cause is the deploy model, not one bad line.** Vercel publishes the
client the second a commit lands; the migrations are run by hand in the
Supabase SQL editor afterwards. In between, the code asks for columns the
database does not have yet. That window will exist on every future deploy.

### The fix

`src/lib/data/shape.ts` — one normalising boundary that both
`searchServices()` and `getService()` pass through. Every field a later
migration adds gets its empty value there, so a database a migration behind
loses a *section* instead of the page.

The tier thresholds deliberately fall back to the platform defaults (10 and
20 days) rather than to zero — a zero threshold would advertise the
long-booking discount on the first day booked.

Ten tests in `tests/shape.test.ts` pin this, built from the exact payload
production was serving.

### You still need to run two migrations

The fix stops the crash. It does not add the missing data — no star ratings,
no parent reviews, and Arabic route names fall back to English until you run:

```
0004_reviews_and_ratings.sql     ← then: select public.seed_ratings();
0007_arabic_and_districts.sql    ← also adds 36 districts, طيبة among them
```

Worth re-running all of `0003`–`0008` in order; they are all idempotent and I
re-verified that on an empty database today. `0003_trips.sql` is still the one
to check first if the admin or driver-day pages misbehave.

---

## 2. Destination name — removed

The box that asked the driver to type a name for a destination they had just
dropped on the map is gone. The name now comes from, in order:

1. the place they picked in the search box (its title),
2. otherwise the nearest district and city — "Al Aqrabiyah · Khobar",
3. otherwise the city and coordinates.

The save no longer refuses for a missing name, because there can't be one.

## 3. Route: easier to set, and every point removable

The route is now a list where each point says whether it is set, can be
placed again, and can be **removed** — the start and the destination
included. Before, those two could only be replaced, never cleared, and the
only way to see what was set was to read the map.

- Start row: *Place again on the map* · *Remove the start*
- Each stop: editable name · *Move up* · *Move down* · *Remove*
- Destination row: *Place again on the map* · *Remove the destination*

The buttons above the map now show only what is still missing, so there are
two to read instead of three once the route has both ends.

## 4. "until" — removed from the outbound trip

Outbound had three times: *Pickups from*, *until*, *Arrive by*. Drivers read
the middle one as a third time to invent. It is gone; the round runs from the
first pickup to the arrival, which the other two already say.

`pickupEndMin` still goes to the database — set to the arrival time — because
the parent's estimated pickup is interpolated along the route between those
two. The return trip already had exactly two (*Leaves at*, *Last drop-off
by*), so it is unchanged. Parent-facing copy now reads "Pickups from 6:15,
arriving 7:00".

## 5. "Children included" — removed

It duplicated **Seats offered** above it, and the two could disagree. The
private-car card now reads "Covers the 4 seats you offer." and follows that
number. It follows the seats offered *for that route*, not the vehicle's full
capacity, which is what a whole-car booking actually gets.

## 6. Discount percentages — typed, not picked

All three were dropdowns of 0, 3, 5, 7, 10, 12, 15, 20. A driver who wanted
8% had no way to say so. All three are number fields now — both tiers and the
sibling discount — capped at the 50% the database allows, so a larger number
is corrected in the field instead of failing the save with nothing to explain
it.

Verified round trip: typed 12 days / 8%, 25 days / 17%, sibling 13%, saved,
and the row reads `12|8|25|17|13`.

---

## Two things I fixed while in there

**"Each child pays the full daily rate. There is no sibling discount."** was
printed on the service page, the booking wizard and the review — but drivers
can now set a sibling discount. It now says "13% off each child after the
first" when one applies.

**"Sibling discount (1 more children, 13%)"** — the plural engine is
Arabic-shaped and the English message wasn't using it. Now "1 more child" /
"2 more children".

Also: three raw `<input>`/`<textarea>` elements were passing the form's
`invalid` flag straight to the DOM, which made React warn on every keystroke
on Find a ride and Request a route. They use the styled components now.

---

## How this was checked

Local stack: Postgres 16 with a Supabase shim, all eight migrations applied in
order, `seed_demo` + `seed_ratings` + `seed_route_requests`, and a fake
Supabase REST/Auth server so the real RPCs and RLS policies are exercised.

- **The crash, against production's shape.** A `MASAR_LEGACY=1` mode strips
  exactly the fields 0004 and 0007 supply. The service page renders in both
  Arabic and English against it, and so does Find a ride.
- **The whole parent booking, twice, end to end.** Sign in → Find a ride →
  pickup → 20 days → a driver's page → Book → children → review → Send
  request → **confirmed**, `MS-RZ8SKT`, "Waiting for the driver", with the
  22-day trip calendar. Price breakdown checked by hand: 22 × SAR 22 × 2 =
  968, sibling 13% on the second child = −62.92, long-term 8% = −77.44,
  driver's price 827.64, VAT 124.15, fee 82.76.
- **64 page loads** across parent, driver and admin, in both languages: no
  crashes, no console errors.
- **The five editor changes, as rendered**, for both a bus driver and a car
  driver: no Destination name, no Children included, outbound labels exactly
  *Pickups from* and *Arrive by*, all six row actions present, five number
  inputs for the discounts.
- 113 unit tests pass; `next build` compiles with no warnings; `tsc --noEmit`
  clean.

## One thing worth your decision

On a route whose area doesn't cover the parent's address, the review screen
says *"You can still send the request; the driver decides"* and then disables
**Send request** with *"Your address is too far from this driver's route."*
Two different checks — outside the listed districts (soft) and beyond the
driver's matching limit (hard) — and the copy of the first contradicts the
behaviour of the second. I left the booking rules alone; tell me which you
want and I'll make them agree.

## Not done

The payment gateway still needs a merchant account in your name, National
Address lookup still needs the Saudi Post key, and the single-day refund rule
is still yours to set. Unchanged from the last round's notes.
