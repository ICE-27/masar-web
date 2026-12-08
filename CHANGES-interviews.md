# Interview round — what changed

Built from the 5 expert and 25 customer interviews. Each item names the people who asked for it.

## Before anything else: the live site is behind

`www.ksamasar.com` is running the 6 November commit. Everything from December — the booking-page crash fix, the Arabic number fixes, the trip-day screens, live tracking, the admin pages — has never been deployed. **The booking error you hit is that old build, not a new bug.** Deploy this and it goes away.

## To deploy

1. In Supabase → SQL Editor, run in order, once each:
   - `supabase/migrations/0003_trips.sql` (if you have not already)
   - `supabase/migrations/0004_reviews_and_ratings.sql`
   - `supabase/migrations/0005_route_requests.sql`
2. For the demo data, run once each:
   - `select public.seed_ratings();`
   - `select public.seed_route_requests();`
3. Push this code to `ICE-27/masar-web` and let Vercel build it.

## To roll back

Every change is a separate git commit on the `interview-fixes` branch, on top of a `Baseline` commit that is exactly the December build. `git log --oneline` shows them. Vercel also keeps every previous deployment — "Promote to Production" on the last one puts the old site back in seconds, without touching the code.

The migrations only add. Nothing in 0004 or 0005 drops or rewrites an existing table, so rolling the code back does not need a database rollback.

## What changed

**Prices — the biggest cluster of confusion (Turki, Metab, Ali, Ali Almahri, Ibrahim, Abdulrahman)**
- FAQ now answers, in both languages: is the price per child or for all children; does the first price include VAT and the fee; is it one way or does it include the ride home.
- Payment methods shown on the home page, so a parent knows Apple Pay and mada are accepted before starting a booking (Mohammed Saleh, Turki).

**Choosing a driver (Um Faisal, Rida, Ahmed, Fatimah, Mohammad Alsulimani)**
- Drivers now carry a star rating, a rating count and recent parent comments. Every card used to read "New on Masar", which left Um Faisal with no way to choose.
- Driver age and the languages they speak appear on the card and the driver page.
- `seed_ratings()` builds a real rating history for the demo drivers, through the same queries production uses.

**Safety questions that had no answer on the site (Fatimah, Mohammad Alsulimani, Ali)**
- FAQ section "Inside the vehicle": is there a camera, is there an attendant for young children, who is liable and how the insurance is checked.

**Delays and waiting (Metab, Mohammad Alsulimani, Mahdi)**
- FAQ section "Delays, waiting and absences": how long a driver waits (three minutes), what happens when the driver is late, and where Masar operates — including that intercity is not offered yet (Shahid, Ali Almahri).

**Contact (Ali Almahri, Metab, Ali)**
- `+966 59 731 3529` on the contact page, in the footer, and as an urgent-help card for a trip in progress. The contact page used to say "message us on WhatsApp" with no number.

**Readability (Ali AlEid, Norah)**
- Body text one step larger, muted text darkened to 7:1 contrast, Arabic set slightly larger with capped bold weight and more line box, which was clipping letters.

**Home page (Mahdi, Ali Almahri, Ali AlEid)**
- One line under the title saying what Masar is for.
- A "What do you need today?" tile row for the four services.
- The hero map is labelled "Example, not a real trip" — Mahmoud could not tell whether it was live.

**Finding things (Um Nasser)**
- School search matches any word, in either language, with Arabic folded so أ إ آ match ا and ة matches ه.
- The search map now shows destination pins as well as your own, the same pickup-and-destination view drivers get.

**Sign-up (Fatimah, Ahmed, Abdullah)**
- The terms page splits by audience: All / For parents / For drivers, and every section says who it binds. Fatimah found parent and driver rules mixed together.
- "Save and continue later" in the parent sign-up, as the driver sign-up already had.

**Seats to fill — the drivers' most repeated ask (Mohammed Saleh, Khalid, Nasser, Shaker)**
- New driver page listing families waiting on a route that driver already drives, nearest to their own start point first, with seats free on that service. A driver puts their hand up; Masar makes the introduction.
- New public page `/request-route`, which the home page's "Request your route" button now opens, where a parent or a visitor records where they are and where the child needs to go. It used to open the contact form.
- A driver never sees the address, the phone number or the child's name — district, school, days and distance only.

**Booking**
- When a booking is refused (for instance the child is already booked on that service), the message is scrolled into view. The Send button sits in a sticky footer, so a parent could tap it and see nothing happen.

## Not done — these are yours to decide

Sibling discount; who funds the 5%/10% long-booking discount and whether the driver can switch it off; whether the fee stays at 10%; which subscription plans to publish; a trial or discounted first ride; a brighter theme; licensed photographs of drivers and buses; cameras streaming to parents; a mobile app; expansion beyond the Eastern Province; letting parents post their own price.

## Not done — ran out of time, not blocked

Wallet withdrawal to a bank account (Abdulaziz); one bus per screen for owners with more than one vehicle (Nasser); a performance pass (Ahmed); National Address as a search input rather than only an address field; an admin screen for the new route requests (the `admin_route_requests()` function is there, the page is not).
