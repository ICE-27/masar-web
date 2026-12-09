# The 45 review comments — what was done

Worked through the consolidated list from the expert and customer interviews.
Every change is a separate git commit so any one of them can be reverted on its
own.

---

## Read this first: four of the five "errors" are not bugs

Items 1, 2, 3 and 5 — the "Application error" on choosing a driver, the
"حدث خطأ ما" on the driver's day view, the same on the admin Services and
Parents pages, and the error on pressing Book — **are not code faults.**

I loaded all thirty signed-in pages as each of the three roles against a
database that has migrations 0003–0008 applied. Every page returned 200 with
no JavaScript errors, including the three that fail on the live site. A
booking ran from search to the confirmation page: reference `MS-ZJX2DK`,
"Waiting for the driver" on screen.

The cause is that **migration `0003_trips.sql` was never run on the production
Supabase**, and the December code was never pushed. `driver_today()`,
`admin_services()`, `admin_parents()` and `admin_activity()` all live in 0003.
The pages call functions the live database does not have.

Item 4 ("returning back causes an error") is the same story: back and forward
across twenty-two page transitions raised no error.

**No code change fixes those five. They need the migrations run and the code
pushed.**

---

## To deploy

### 1. Supabase → SQL Editor, in order, once each

| File | What it adds |
|---|---|
| `0003_trips.sql` | Trip days, live tracking, the admin pages. **This is the one that is missing.** |
| `0004_reviews_and_ratings.sql` | Driver star ratings and parent comments |
| `0005_route_requests.sql` | Route requests and "Seats to fill" |
| `0006_pricing_and_address.sql` | Driver-set discount days, sibling discount, driver National Address |
| `0007_arabic_and_districts.sql` | Arabic route names and bios, 36 missing districts |
| `0008_absence.sql` | Parent marks a child absent for one day |

Then, for the demo data, once each:

```sql
select public.seed_ratings();
select public.seed_route_requests();
```

All eight migrations were applied to an empty database in order with no
errors, and each was re-run against an already-migrated database with no
errors, so running one twice is safe.

### 2. Push the code and let Vercel build

### 3. Set the VAT registration number

Admin → Settings → VAT registration number. Until it is set, what Masar issues
is labelled a receipt rather than a tax invoice, because without the number
ZATCA does not treat it as one. The settings page says so.

## To roll back

Each change is its own commit — `git log --oneline` lists them. Vercel also
keeps every previous deployment; "Promote to Production" on the last one puts
the old site back in seconds without touching the code.

The migrations only add. Nothing in 0006, 0007 or 0008 drops or rewrites an
existing column, so rolling the code back does not need a database rollback.

---

## Item by item

### Already working — the live site is behind

| # | Comment | Note |
|---|---|---|
| 1 | "Application error" choosing a driver | Fixed in the December build. Needs the deploy. |
| 2 | Driver's day view error | `driver_today()` is in migration 0003, never run. |
| 3 | Admin Services and Parents error | `admin_services()`, `admin_parents()` in 0003. |
| 4 | Going back causes an error | 22 back/forward transitions, no error. Steps 2–7 of the driver sign-up and both later steps of the parent sign-up already carry Back. |
| 5 | Error on pressing Book | Booking verified through to the confirmation page. |
| 18 | Price shows before a child is chosen | Already guarded — no total until children and dates are both chosen. |
| 21 | Clear status at every stage | The booking page already carries a five-stage track, status badges and countdowns. |
| 22 | "Today's trips" page | Already built: start trip, passenger list, "child boarded". |
| 26 | Arabic plural errors | Already fixed — the plural engine handles ١٠ يومًا، ٢٢ رحلة correctly. |
| 27 | Dates in GMT not Riyadh | Already fixed via `riyadh_today()`. |
| 31 | Dummy ratings for the demo | `seed_ratings()` builds 48 ratings across 10 drivers. |
| 33 | Parents list page | Already built, with search. |
| 35 | Notification and operations log | Already built at Admin → Activity. |
| 39 | Payment status, invoices, receipts | Payment status, the payments panel and downloadable invoices all exist. See the open question below on the gateway. |
| 41 | "Preview live trip" on the landing page | Already there — the hero shows the tracking screen, labelled as an example. |
| 42 | Guest browsing before registration | Already there — "Browse drivers as a guest" on the role screen. |
| 43 | One-tap share trip link | Already there — a share button on the tracking page. |
| 45 | Flexible booking | Already there: recurring, specific dates or a single trip, with weekday choice and date exclusions. The missing half — recording an absence — was built this round. |

### Built this round

**Duplicates removed (6, 7, 8, 9, 10)**
- The Schedule page read as a second copy of Services. Hours and days off are a
  tab on Services now. `/driver/schedule` still resolves for old links.
- In Add Service the destination had its own label, hint, search box and "pick
  on map" button in Basics *and* again on the route map below. It lives only
  with the map now.
- The shared/private pair of switches said the same thing as "Offer this"
  inside each price card. The cards are the single switch.
- "Most children per family" is gone — a family may take as many seats as the
  vehicle has.
- The ID issue date was already out of the sign-up form.

**Map and search (11, 14)**

The map "doesn't search for places" because OpenStreetMap knows Saudi roads
well but almost none of the schools, malls and hospitals people navigate by.
Search now matches, in the browser before any network call:

- Masar's own destinations
- all 71 districts
- a 36-landmark list — KFUPM, Ithra, Mall of Dhahran, Rashid Mall, the
  corniches, the main hospitals, the causeway, Tarout Castle and so on

with Arabic folded, so مدرسه matches مدرسة and الاهليه matches الأهلية. It
works offline and two characters is enough, because district names are short.
OpenStreetMap is still asked, but its bounding box is a ranking preference now
rather than a fence that was dropping schools just outside it.

**Driver-set discounts and a sibling discount (15, 17)**

Long-booking discounts were fixed at "more than 10 days" and "more than 20
days", set once for the whole platform. A driver now sets the days as well as
the percent, per route. They may also offer a percentage off every child after
the first — off by default, because drivers said it should be their call.

`calc_price` in SQL and `pricing.ts` in the browser were checked against each
other over **6,916 combinations** of rate, children, days, both tiers and the
sibling percent, with no disagreement. The parent is charged the figure they
were shown.

**Totals while comparing (16)**

Search has a "how many school days" control. With it set, each card shows the
real total with VAT and the Masar fee included, and what the discount actually
saves — instead of a daily rate to multiply in your head.

**Fewer booking steps (20)**

A step with a single possible answer is answered for the parent and left out.
A service with one vehicle type and one leg option skips the Trip step; a
parent with one saved address skips Pickup. Verified at four steps instead of
five. The note moved to the review, which is where it belonged — the last
screen before the driver sees it.

**National Address (12, 23)**

Already required and validated for a parent's address. Now required at driver
sign-up too, validated as four letters and four digits and stored uppercase.
See the open question below on searching by it.

**Child safety (29)**

The emergency contact name and mobile are required. The medical and
driver-notes questions are asked outright, with "nothing to report" as a real
answer — silence is not one. A child who already has notes counts as answered.

**Mixed languages (25)**

Route names and driver bios now hold both languages, either covering for the
other. The car colour goes through the existing translation. The model year
prints in the page's digits without a thousands separator, which made 2022 read
as a quantity. Checked: no Latin leaks on `/ar`, `/ar/search`, `/ar/drivers` or
a driver's own page.

**The district mismatch (28)**

The search said طيبة and the price said حي أحد. The matching code was not at
fault: **طيبة was not in the districts table at all**, so the nearest-centre
fallback silently chose أحد. 36 districts added across the six cities (35 → 71),
the name match folds Arabic, and where a fallback still happens the booking
screen now says which district the price used and why.

**Female drivers for girls (30)**

Mothers raised this more than anything else and it was buried far down the
page. It sits in the hero now, and its link applies the filter rather than only
making the claim.

**Boys and girls (24)**

A driver with a mixed bus can now say so. The service record always supported
it; the form only ever offered boys or girls.

**Why each document is required (36, 40)**

Every driver document explains why Masar asks for it — the police certificate
within 12 months, the first-aid certificate, passenger insurance. A reviewer
read the "13/13" counter as a bug; it is correct, and the line now says so: a
car needs 11, a bus needs 13, and the two bus-only documents carry a badge.

**Admin (32, 34, 37, 38)**

- `admin_route_requests()` existed from the start with **no page to show it**,
  so families asking for a route nobody drives sat unread. There is a page now,
  with search, a status filter and which drivers put their hand up.
- The ratings page listed each review's tags but never added them up, so a
  complaint made twenty times looked no different from one made once. The tags
  are counted and ranked by how many came with a low rating.
- The booking table's status was only reachable by scrolling sideways. It sits
  beside the reference now.
- The city on the parents list and the route name on the services list read in
  English on the Arabic page.
- The VAT number is validated as a Saudi number (15 digits, starting and ending
  with 3), the settings page warns while it is unset, and until it is set the
  invoice calls itself a receipt rather than claiming to be a tax invoice.

**Recording an absence (44, 45)**

`booking_dates.state` already allowed `'absent'` — the data model anticipated
it — but nothing ever set it and there was no control, so a parent whose child
was ill had to telephone. Tapping a day still to come on the booking page tells
the driver not to wait at the door; tapping again puts it back. The driver's
side already handled it: the house drops out of the route, the passenger count
excludes the child, and nobody is prompted to board them.

No money moves. The seat stays held and the driver is still paid, because they
planned the route around that child. See the open question below.

---

## Open questions — yours to decide

**The payment gateway (39).** Payment status, the payments panel, invoices and
receipts all work. What is simulated is the gateway itself. Going live needs a
merchant account with Moyasar, HyperPay or Tap, their keys in the Vercel server
environment, and their hosted payment page — their page, not ours, so card
numbers never touch Masar. I have not wired one in: it needs an account in your
name and a signed agreement, and I will not handle real card data. Everything
around it is ready for it.

**Searching by National Address (12).** The field is required and validated on
both sides, and the search recognises the code format. Turning a short code
into a map pin needs the Saudi Post (SPL) National Address API and a key from
them — it cannot be worked out offline. Until then the code is stored and
passed to the driver so they find the door, and the pin comes from the map.

**Single-day refunds (45).** Marking an absence is built and charges the day.
Whether a day cancelled with, say, three days' notice should be refunded, and
how much, is a pricing decision. Say what the rule should be and I will build
it — the refund machinery (`refund_dates`) is already there.

**The sibling discount default.** Currently off for every service. If Masar
wants to encourage it, it could default to a few percent on new services
instead.

---

## Not done

- **A 15-second walkthrough video (41).** You rejected videos last round, so I
  built only the widget half of that item — which already existed.
- **Wallet withdrawal to a bank account.** Carried over from last round.
- **One bus per screen for owners with several vehicles.** Carried over.
- **A performance pass.** Carried over.

---

## How this was checked

- 101 unit tests pass, including 17 new ones on the place gazetteer and Arabic
  folding, 11 on the new discount maths and 6 on the district matching.
- `calc_price` compared with `pricing.ts` across 6,916 price combinations: no
  disagreement.
- All 30 signed-in pages loaded as admin, driver and parent: every one 200, no
  JavaScript errors, no horizontal overflow.
- The 9 public pages, in both languages: same.
- A booking driven through the browser from search to the confirmation page.
- The absence control driven through the browser: marked, legend updated, put
  back.
- `next build` completes with no errors and no warnings.
- All 8 migrations applied to an empty database in order, and each re-run
  against a migrated one, with no errors.

One thing I could not check: the map tile servers
(`tile.openstreetmap.org`, `server.arcgisonline.com`) and the two geocoders
(`photon.komoot.io`, `nominatim.openstreetmap.org`) are not reachable from the
machine I work on, so routes draw on blank backgrounds in my screenshots and I
could not exercise the remote place search. They run in the parent's browser,
so they will work on the live site — but that part is reasoned, not observed.
The local gazetteer, which is the fix for "the map doesn't search for places",
*is* fully tested, because it needs no network.
