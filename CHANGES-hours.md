# Masar — working hours now follow the routes

> "These times are outside your working hours on: Sunday, Monday, Tuesday,
> Wednesday, Thursday. Change the times or your hours first."

You asked why working hours exist at all, given that a driver with a route
will drive at the route's times. You were right, and the answer is that they
did nothing else.

## What they were actually doing

I traced every reader of `working_hours`:

| Reader | What it did with them |
|---|---|
| `driver_save_service` | **refused the save** when a route's times fell outside |
| `driver_submit` | refused the application until a weekly window existed |
| `driver_save_hours` / `hours_conflicts` | warned which bookings an *hours* edit would disturb |
| `driver_bundle` | returned them to the hours editor |

Nothing else. Not `search_services`, not `get_service`, not `build_quote`,
not `create_booking` — no parent ever saw them, no match or price depended on
them. A driver declared a weekly window, then declared the same thing again
per route, and the system blocked them when the two disagreed.

Worse, the submit requirement asked for the impossible order: a driver
publishes routes *after* approval, so at the point of submitting they had no
route to derive hours from and had to invent a window.

## What it does now

**The route is the declaration.** Saving a service writes the envelope of its
own times into `working_hours` — earliest pickup to latest drop-off, per
weekday, across all of that driver's live routes. The check that used to
refuse the save is gone.

For a seeded driver with two routes, the derived hours came out as:

```
Sun 06:15–19:45   Mon 06:15–14:00   Tue 06:15–19:45
Wed 06:15–14:00   Thu 06:15–19:45
```

The table and `times_fit_hours` stay, because the booking-conflict engine
reads them to tell a driver which trips an edit would disturb — that warning
is real and worth keeping. They are now derived rather than declared.

### Removed from the driver's path

- The **Working hours** panel at the top of the Services → availability tab.
  That tab is now "Days off & seats" and holds the two things that aren't
  implied by a route: days off, and per-date seat changes.
- The **Hours step** in onboarding. The wizard is six steps now — Account,
  Identity, Licence & vehicle, Prices, Payouts, Review — and a driver part way
  through the old seven-step run is clamped onto Review rather than landing
  past the end.
- `hours-editor.tsx`, the "outside your working hours" message, and the
  error branch that displayed it.

## Migration

`0009_hours_from_services.sql`. Safe to re-run. It:

1. adds `hours_from_services(driver, from)` — the per-weekday envelope,
2. adds `sync_working_hours(driver, from)` — writes it,
3. replaces `driver_save_service` with the same body minus the `outside_hours`
   loop, plus a `sync_working_hours` call after the version rows are written,
4. replaces `driver_submit` without the `hours` requirement,
5. **backfills every existing driver**, so nothing already booked reports a
   conflict against a window that is no longer maintained.

Steps 3 and 4 ship the complete function bodies, taken from what `0007` left
installed, so the migration cannot drift from the functions it replaces.

Run it after `0004` and `0007`, which are still outstanding from the last
round.

## How this was checked

- **The failing state, reproduced.** I narrowed a driver's declared hours to
  10:00–11:00 and saved a route running 06:15–14:00. Before: `outside_hours`.
  After: the save goes through, and `working_hours` is rewritten to
  06:15–19:45 / 06:15–14:00.
  It still stops at the *booking* conflict check when live bookings would be
  disturbed — a different and correct guard, with its own "apply from" dialog.
- **Through the UI**, as a bus driver: the availability tab shows no hours
  editor, and setting the outbound to 05:05–05:50 and saving raises nothing.
- **Onboarding**, as a draft driver whose saved step was the old 7: the
  stepper reads "Step 6 of 6 · Review" with no Hours between Payouts and
  Review, and submitting with `hours: []` returns 200 and moves the
  application to `submitted`.
- All nine migrations apply to an empty database in order, and `0009`
  re-applies cleanly.
- 64 page loads across parent, driver and admin in both languages: no
  crashes, no console errors.
- Parent booking end to end again: `MS-V6TNNS`, confirmed.
- 113 tests pass; `next build` compiles with no warnings; `tsc` and `eslint`
  clean.

## One thing I left alone

`driver_save_hours` still exists and still raises `services_outside_hours`,
but nothing in the app calls it now that the editor is gone. I left the
function in place rather than dropping it, so no existing grant or dependency
breaks; it can go in a later cleanup.
