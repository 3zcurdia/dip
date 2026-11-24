# Feature: 004 — Manage tracking

<!--
File name: .opencode/docs/features/004-manage-tracking.md (NNN allocated by
init-context when it drafts the feature).
Drafted by init-context from the product interview (revised 2026-11-24: the
sign-in feature was cut and numbers reallocated). Expanded in place by
plan-feature, which replaces every line below with the full feature-template
sections. This file is never renumbered and never deleted.
-->

**Status:** outline
**Drafted by:** init-context, 2026-11-24
**Architecture version:** commit `6cd739e` of `.opencode/docs/architecture.md`

---

## Intent
The user stays in control of what Dip watches: a product's target price can be
changed after it is set, tracking can be paused and resumed, and a product can
be removed entirely. Paused and removed products stop being checked on the
next schedule, and the change takes effect immediately.

## Roles touched
- User — anyone who can reach Dip; edits the target price, pauses or resumes
  tracking, removes a product. No accounts exist (user decision, 2026-11-24).
- Unauthenticated visitor — everyone: there is no sign-in.
- Outsider — no boundary beyond the network; anyone who can reach the deployed
  instance can manage the tracked products too.
- Ordinary member / owner — not applicable: there are no accounts.

## Candidate user stories
- As a user, I want to edit, pause or remove a tracked product so I stay in
  control of what is watched.

## Candidate acceptance criteria
1. Given a tracked product, when the user edits its target price, pauses it or
   removes it, then the change takes effect immediately and paused or removed
   products are no longer checked. [interview AC5]
2. Given a paused product, when the user resumes it, then it is checked on the
   next schedule again.

## Out of scope
- Archive/history export, bulk operations, undo.
- Changing a product's URL or replacing it with a different product.
- Any account, role or sharing management — there are no accounts at all.

## Depends on
- `001-track-products.md`: products exist and are listed.
- `002-price-checks.md`: the check sweep must honor the paused state.
- `003-target-alerts.md`: the target price exists to edit (the interview's
  criterion 1 names "edits its target price").
- `architecture.md` §3: `Product` owns its tracking state (`active` | `paused`)
  and the target price.

## Notes for the planner
- The one flow this feature completes: manage what is watched. It closes
  story 5 and completes release one together with 001–003.
- Open question (`architecture.md` §1.2 #5): remove semantics — hard delete
  with its history, or a soft delete/archive that keeps history readable. Ask
  and record in §1.6.
- Open question: what happens to existing alerts when a product is removed or
  its target is edited.
- Interview AC mapping: AC5 (criterion 1).
