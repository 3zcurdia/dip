# Feature doc template

<!--
This is the contract every feature doc in this project follows.
File name: .opencode/docs/features/NNN-<kebab-name>.md (NNN = the number
init-context allocated when it drafted the outline, or the next unused number
for a request with no outline; 000 is project setup and is never reused).
Written by the plan agent (`plan-feature`), which copies this document
section for section. Executed by the build agent (`implement-feature`), which
follows the produced doc top to bottom and makes no design decisions of its
own. Every section is mandatory; write "None" with a reason rather than
leaving one out or leaving a placeholder.
-->

---

# Feature: {{short name}}

<!--
File name: .opencode/docs/features/NNN-<kebab-name>.md
Expanded in place from an init-context outline when one exists (its content
becomes §1), or created fresh from the request. This file is never renumbered
and never deleted; a superseded doc gets a `Superseded by NNN-name.md` line at
the very top.
-->

**Status:** draft | approved | building | done
**Author:** plan agent, approved by {{user}}
**Date:** {{YYYY-MM-DD}}
**Architecture version:** commit {{sha}} of `.opencode/docs/architecture.md`

---

## 1. Product requirements (PRD)

### 1.1 Problem
One paragraph. Who has the problem, when it occurs, what it costs them today.
Dip has no accounts: "who" is whoever can reach the app.

### 1.2 Users and roles
Which roles touch this feature and what each may do. Dip has no accounts and
no sign-in (user decision, 2026-11-24), so cover all of these every time:

- **User** — anyone who can reach Dip; does everything. There are no roles.
- **Unauthenticated visitor** — everyone: Dip has no sign-in, so this is the
  normal case, not a restriction.
- **Outsider** — no boundary beyond the network; assume every visitor can
  read and change everything the feature builds.

### 1.3 User stories
- As a {{role}}, I want {{capability}} so that {{benefit}}.

### 1.4 Acceptance criteria
Numbered Given/When/Then statements. Each one is observable on a running
project and maps to at least one item in §4 or, when command-observable, to a
§5 verify command.
1. Given ..., when ..., then ...

### 1.5 Out of scope
Explicit list of adjacent things this feature does **not** do. Name the other
feature docs when the boundary cuts between them.

### 1.6 Open questions resolved
Question the plan agent asked, and the answer the user gave. This is the audit
trail for every judgment call.

| # | Question | Answer |
| --- | --- | --- |
| Q1 | | |

---

## 2. Engineering requirements (ERD)

Engineering facts come from `architecture.md` and the repository, never from
imagination. §2.2 through §2.11 write every path, type, signature, table,
column, route and command out in full — no "etc.", no "similar to above", no
"TBD".

### 2.1 Design considered
"Design it twice": at least two shapes were considered. State both in two or
three lines each and say why one was chosen. Reference the rule in
`architecture.md §5` that drove the decision.

**Option A:** ...
**Option B:** ...
**Chosen:** A, because ...

### 2.2 Domain changes
For every new or modified domain concept — type, entity, model, or module that
owns state or an invariant — the full declaration and its invariants.

```
{{Name}} ({{new | modified}})
  {{field}} : {{type}}{{, constraints}}
  {{validation, uniqueness, or state machine}}
```

Public methods, each with a full signature and a one-line contract:

```
{{Name}}.{{method}}({{args}}) -> {{type}}
  {{what it returns, when it returns nothing, what it raises}}
```

Names come from `architecture.md §3` (Target domain). Money is integer minor
units plus a currency; enums are strings; uniqueness is an index plus a
validation (`architecture.md §5`).

### 2.3 Data and migrations
One block per migration or schema file, in order, with the exact file name and
the exact columns, including indexes and foreign keys. "None" with the reason
when the feature adds no schema.

### 2.4 Services, jobs and side effects
Only when `architecture.md §4` says a service or a background unit is
warranted. Same signature-plus-contract format as §2.2. Every entry states its
idempotency rule and what happens when it is retried.

```
{{path}}
  {{Unit}}#{{method}}({{args}})
    {{what it does, how it is retried safely, what it returns when there is
      nothing to do}}
```

Jobs live at `app/jobs/<Namespace>/<Name>Job.rb`, accept an id, `find_by` then
`return unless`, and hold no logic. Scheduled work is registered in
`config/recurring.yml`.

### 2.5 Routes
Exact route entries to add to `config/routes.rb`, by URL. Include the entry
files that ship with the route — its loading, error and not-found states —
because they are part of the change.

```
config/routes.rb   {{METHOD}} {{/url}}
  {{what it renders, what it authorizes, success response, failure response}}
```

### 2.6 Authorization and ownership
The check applied to each route. Dip has no authorization of any kind (no
accounts, user decision 2026-11-24): state "None — no authorization exists"
and stop there, unless this feature doc introduces an access gate — which must
also update `architecture.md §8`. The only boundary is the network.

### 2.7 HTTP boundary
Per action: which relation or query it loads, what it authorizes, its Inertia
response (component name + props) and its failure response. Controllers stay
thin: the decision lives in the model or service.

```
{{Controller}}   {{METHOD}} {{/url}}
  {{load}} -> {{authorize}} -> {{success: render inertia: component, props}} / {{failure: ...}}
```

### 2.8 Views and components
Every frontend file: page components under `app/frontend/pages/` (component
name = `controller_path/action_name`), shared primitives under
`app/frontend/components/`, and which states each renders. The rendering
strategy must match `architecture.md §6`; a file that breaks a rule says why
here. Include the empty state and the error state.

```
app/frontend/pages/{{controller}}/{{action}}.jsx
  {{structure, primitives used, and the states it renders: loading, empty,
    error, success}}
```

### 2.9 Client-side behavior
Every unit of client behavior: the file, what runs on the client and why it
cannot run on the server, its inputs and its events. "None" is the common
answer, and it is a good answer.

### 2.10 External dependencies
For every external service or CLI this feature touches: the exact contract
relied on, the failure modes, retry and idempotency, timeouts and rate limits,
and the module that owns the call. Logic whose home depends on another
system's behavior is the most expensive thing to get wrong twice — write the
contract down, not the intent.

```
{{dependency}}
  contract: {{call, auth, request and response shape}}
  failures: {{each failure mode and what it becomes for the user}}
  owned by: {{module path}}
```

### 2.11 Configuration
Environment variables, framework config and framework flags. Each entry: the
name, its default, and what breaks when it is absent. Also any cache
invalidation or background schedule this feature introduces. If the feature
needs a package that `000-project-setup.md §2.11` does not list, that is a
drift: record it here and fix the foundation doc — do not quietly install.

---

## 3. Test data and fixtures
Exact data to add, per file under `test/fixtures/`, minimal and named for its
scenario (`target_price_hit`, not `one`). "None" when the feature has no data.

---

## 4. Tests
Every test file and every test name, written out. The builder writes exactly
these tests, in this order, before or alongside the code they cover. Each
acceptance criterion from §1.4 appears at least once in brackets. Inertia
responses are asserted with `InertiaRails::Testing` (`inertia.component`,
`inertia.props`, `inertia.flash`).

```
{{path/to/test}}_test.rb
  test "{{observable behavior}}"   [AC{{n}}]
```

---

## 5. Build order
Numbered steps the builder executes one at a time, verifying after each. A
step is one commit-sized unit, and a step's verify command is written on the
step — never a single verification at the end. Verify commands come from
`architecture.md §2`.

1. {{change}} -> {{verify command}}
2. {{change}} -> {{verify command}}
3. {{all verify commands from architecture.md §2}} -> all green
4. Update `.opencode/docs/architecture.md` if any name, table or rule changed

---

## 6. Verification checklist
The builder ticks these in the doc before reporting done.

- [ ] Every file in §2 exists at the exact path written there
- [ ] Every test in §4 exists with the exact name and passes
- [ ] `bin/rubocop` reports no offenses
- [ ] `yarn build` exits zero
- [ ] Every acceptance criterion in §1.4 is referenced by a passing test or a
      green §5 verify command
- [ ] {{the rule from architecture.md §4 or §8 that this feature could have
      broken, stated as a grep-able check}}
- [ ] No deprecated framework API used
- [ ] `architecture.md` updated if any name, table or rule changed

---

## 7. Deviations
Filled by the builder. **What** was done differently from the plan: the section
and line of the plan, what it said, what was built instead. One row per
deviation. Small ones count — they are the cheapest signal for the next
planner. Write "None — executed verbatim" if empty.

| # | Plan section | Plan said | Built instead |
| --- | --- | --- | --- |
| D1 | | | |

---

## 8. Drifts
Filled by the builder, one entry per deviation in §7. **Why** the plan and
reality diverged, so the next plan does not repeat it. Each drift has a cause:

- `plan-gap` — the plan did not cover a case the code had to handle.
- `stale-context` — the plan described code or schema that had already changed.
- `convention-conflict` — the plan contradicted a rule in `architecture.md` or
  an existing pattern in the nearest similar file.
- `infeasible` — the plan could not pass as written (failing constraint,
  missing dependency, library behavior).
- `user-decision` — the user changed the requirement during the build.

```
D1
  Cause: {{one of the five}}
  Evidence: {{file, line, and the failure or conflict that exposed it}}
  Why the plan missed it: {{the specific assumption that was wrong}}
  Fix applied: {{what was changed}}
  Follow-up: {{none | update architecture.md §N | re-plan as NNN}}
```

Set `Status: done` only after §7 and §8 are filled and every §6 box is ticked.
