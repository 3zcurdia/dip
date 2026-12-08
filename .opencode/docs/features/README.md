# Feature docs

Every feature of Dip is planned and built from a doc in this directory. The doc
is the contract: the plan agent writes it, the build agent executes it, and the
doc itself records what happened.

## Lifecycle

Every doc moves through these states, in order, and its `**Status:**` line says
where it is:

1. **outline** — written by `init-context`. Intent only: problem, roles,
   stories, candidate acceptance criteria, out of scope, dependencies, and the
   open questions a planner must resolve. No routes, no signatures, no design
   decisions.
2. **draft** — `plan-feature` expanded the outline in place using
   `.opencode/docs/feature-template.md`. Every section is filled and every path
   and signature is written out in full.
3. **approved** — the user read the draft and accepted it. Only approved docs
   are built.
4. **building** — `implement-feature` is executing the doc step by step,
   tests first, recording deviations and drifts as it goes.
5. **done** — every checklist box in §6 is ticked and §7/§8 are filled. The
   feature is in the code and `architecture.md` reflects it.

## Numbering rule

- `000` is always project setup. It is written at init time and never reused.
- `001` and up are allocated by `init-context` when a feature is drafted.
- Docs are never deleted and never renumbered. If a doc is superseded, it keeps
  its number and gains a `Superseded by NNN-name.md` line at the very top, and
  the new doc takes the next unused number.
- The file name is `NNN-<kebab-name>.md`, and the number inside the doc matches
  the number in the file name.
- History: on 2026-11-24, while these docs were still outlines and before any
  planning or building, the user cut the sign-in feature (Dip has no accounts)
  and the draft numbers were reallocated from 002–005 to 001–004. From that
  point on the rule above holds strictly.

## How the three skills relate

- `/init-context` writes this tree: `architecture.md`, `feature-template.md`,
  this file, `000-project-setup.md`, and one outline per first-release feature.
  Docs only — it installs nothing and writes no application code.
- `/plan-feature <NNN-or-request>` expands one outline into a full draft, or
  plans a fresh feature at the next unused number.
- `/implement-feature <NNN>` executes an approved doc: build order first,
  tests alongside the code, then the verification checklist, deviations and
  drifts.

## Index

| File | Status | Intent |
| --- | --- | --- |
| [`000-project-setup.md`](000-project-setup.md) | done | Scaffold: Vite + Inertia + React frontend on Rails, `nojx` scraping CLI callable, every roadmap dependency installed, one green verify pass |
| [`001-track-products.md`](001-track-products.md) | done | Add an amazon.com.mx product by URL — validated and saved at once, with its first `nojx` read running in the background (D6) — and list tracked products with title, image, current price and change since added |
| [`002-price-checks.md`](002-price-checks.md) | done | Recurring scheduled checks re-scrape amazon.com.mx and append timestamped price observations; the product page shows history; failed scrapes are recorded without losing the last price |
| [`003-target-alerts.md`](003-target-alerts.md) | building | Set a target price per product; an in-app alert with an unread badge appears when a check reaches it |
| [`004-manage-tracking.md`](004-manage-tracking.md) | done | Edit a product's target price, pause or resume tracking, remove a product |
| [`005-import-wish-list.md`](005-import-wish-list.md) | done | Paste a public amazon.com.mx wish list URL and a background job turns every unpurchased item — from every page — into a tracked product that is read independently and appears like a hand-added one |
| [`006-compact-price-history.md`](006-compact-price-history.md) | done | Keep only the first and last reading of each run of same-price readings, so an unchanged price stops growing the history while every price change is still captured |

Release one ends at `004`: together the five docs complete the one flow from
the product interview — paste an amazon.com.mx product URL, watch the price
land, re-check on a schedule, get an in-app alert when the target is reached,
and stay in control of what is tracked. There are no accounts and no sign-in
anywhere in the flow (user decision, 2026-11-24). Everything adjacent lives in
`../architecture.md` §3 (Target domain) and has no doc here. `006` is a
post-release optimization of how `002`'s checks are recorded: it changes what a
repeated price stores, not the flow above.
