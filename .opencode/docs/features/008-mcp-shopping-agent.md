# Feature: MCP shopping agent access

**Status:** done
**Author:** plan agent, approved by user
**Date:** 2026-12-15
**Architecture version:** commit a173eb7 of `.opencode/docs/architecture.md`
**Build doc:** `.opencode/docs/builds/008-mcp-shopping-agent.md`

---

## 1. Product requirements (PRD)

### 1.1 Problem
Dip raises an in-app alert when a tracked amazon.com.mx price reaches its
target, but the alert only appears as a badge in the web UI. A person who
wants to act on it must open Dip, open the product, check that the price is
still at or below target on Amazon, and only then buy — by hand, every time.
The user runs their own shopping agent and prompts it to check Dip and buy
when a target is genuinely met. Today that agent has no way into Dip at all:
there is no machine-readable endpoint, so the agent cannot list the tracked
items, read the alerts, or prove the current price still meets the threshold
before buying. Dip gains an MCP (Model Context Protocol) endpoint that the
agent connects to over plain HTTP on the same network as the web UI; Dip
never buys anything itself.

### 1.2 Users and roles
Dip has no accounts and no sign-in (user decision, 2026-11-24). The roles for
this feature, recorded explicitly:

- **Owner / operator** — the person who deploys Dip and runs the shopping
  agent. Configures nothing new for MCP (no token, no env var); the agent is
  theirs and is prompted by them.
- **User** — anyone who can reach Dip. In the web UI this person is unchanged:
  the products list, product pages, and the alerts page with its unread badge
  behave exactly as before. As an MCP caller, this same unauthenticated
  network client may list products, show a product, read alerts, and trigger
  a recheck — the same reach they already have in the browser.
- **Unauthenticated visitor** — everyone: Dip has no sign-in, so this is the
  normal case, not a restriction (user decision, 2026-11-24; confirmed for
  MCP in §1.6 Q2). No MCP sign-in, token, or cookie exists.
- **Outsider** — no boundary beyond the network. Anyone who can reach the
  deployed app can use the MCP endpoint in full, including triggering a
  recheck scrape; Dip must therefore never be exposed to the public internet
  (unchanged `architecture.md §8` rule, restated for `/mcp` in §2.11).

### 1.3 User stories
- As the operator, I want my shopping agent to list every tracked item with
  its current price, target price, and tracking status over MCP, so the
  agent can see what Dip is watching without a human relaying the page.
- As the operator, I want my shopping agent to show one item in detail —
  store URL, last check and failure state, latest price, and recent price
  history — so the agent can judge a single candidate and buy the right page.
- As the operator, I want my shopping agent to read the alerts — product,
  price that triggered the alert, target snapshot, read/unread state — so
  the agent can find the buy candidates Dip has already raised.
- As the operator, I want my shopping agent to trigger a fresh recheck of
  one product through MCP and receive the validation state (fresh price,
  checked-at, success or failure), so a buy decision rests on a current
  price, not the hourly sweep's last reading.
- As the operator, I want the recheck response to state eligibility
  unambiguously — buy only when the fresh price meets the target — so the
  agent never buys on a stale, failed, or above-target price.
- As a web user, I want nothing in the browser to change, so alerts, prices,
  and tracking keep working exactly as they do today.

### 1.4 Acceptance criteria
1. Given an MCP client reaches `POST /mcp`, when it completes either the
   modern sessionless lifecycle (`server/discover`, or a request carrying the
   modern `_meta` envelope) or the handshake lifecycle (`initialize`, then
   `notifications/initialized`), then both are answered with no sign-in, no
   token, and no session id required, and `tools/list` advertises exactly
   four tools: list products, show product, list alerts, recheck product.
2. Given tracked products exist, when the agent calls the list tool, then it
   receives every matching product (id, title, store URL, status, current
   price, target price — money as integer cents plus currency), and an empty
   list when no product matches or exists.
3. Given a product id, when the agent calls the show tool, then it receives
   that product's detail including store URL, last-check and scrape-failure
   state, latest price, and recent observations; an unknown id is a clean
   tool error, not a crash or a 500.
4. Given alerts exist, when the agent calls the alerts tool, then it receives
   them newest first (product, triggering price, target snapshot,
   read/unread, time) with an unread-only option; reading via MCP never
   marks an alert read, and no alerts means an empty list, not an error.
5. Given a product id, when the agent calls the recheck tool, then Dip runs
   the existing scrape path for that product and returns the validation
   state: fresh price and observed-at on success, or an explicit failed
   check with no fresh price on scrape failure — a stale price is never
   presented as fresh.
6. Given a recheck result, then the product is eligible to buy only when the
   fresh check succeeded and the fresh price is at or below the product's
   current target price (equality counts as met); above target, no target
   set, a failed check, or a paused product each mean not eligible.
7. Given a client with no Dip session, token, or cookie, when it calls any
   MCP tool over HTTP, then the call succeeds exactly as it would for a
   caller who can open the web UI.
8. Given the MCP tool list, then no tool creates, edits, or deletes a
   product or target, marks or deletes an alert, or buys anything; the only
   state-changing tool is the recheck, and listing/showing/reading-alerts
   leave all counts unchanged.
9. Given the finished feature, when the web UI and full test suite run, then
   existing pages and tests are unaffected (`bin/ci` green).

### 1.5 Out of scope
- Buying, checkout, or any Amazon account action inside Dip. The external
  agent buys; Dip only validates the price.
- Any MCP write other than triggering a recheck: no add/edit/delete/pause
  product, no set/clear target, no wish-list import, no mark-alert-read, no
  delete alert.
- MCP push, subscriptions, prompts, or resources. The agent polls by calling
  tools when the operator prompts it; the server never initiates contact.
- Accounts, sign-in, tokens, or OAuth for MCP or the web UI (§1.2, Q2).
- Shops beyond amazon.com.mx and currency conversion.
- Changing 003's alert creation/re-arm rules, the hourly sweep, or
  `Prices::Recheck`'s scrape and parse rules. This feature consumes them.
- New web UI screens for MCP (no settings, discovery, or documentation page),
  and CORS for browser-based MCP clients.

### 1.6 Open questions resolved
| # | Question | Answer |
| --- | --- | --- |
| Q1 | Who is the shopping agent and when does it act? | "My agent, I prompt it" — an agent the user controls, prompted to check Dip; before any purchase it revalidates via MCP. The buy itself happens outside Dip (2026-12-15). |
| Q2 | Who may use the MCP endpoint, and what may each role do? | "Anyone on the network" — no token; anyone who can reach Dip can also use MCP, exactly as in the web UI. Owner, user, unauthenticated visitor, and outsider are recorded in §1.2 on that basis (2026-12-15). |
| Q3 | Which user stories? | S1–S6 as proposed in §1.3 accepted without pruning (2026-12-15). |
| Q4 | Which acceptance criteria? | AC1–AC9 as proposed in §1.4 accepted: equality at target counts as met; MCP reads do not mark alerts read; a failed fresh recheck is never a buy signal (2026-12-15). |
| Q5 | What is out of scope? | The seven exclusions in §1.5 accepted (2026-12-15). |
| E1 | Official `mcp` gem (controller or mount), or hand-rolled Machina-style? | User, verbatim: "if maquina https://maquina.app require auth, then copy the patterns and implement from scratch the mcp endpoint". Machina's generated MCP does require OAuth/Clave auth, so the patterns are copied and the endpoint is implemented from scratch — no gem, no auth. Machina's `rails-mcp-server` is a separate dev-introspection server (code/schema only) and cannot expose Dip's live products/alerts or trigger a recheck, so it is a pattern source, not the implementation (2026-12-15). |
| E1b | Which protocol lifecycles must the hand-rolled endpoint speak? | Both, stateless: Machina-style modern sessionless (`server/discover`, `tools/list`, `tools/call`) plus the handshake lifecycle (`initialize`, notifications, list/call) with no session id issued or required (2026-12-15). |
| E2 | Recheck sync or async? Paused products? Which target governs eligibility? | Synchronous; a paused product is not scraped and reports not eligible; eligibility compares the fresh price to the product's current target via the existing `Product#target_hit_by?`. The alert's snapshot target stays informational (2026-12-15). |
| E3 | Tool payloads, caps, and error contract? | As proposed: four tools with the fields, arguments, and caps in §2.2; JSON text plus `structuredContent` on success; unknown product / invalid arguments are tool errors (`isError`); scrape failure and paused are normal results with `eligible: false`; JSON-RPC error table and HTTP statuses as in §2.7 (2026-12-15). |
| E4 | Configuration: identity, env vars, hosts, CORS, rate limit? | Identity `dip` / `Dip` / `1.0.0` with buy-only-when-eligible instructions; no new env vars, gems, CORS, or rate limiting; `/mcp` inherits the `architecture.md §8` network boundary; scrape time is bounded by the existing nojx timeouts (2026-12-15). |
| R1 | Changes after code review? | User approved fixing five findings (2026-12-30): eligibility uses the status and target re-read after the scrape; requests with an `Origin` header get 403 and non-JSON content types get 415; one recheck at a time with 5 seconds between scrapes, otherwise a "busy" tool error (this replaces "no rate limiting" in E4); unexpected tool errors are logged and reported; `list_products` runs a fixed number of queries. |
| Gate 1 | Product answers (§1.1–§1.5) correct as summarized? | Confirmed without correction (2026-12-15). |
| Gate 2 | Design summary (§2) and per-criterion validation correct? | Confirmed without correction (2026-12-15). |

---

## 2. Engineering requirements (ERD)

Engineering facts come from `architecture.md` and the repository at commit
a173eb7, never from imagination. One code fact shapes this plan: 003's
backend is built in the code (`Alert`, the `alerts` table, alert creation in
`Prices::Recheck`) even though `003-target-alerts.md` still reads `building`
for its remaining UI verification. MCP reads those same `Alert` records; it
does not depend on 003's close-out and changes none of 003's rules.

### 2.1 Design considered
**Option A — hand-rolled Machina-pattern controller (chosen).** Copy the
shape Machina Generators writes into apps — a single `McpController`, a tool
registry under `app/models/mcp/` whose definitions carry JSON Schemas,
arguments checked before dispatch, capped lists, ISO-8601 UTC times — minus
Machina's OAuth/Clave auth, which Dip's no-accounts decision (Q2) forbids.
Both MCP lifecycles are served statelessly from the one `POST /mcp` action
(E1b). No new gem, no schema, no session state.
**Option B — official `mcp` gem, controller pattern.** Also proven on Rails
8.1: a per-request stateless server in an API controller, tools as
`MCP::Tool` subclasses. Rejected: it adds a fast-moving dependency (the SDK
manages sessions, SSE, and host validation this endpoint does not need), and
the user directed the from-scratch Machina-pattern build (E1).
**Option C — mounted gem server, or Machina's standalone servers.** The
mount pattern builds one stateful server at boot (single-process sessions,
awkward under code reloading); `maquina-app/rails-mcp-server` only
introspects code/schema over stdio/HTTP and (since its 2.0) refuses live
data queries, so it cannot list Dip's products or recheck a price;
`maquina:mcp` requires Clave + OAuth, i.e. accounts Dip does not have.
Rejected for those reasons.
**Chosen:** A, because it matches the user's E1 decision, keeps the
`architecture.md §4` layer rule (tools are a thin HTTP boundary over
`Product`/`Alert`/`Prices::Recheck`, which already own every decision),
needs no dependency decision in `Gemfile`, and its whole protocol surface
can be specified exactly in the build doc and proven with deterministic
integration tests. The `architecture.md §5` rules that drive this are
consistency with the nearest patterns (thin controllers, contract comments,
integer-cents money) and design-it-twice for the protocol shape above.

### 2.2 Domain changes
No domain concept, table, or column changes. `Product`, `Alert`,
`PriceObservation`, and `Prices::Recheck` are reused unchanged; the methods
this feature relies on are `Product#store_url`, `#current_price_cents`,
`#current_observation`, `#price_change_cents`, `#pending?`,
`#target_hit_by?`, `#has_unread_alert?`, `PriceObservation.chronological`,
`Alert.ordered`, `Alert.unread`, and `Prices::Recheck.call(product:)` (a
returned observation on success, nil on scrape/parse failure).

New modules (contract only; exact code is in the build doc):

```
McpController (new) — app/controllers/mcp_controller.rb
  create   POST /mcp: parses one JSON-RPC 2.0 object from the raw body,
           applies the header/_meta checks of §2.7, dispatches, and renders
           JSON. Stateless: issues and requires no Mcp-Session-Id, uses no
           session, cookie, or forgery token (API controller).
  method_not_allowed   GET and DELETE /mcp: HTTP 405 JSON-RPC error.

Mcp::ToolDefinitions (new) — app/models/mcp/tool_definitions.rb
  DEFINITIONS   the four tool definitions (name, title, plain-English
                description stating units, inputSchema, annotations) in
                list_products, show_product, list_alerts, recheck_product
                order; the single list tools/list serves and dispatch
                validates against.
  SERVER_INFO / INSTRUCTIONS   name "dip", title "Dip", version "1.0.0",
                and the instructions text of §2.11.

Mcp::ToolError (new) — app/models/mcp/tool_error.rb
  StandardError subclass whose message becomes a tool-error result
  (isError: true), for unknown tool/product and invalid arguments.

Mcp::Tools (new) — app/models/mcp/tools.rb
  call(name:, arguments:) -> Hash
    validates arguments against the named definition (unknown key, missing
    required key, wrong JSON type, enum/minimum/maximum violations raise
    Mcp::ToolError) and dispatches to the tool module. Never raises for a
    caller mistake covered above; an unlisted name raises ToolError.

Mcp::ProductPayload (new) — app/models/mcp/product_payload.rb
  product_fields(product) -> Hash   the shared product fields of §2.7 for
                list, show, and recheck responses.
  observation_fields(observation) -> Hash   price_cents, currency,
                observed_at (ISO-8601 UTC) for the show tool's history.
  iso8601(time) -> String or nil   UTC ISO-8601, nil stays nil.

Mcp::Tools::Products (new) — app/models/mcp/tools/products.rb
  list_products(status: nil) -> {"products" => [product fields]}
                every product, id ascending, status-filtered when given.
  show_product(product_id:) -> product fields plus "recent_observations"
                (the last 20 observations, oldest first) and
                "target_hit_current"; ToolError when the id is unknown.

Mcp::Tools::Alerts (new) — app/models/mcp/tools/alerts.rb
  list_alerts(unread_only: false, limit: 50) -> {"alerts" => [...]}
                newest first (Alert.ordered), unread-only when asked;
                each entry carries id, product_id, product_title,
                price_cents, currency, target_cents, unread, read_at,
                created_at. Never writes read_at.

Mcp::Tools::Rechecks (new) — app/models/mcp/tools/rechecks.rb
  recheck_product(product_id:) -> validation Hash of §2.7
                ToolError when the id is unknown; paused products are not
                scraped; otherwise Prices::Recheck runs synchronously and
                eligibility is target_hit_by? on the fresh observation.
```

### 2.3 Data and migrations
None — no schema change. The endpoint reads existing `products`,
`price_observations`, and `alerts` rows; a recheck writes through the
existing `Prices::Recheck` path only.

### 2.4 Services, jobs and side effects
No new service or job, and no schedule change (`config/recurring.yml` is
untouched). The one side effect is the recheck tool calling
`Prices::Recheck.call(product:)` synchronously inside the MCP request, with
that service's existing effects: one scrape via `Nojx::Client`, a recorded
observation or recorded failure on the product, at most one new unread
alert, and the existing Turbo broadcasts. Retry rule: each recheck call is a
new check — a repeated price collapses into the same-price run per 006, a
failed scrape records another failure — so repeating a call is safe and
never duplicates an alert while an unread one stands. Rechecks go
through `Mcp::RecheckGate`: one at a time per web process, with 5 seconds
between scrapes. A call that finds no free slot gets a "busy" tool error at
once and scrapes nothing. The hourly sweep runs in its own process and is
not gated.

### 2.5 Routes
```
config/routes.rb   POST /mcp
  -> mcp#create; the single JSON-RPC endpoint for both lifecycles.
config/routes.rb   GET /mcp and DELETE /mcp
  -> mcp#method_not_allowed; HTTP 405 JSON-RPC error (Machina's shape).
```
No other route changes. The entry files that ship with the route are the
controller and the `app/models/mcp/` registry of §2.2; there are no loading,
error, or not-found pages — every failure is a JSON-RPC or tool error (§2.7).

### 2.6 Authorization and ownership
None — no authorization exists (user decision, 2026-11-24; Q2). There is no
token check, no session, and no per-record ownership to scope: tools query
`Product`/`Alert` directly because Dip has exactly one implicit user. The
only boundary remains the network (§1.2), and the build updates
`architecture.md §8` to say so for `/mcp` explicitly.

### 2.7 HTTP boundary
One endpoint, `McpController`, `ActionController::API` (deliberately not
`ApplicationController`: no browser check, no layout, no session). It parses
exactly one JSON-RPC 2.0 object from the raw request body (never `params`),
echoes the request `id` verbatim, and is stateless: no `Mcp-Session-Id` is
issued, and one sent by a client is ignored. Per request, in order: an
`Origin` header, which only browsers send, is HTTP 403 with `-32600`; a
content type other than `application/json` is HTTP 415 with `-32600`; a body
that is not a JSON object, or a missing/non-string `method`, is HTTP 400
with JSON-RPC `-32600` (unparseable JSON is `-32700`, HTTP 400); a present
`Mcp-Method` header unequal to the method, a present `Mcp-Name` header
unequal to a `tools/call` name, or a `_meta` protocol version other than
`2026-07-28` when one is sent, is `-32602`; a request with no `id` is a
notification — HTTP 202, empty body, never dispatched (so a `tools/call`
sent as a notification cannot execute); an unlisted method is `-32601`.
All other JSON-RPC results and errors are HTTP 200.

```
McpController   POST /mcp   server/discover
  success: result { supportedVersions: ["2026-07-28"], capabilities:
    { tools: { listChanged: false } }, instructions, _meta serverInfo
    { name: "dip", version: "1.0.0" }, ttlMs: 0, cacheScope: "private",
    resultType: "complete" }; parameters are ignored.
McpController   POST /mcp   initialize
  success: result { protocolVersion: the client's version echoed when it is
    one of 2025-11-25 / 2025-06-18 / 2025-03-26 / 2024-11-05, else
    2025-11-25; capabilities: { tools: { listChanged: false } },
    serverInfo: { name: "dip", title: "Dip", version: "1.0.0" },
    instructions }; no session header is set.
McpController   POST /mcp   ping -> result {}
McpController   POST /mcp   tools/list
  success: result { tools: the four DEFINITIONS, in order, no cursor };
    parameters are ignored.
McpController   POST /mcp   tools/call
  load -> Mcp::Tools.call(name:, arguments:) validates against the tool's
    inputSchema, then the tool loads Product/Alert rows -> authorize: none
    success: result { content: [ { type: "text", text: JSON payload } ],
      structuredContent: the same payload Hash, isError: false }
    failure (unknown tool/product, invalid arguments): result
      { content: [ { type: "text", text: message } ], isError: true }
    failure (unexpected error inside a tool): JSON-RPC -32603, logged and
      reported through Rails.error.
McpController   GET|DELETE /mcp
  failure: HTTP 405, JSON-RPC -32600 "Method not allowed: use POST /mcp".
```

Tool arguments and payloads (money always integer cents plus a currency
string, times ISO-8601 UTC or null, keys always present):

- `list_products(status?)` — `status` optional, enum `active|paused`. No
  limit in v1: every matching product, id ascending. Fields per product:
  id, title, store_url, image_url, status, current_price_cents,
  current_currency, target_price_cents, target_currency,
  price_change_cents, target_hit_current, pending, unread_alerts_count,
  last_checked_at, last_scrape_failed_at, last_scrape_error. Wrapped as
  `{ "products" => [...] }`; empty match is an empty array.
- `show_product(product_id)` — required integer ≥ 1. The product fields plus
  `recent_observations`: the last 20 observations, oldest first, each
  price_cents / currency / observed_at.
- `list_alerts(unread_only?, limit?)` — `unread_only` optional boolean
  default false; `limit` optional integer default 50, minimum 1, maximum
  50 (out-of-range is a tool error, never clamped). Newest first. Wrapped
  as `{ "alerts" => [...] }`.
- `recheck_product(product_id)` — required integer ≥ 1. Result fields:
  product_id, check_succeeded, eligible, reason (`target_met`,
  `above_target`, `no_target`, `check_failed`, `paused`),
  fresh_price_cents, fresh_currency, fresh_observed_at (all null unless
  this call's scrape succeeded — never the stale current price),
  target_price_cents, target_currency, checked_at (the product's
  last_checked_at after the call), last_scrape_error, store_url.
  `eligible` is true only for `target_met`. Status and target are re-read
  after the scrape, so a product paused meanwhile reports `paused` with its
  fresh price.

Tool annotations state the same contract to clients: the three read tools
are `readOnlyHint: true`; the recheck tool is not read-only, is not
destructive, is not idempotent (each call records a check), and is
open-world (it reaches amazon.com.mx through nojx).

### 2.8 Views and components
None — no frontend file changes. `McpController` is an API controller and
renders JSON only; no ERB template, partial, Stimulus controller, or CSS
class is added or touched, so `architecture.md §6` is unaffected.

### 2.9 Client-side behavior
None in Dip. The only client is the external MCP client (the operator's
agent), which is not code in this repository.

### 2.10 External dependencies
```
MCP clients (the operator's agent)
  contract: POST /mcp with one JSON-RPC 2.0 object per request, following
  either the 2026-07-28 sessionless lifecycle (server/discover, _meta
  envelope) or the 2025-11-25 handshake lifecycle (initialize,
  notifications/initialized); tools/list and tools/call as in §2.7.
  failures: clients on an unknown protocol version get -32602 or the
  default handshake version; no other failure mode is introduced.
  owned by: McpController + app/models/mcp/ (this feature).
nojx service (existing, unchanged)
  contract: Prices::Recheck -> Nojx::Client.call(url:, spec_path:) ->
  POST {NOJX_URL}/scrape; open timeout 5s, read timeout 60s; unreachable,
  non-2xx, or non-JSON answers become nil, which Recheck records as a
  failed check. The recheck tool inherits the bound: a hung scrape becomes
  check_failed within that timeout, never an indefinite hang.
  failures: scrape failure behind a stale price still reports
  check_failed with null fresh fields (§2.7).
  owned by: app/services/prices/recheck.rb (existing).
Machina patterns (maquina.app)
  contract: none at runtime — no Machina code, gem, or generator output is
  vendored. Copied patterns only: single POST /mcp controller, tool
  registry with JSON-Schema definitions checked before dispatch, capped
  lists, ISO-8601 UTC field values, GET/DELETE = 405.
  owned by: app/models/mcp/ (this feature).
```

### 2.11 Configuration
No environment variable, framework flag, cache, or schedule is added.
Static server identity lives in code: name `dip`, title `Dip`, version
`1.0.0`, cache hints `ttlMs: 0` / `cacheScope: "private"` (the tool list is
per-deployment data, never publicly cacheable), and instructions: "Dip
tracks amazon.com.mx prices. Use list_products, show_product, and
list_alerts to find candidates. Before buying, call recheck_product and
buy only when eligible is true. Prices are integer minor units (cents)
with a currency; times are ISO 8601 UTC." Absence of any of it breaks
nothing at boot — it is served per request. One documentation change ships
with the code: `architecture.md §8` gains the sentence that `/mcp` inherits
the same network-only trust as the web UI and must never be exposed to the
public internet (the build's last step, §5).

---

## 3. Test data and fixtures
None — no fixture file changes. Tests build their own products, observations,
and alerts inline with unique `B0MCP…` source URLs (the
`test/models/product_test.rb` / `test/integration/alerts_test.rb` style), so
they do not depend on shared fixture rows — with one stated exception forced
by `fixtures :all`: the two empty-list tests first clear the table inside
the test (`Product.destroy_all` / `Alert.delete_all`, rolled back by the
transactional test, the same pattern `alerts_test.rb` already uses for its
empty state). Assertions that list rows filter to the test's own records or
assert every returned row's stated field (e.g. status), never a whole-table
count — the 007 D2 / 004 D3 lesson. The existing
`FakeNojxTransport` scenarios are reused unchanged: the default payload
($1,234.56), `B0FAIL…` scrape failure, and `with_fake_price` for an exact
target-price equality case; recheck tests swap `Nojx::Client.transport` in
setup and reset it in teardown, per `architecture.md §7`.

---

## 4. Tests
```
test/models/mcp/tools_test.rb   (new)
  test "list_products returns own products with price and target fields"   [AC2]
  test "list_products with a status filter returns only that status"   [AC2]
  test "list_products returns an empty list when no products exist"   [AC2]
  test "show_product returns recent observations oldest first capped at 20"   [AC3]
  test "dispatch rejects a missing required argument"   [AC3]
  test "dispatch rejects an argument of the wrong type"   [AC3]
  test "dispatch rejects an unknown argument"   [AC2]
  test "dispatch rejects a status outside the enum"   [AC2]
  test "list_alerts with unread_only returns only unread alerts and marks nothing read"   [AC4]
  test "list_alerts returns an empty list when no alerts exist"   [AC4]
  test "dispatch rejects a limit above the maximum"   [AC4]
  test "dispatch rejects an unknown tool"   [AC8]
  test "recheck_product on a paused product does not scrape"   [AC5, AC6]
  test "recheck_product returns eligible at exactly the target price"   [AC6]
  test "recheck_product returns not eligible above the target"   [AC6]
  test "recheck_product returns not eligible with no target"   [AC6]
  test "recheck_product reports check_failed and no fresh price when the scrape fails"   [AC5, AC6]
  test "show_product with an unknown id is a tool error"   [AC3]
  test "recheck_product with an unknown id is a tool error"   [AC3]

test/integration/mcp_test.rb   (new)
  test "server/discover answers the modern discovery result"   [AC1]
  test "initialize answers the handshake result without a session"   [AC1]
  test "notifications/initialized is accepted with no response body"   [AC1]
  test "tools/list advertises exactly the four tools in both lifecycles"   [AC1, AC8]
  test "ping answers an empty result"   [AC1]
  test "POST /mcp needs no sign-in token or cookie"   [AC7]
  test "tools/call list_products returns products through HTTP"   [AC2, AC7]
  test "tools/call show_product with an unknown id is a tool error"   [AC3]
  test "tools/call with a missing required argument is a tool error"   [AC3]
  test "an unknown method is JSON-RPC error -32601"   [AC1]
  test "a malformed JSON body is JSON-RPC error -32700 over HTTP 400"   [AC1]
  test "a body without a method is JSON-RPC error -32600 over HTTP 400"   [AC1]
  test "a mismatched Mcp-Method header is JSON-RPC error -32602"   [AC1]
  test "an unsupported modern protocol version is JSON-RPC error -32602"   [AC1]
  test "GET and DELETE /mcp are 405"   [AC1]
  test "a tools/call notification is accepted but not executed"   [AC1, AC8]
  test "tools/call recheck_product returns the validation state through HTTP"   [AC5, AC6]
```

---

## 5. Build order
1. `Mcp::ToolDefinitions`, `Mcp::ToolError`, `Mcp::ProductPayload` ->
   `bin/rails runner "puts Mcp::ToolDefinitions::DEFINITIONS.size"` prints `4`
2. `Mcp::Tools` dispatch and the three tool modules, with
   `test/models/mcp/tools_test.rb` written first ->
   `bin/rails test test/models/mcp/tools_test.rb`
3. `McpController` and the three `/mcp` routes, with
   `test/integration/mcp_test.rb` written first ->
   `bin/rails test test/integration/mcp_test.rb`
4. `.opencode/docs/architecture.md` (§1 status row, §2 MCP bullet, §3 MCP
   entries, §4 location row, §8 `/mcp` sentence) and
   `.opencode/docs/features/README.md` index row -> the greps in the build doc
5. Full gate -> `bin/ci`

---

## 6. Verification checklist
The builder ticks these in the doc before reporting done.

- [x] Every file in §2 exists at the exact path written there
- [x] Every test in §4 exists with the exact name and passes
- [x] `bin/rubocop` reports no offenses
- [x] `yarn build:css` exits zero (run by `bin/setup` inside `bin/ci`)
- [x] Every acceptance criterion in §1.4 is referenced by a passing test:
      AC1 (§4 discover/initialize/notifications/ping/errors/405),
      AC2 (list fields/filter/empty), AC3 (show history/unknown id),
      AC4 (alerts unread_only/empty/not-marked-read/maximum),
      AC5 (recheck success/failure/paused/HTTP validation state),
      AC6 (equality/above/no-target/paused eligibility),
      AC7 (no-token POST test, plus every other POST in §4 sending none),
      AC8 (unknown tool, exact four-tool list, notification not executed)
- [x] AC9: `bin/ci` exits zero and the curl smoke in the build doc's final
      validation answers both lifecycles over real HTTP
- [x] MCP reading never marks alerts read and the only write path is
      `Prices::Recheck.call`:
      `grep -rn "mark_viewed" app/models/mcp/ app/controllers/mcp_controller.rb`
      prints nothing
- [x] No gem, env var, migration, or schedule added:
      `git diff --stat Gemfile Gemfile.lock db/migrate config/recurring.yml` is empty
- [x] No deprecated framework API used
- [x] `architecture.md` updated (§1, §2, §3, §4, §8) and the README index row added

---

## 7. Deviations
Filled by the builder.

| # | Plan section | Plan said | Built instead |
| --- | --- | --- | --- |
| D1 | Build doc §4 Step 4, Do item 2 | Private helper named `dispatch(payload, method)` in `McpController`, verbatim | Renamed to `dispatch_rpc(payload, method)` — definition and its one call site in `create` (user decision, 2026-12-15). The verbatim name overrides `ActionController::Metal#dispatch(name, request, response)`, so every POST failed with `NoMethodError: private method 'dispatch' called for an instance of McpController`. No behavior change. |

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
  Cause: infeasible
  Evidence: bin/rails test test/integration/mcp_test.rb with the verbatim
    controller → "17 runs, 0 failures, 17 errors"; every test raised
    "NoMethodError: private method 'dispatch' called for an instance of
    McpController" (test/integration/mcp_test.rb:199). ActionController::Metal
    defines dispatch(name, request, response) at actionpack metal.rb:249.
  Why the plan missed it: the plan named the private JSON-RPC routing helper
    `dispatch` without checking that the framework already uses that public
    instance method to enter every action; a private 2-arg override breaks
    all requests before `create` runs.
  Fix applied: renamed the helper to `dispatch_rpc` (definition and call
    site) (approved by the user); public contract and behavior unchanged.
  Follow-up: none
```
