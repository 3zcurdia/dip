# Feature: 003 — Target alerts

<!--
File name: .opencode/docs/features/003-target-alerts.md (NNN allocated by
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
The payoff of Dip: the user sets a target price per product, and when a
scheduled check records a price at or below the target, an in-app alert exists
with an unread badge — the signal to buy at the right moment. Alerts are
in-app only; there is no email, push or SMS (interview decision).

## Roles touched
- User — anyone who can reach Dip; sets a target price, sees alerts and the
  unread badge, reads alerts. No accounts exist (user decision, 2026-11-24).
- Unauthenticated visitor — everyone: there is no sign-in.
- Outsider — no boundary beyond the network; anyone who can reach the deployed
  instance sees the alerts too.
- Ordinary member / owner — not applicable: there are no accounts.

## Candidate user stories
- As a user, I want to set a target price per product and be alerted when the
  price reaches it so I buy at the right moment.

## Candidate acceptance criteria
1. Given a tracked product with a target price, when a check records a price
   at or below the target, then an unread in-app alert exists for that
   product. [interview AC3]
2. Given unread alerts exist, when the app is opened, then the unread badge
   reflects them and the alerts are readable in-app.

## Out of scope
- Email, push or SMS notification channels (in-app only, interview decision).
- Editing or removing the target price (`004-manage-tracking` owns later
  edits; see open questions about where the target is first set).
- Deal scoring, price prediction, "any drop" alerts — the interview fixed the
  trigger as reaching the user's target.
- Multiple targets per product, or targets expressed as percentages.

## Depends on
- `002-price-checks.md`: checks produce the observations that compare against
  the target.
- `001-track-products.md`: products exist and the add form is the natural
  place for the optional target field (see open questions).
- `architecture.md` §3: the name `Alert`; §6: the unread badge convention.

## Notes for the planner
- The one flow this feature completes: price hits target → unread alert →
  user acts. The final segment of the release-one flow.
- Open question: where the target price is first set. The release-one flow
  says "paste a product URL (optionally with a target price)", so the add form
  (`001-track-products`'s) likely gains the optional field in this feature;
  confirm with the user and record it in §1.6.
- Open question (`architecture.md` §1.2 #4): alert semantics — one alert per
  target hit or one per drop below target, and how an alert re-arms after the
  price rises again. Targets are MXN; comparisons happen on integer minor
  units (`architecture.md §5`).
- Interview AC mapping: AC3 (criterion 1).
