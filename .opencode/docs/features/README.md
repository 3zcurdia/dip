# Feature docs

Every feature of Dip is planned and built from two docs. The **product doc**
lives in this directory (`features/NNN-<name>.md`) and the **build doc** lives
in `../builds/` with the same number and name (`builds/NNN-<name>.md`). The
pair is the contract: the plan agent writes both, the build agent executes the
build doc, and the product doc records what happened. The status lives on the
product doc only.

## Lifecycle

Every doc moves through these states, in order, and its `**Status:**` line says
where it is:

1. **outline** — written by `init-context`. Intent only: problem, roles,
   stories, candidate acceptance criteria, out of scope, dependencies, and the
   open questions a planner must resolve. No routes, no signatures, no design
   decisions.
2. **draft** — `plan-feature` expanded the outline in place using
   `.opencode/docs/feature-template.md` and wrote the matching
   `builds/NNN-<name>.md` from `.opencode/docs/build-template.md`. Every
   section is filled and every path and signature is written out in full.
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
  `build-template.md`, this file, `000-project-setup.md` with its
  `../builds/000-project-setup.md`, and one outline per first-release feature.
  Docs only — it installs nothing and writes no application code.
- `/plan-feature <NNN-or-request>` expands one outline into a full product doc
  and writes its build doc, or plans a fresh feature at the next unused
  number. It writes both docs with `Status: draft`.
- `/implement-feature <NNN>` executes `../builds/NNN-<name>.md`: numbered steps
  in order, tests before the code, then the product doc's verification
  checklist, deviations and drifts.

## Index

| File | Build doc | Status | Intent |
| --- | --- | --- | --- |
| [`000-project-setup.md`](000-project-setup.md) | [`../builds/000-project-setup.md`](../builds/000-project-setup.md) | done | Scaffold: Rails 8.1 + SQLite + Solid Queue/Cache/Cable, ERB views on Hotwire with Tailwind, `nojx` scraping CLI callable, every roadmap dependency installed, one green verify pass |
| [`001-track-products.md`](001-track-products.md) | [`../builds/001-track-products.md`](../builds/001-track-products.md) | done | Add an amazon.com.mx product by URL — validated and saved at once, with its first `nojx` read running in the background (D6) — and list tracked products with title, image, current price and change since added |
| [`002-price-checks.md`](002-price-checks.md) | [`../builds/002-price-checks.md`](../builds/002-price-checks.md) | done | Recurring scheduled checks re-scrape amazon.com.mx and append timestamped price observations; the product page shows history; failed scrapes are recorded without losing the last price |
| [`003-target-alerts.md`](003-target-alerts.md) | [`../builds/003-target-alerts.md`](../builds/003-target-alerts.md) | building | Set a target price per product; an in-app alert with an unread badge appears when a check reaches it |
| [`004-manage-tracking.md`](004-manage-tracking.md) | [`../builds/004-manage-tracking.md`](../builds/004-manage-tracking.md) | done | Edit a product's target price, pause or resume tracking, remove a product |
| [`005-import-wish-list.md`](005-import-wish-list.md) | [`../builds/005-import-wish-list.md`](../builds/005-import-wish-list.md) | done | Paste a public amazon.com.mx wish list URL and a background job turns every unpurchased item — from every page — into a tracked product that is read independently and appears like a hand-added one |
| [`006-compact-price-history.md`](006-compact-price-history.md) | [`../builds/006-compact-price-history.md`](../builds/006-compact-price-history.md) | done | Keep only the first and last reading of each run of same-price readings, so an unchanged price stops growing the history while every price change is still captured |
| [`007-sort-products.md`](007-sort-products.md) | [`../builds/007-sort-products.md`](../builds/007-sort-products.md) | done | Sort the products list by price change (default: biggest drop first), current price, title, or newest |
| [`008-mcp-shopping-agent.md`](008-mcp-shopping-agent.md) | [`../builds/008-mcp-shopping-agent.md`](../builds/008-mcp-shopping-agent.md) | done | MCP at POST /mcp: list/show tracked products, read alerts, and recheck-before-buying validation for the operator's shopping agent |

The build docs for 001–006 are as-built records: the features were built before
the split reached this project, so each build doc documents the code as it
exists rather than a from-scratch run. `003` stays `building` until its
acceptance criteria are re-verified.

Release one ends at `004`: together the five docs complete the one flow from
the product interview — paste an amazon.com.mx product URL, watch the price
land, re-check on a schedule, get an in-app alert when the target is reached,
and stay in control of what is tracked. There are no accounts and no sign-in
anywhere in the flow (user decision, 2026-11-24). Everything adjacent lives in
`../architecture.md` §3 (Target domain) and has no doc here. `006` is a
post-release optimization of how `002`'s checks are recorded: it changes what a
repeated price stores, not the flow above.
