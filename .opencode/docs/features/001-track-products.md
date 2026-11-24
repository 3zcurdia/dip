# Feature: 001 — Track products

<!--
File name: .opencode/docs/features/001-track-products.md (NNN allocated by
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
The core of Dip: the user pastes an amazon.com.mx product URL and Dip scrapes
the page with the `nojx` CLI — once, immediately — to capture the product's
title, image and current price, so the product appears right away instead of
at the next scheduled run. The tracked list then shows every product with its
current price and the change since it was added — the at-a-glance answer to
"where do things stand".

## Roles touched
- User — anyone who can reach Dip; adds a product by URL and views the tracked
  list. Dip has no accounts (user decision, 2026-11-24).
- Unauthenticated visitor — everyone: there is no sign-in.
- Outsider — no boundary beyond the network; anyone who can reach the deployed
  instance can use it in full.
- Ordinary member / owner — not applicable: there are no accounts.

## Candidate user stories
- As a user, I want to add an amazon.com.mx product by its URL so that Dip
  watches its price without me re-checking.
- As a user, I want to see every tracked product with its current price and
  change since I added it so I know where things stand at a glance.

## Candidate acceptance criteria
1. Given the tracked list, when a valid amazon.com.mx product URL is
   submitted, then the product appears with its title, image and current price
   scraped from the page. [interview AC1]
2. Given a tracked product, when the list is viewed, then the current price
   and the change since it was added are shown for each product.

## Out of scope
- Scheduled re-checks and price history (`002-price-checks`), target prices
  and alerts (`003-target-alerts`), edit/pause/remove (`004-manage-tracking`).
- Any shop other than amazon.com.mx: amazon.com and other stores are later
  concerns.
- Currency conversion: MXN prices are stored as scraped (integer minor units
  plus a currency, `architecture.md §5`).
- Bulk import, browser extension, public API.

## Depends on
- `000-project-setup.md` §2.11: the `nojx` package (the scrape runs at add
  time) and the React/Tailwind frontend.
- `architecture.md` §3: the names `Product` and `Nojx::Client`.
- `architecture.md` §4: the CLI wrapper lives at `app/services/nojx/`, pages at
  `app/frontend/pages/<controller>/<action>.jsx`.

## Notes for the planner
- The one flow this feature completes: paste an amazon.com.mx product URL →
  immediate first scrape → product listed with title, image and current price.
  Segment one of the release-one flow.
- **The amazon.com.mx selector spec is the key deliverable.** It is a `nojx`
  `--scrape` / `--scrape-file` JSON describing the title, price and image
  selectors on an amazon.com.mx product page, kept in the repo at a path the
  plan chooses, and verified against a real product page before the feature
  closes. Amazon markup changes without warning: the plan must say what the
  spec expects the price text to look like (e.g. `$1,234.56`), how it is
  normalized to integer minor units plus `MXN`, and how a markup change
  surfaces instead of silently recording a wrong price.
- Open question: behavior when the first scrape fails at add time (the
  interview only covered failures during scheduled checks, AC7). Propose and
  ask.
- Open question: what makes a URL acceptable (amazon.com.mx product URLs
  only — which path shapes count, e.g. `/dp/…`; how duplicates are handled),
  and what the list shows when a product has exactly one observation ("change
  since added" = 0).
- This feature introduces the stubbing pattern for the `nojx` CLI and must
  record it in `architecture.md §7`, as §7 requires.
- Interview AC mapping: AC1 here (criterion 1); AC2, AC4 and AC7 go to
  `002-price-checks`; AC3 to `003-target-alerts`; AC5 to `004-manage-tracking`.
  AC6 (the sign-in gate) was removed together with the sign-in feature (user
  decision, 2026-11-24).
