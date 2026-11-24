# Feature: 002 — Price checks

<!--
File name: .opencode/docs/features/002-price-checks.md (NNN allocated by
init-context when it drafts the feature).
Drafted by init-context from the product interview (revised 2026-11-24: the
sign-in feature was cut and numbers reallocated; tracked products are
amazon.com.mx product pages). Expanded in place by plan-feature, which
replaces every line below with the full feature-template sections. This file
is never renumbered and never deleted.
-->

**Status:** outline
**Drafted by:** init-context, 2026-11-24
**Architecture version:** commit `6cd739e` of `.opencode/docs/architecture.md`

---

## Intent
The part of Dip that replaces re-checking pages by hand: a recurring scheduled
job re-scrapes every tracked amazon.com.mx product with the `nojx` CLI and
appends a timestamped price observation to its history, so the product page
shows how the price moved. When a scrape fails — page unreachable, markup
changed — the last known price stays current, the failure is recorded on the
product, and checking continues on the next schedule.

## Roles touched
- User — anyone who can reach Dip; views a product's price history. The checks
  themselves run unattended. No accounts exist (user decision, 2026-11-24).
- Unauthenticated visitor — everyone: there is no sign-in.
- Outsider — no boundary beyond the network; anyone who can reach the deployed
  instance sees the history too.
- Ordinary member / owner — not applicable: there are no accounts.

## Candidate user stories
- As a user, I want to see a product's price history so I can judge whether
  today's price is actually good.

## Candidate acceptance criteria
1. Given a tracked product, when a scheduled check runs, then a new
   timestamped price observation is appended to its history and the current
   price reflects the latest observation. [interview AC2]
2. Given a product's page is opened, then its price history is visible as
   timestamped values. [interview AC4]
3. Given a scrape fails (unreachable page or changed markup), when a check
   runs, then the last known price stays current, the failure is recorded on
   the product, and checking continues on the next schedule. [interview AC7]
4. Given a paused product (`004-manage-tracking`), when the sweep runs, then
   it is not checked.

## Out of scope
- Target prices and alerts (`003-target-alerts`), edit/pause/remove behavior
  (`004-manage-tracking`).
- Charts: the interview's criterion is "visible as timestamped values" —
  chart components are a later concern.
- Historical backfill, price prediction, currency conversion.
- Checking anything other than the product's own amazon.com.mx URL (no
  cross-shop).

## Depends on
- `001-track-products.md`: products exist, and the `Nojx::Client` wrapper with
  its stubbing pattern and the amazon.com.mx selector spec exist.
- `000-project-setup.md` §2.11: the `nojx` package and its Puppeteer runtime
  in Docker (§2.10) — the scheduled job is the first production consumer.
- `architecture.md` §3: the names `PriceObservation` and `Prices::CheckJob`;
  §4: the job lives at `app/jobs/prices/check_job.rb`, is idempotent and
  accepts an id; scheduled work is registered in `config/recurring.yml`.

## Notes for the planner
- The one flow this feature completes: the schedule re-checks and the history
  grows. Segment two of the release-one flow.
- Open question (`architecture.md` §1.2 #3): the cadence — hourly is proposed
  — and whether the sweep is one global schedule or per-product due times.
  Amazon may throttle or block a chatty scraper; the plan states the request
  pacing and what happens when Amazon starts answering with a captcha or
  robot check page (the selector spec yields no price — that is a failed
  check, not a wrong price).
- Open question: how a failure is "recorded on the product" — the interview
  wording suggests product-level state (e.g. a last-error marker) rather than
  a failed-observation row; the plan decides and updates `architecture.md §3`.
- Interview AC mapping: AC2, AC4, AC7 (criteria 1–3). Criterion 4 anticipates
  `004-manage-tracking`'s pause state.
