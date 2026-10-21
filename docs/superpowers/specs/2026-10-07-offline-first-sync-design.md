# Offline-First Store, Sync Engine and Spending Insights — Design

Date: 2026-10-07
Status: Approved in conversation; revised 2026-10-09 (generic record store, dashboard computed
locally, single main-actor context, transaction-only repository mutations) after the API shipped
Depends on: `ger_fin_api/docs/superpowers/specs/2026-10-07-sync-and-refresh-tokens-design.md`
(the sync contract and refresh tokens — implemented and merged on `ger_fin_api` `master`).

## 1. Goal

Make the app offline-first: SwiftData is the source of truth, every screen reads locally,
every user action writes locally and is synced later. Keep the user signed in like a normal
mobile app. Add a spending-insights card to the dashboard.

Success:
- With no network, the app launches straight into the dashboard showing the last-known data
  and an "Offline · updated …" banner.
- Local writes (via the repositories built here; feature screens come later) show instantly,
  survive app termination, and reach the server exactly once when back online.
- Net worth and budget left reflect pending changes immediately; after sync they match the
  server.
- A user who opens the app at least once every 90 days never re-enters their password; an
  expired session never discards local data or pending changes.
- The dashboard shows month-to-date spending vs the same days last month, a 6-month chart,
  the top 3 category movers and an end-of-month projection — all computed offline.

### Roadmap context

1. API sync contract + refresh tokens (`ger_fin_api`) — done.
2. **This spec** — store, sync engine, auth session, dashboard on local data, spending card.
3. Feature screens, each offline-first: transactions (create/edit/delete) first, then
   accounts, budgets, categories, recurring transactions, settings.

### Out of scope

Feature screens (create/edit forms), repository mutation methods for entities other than
transactions (they arrive with their screens; the outbox and engine already handle every
entity), background sync via `BGTaskScheduler`, conflict UI beyond "failed change"
retry/discard, field-level merge, CloudKit, multi-account switching.

## 2. Decisions

| Topic | Decision |
|---|---|
| Persistence | SwiftData, no third-party dependencies |
| Record model | One generic `EntityRecord` (entity + id + row JSON + a few indexed columns) for every synced table |
| Concurrency | One `ModelContext` (`mainContext`); store, repositories and `SyncEngine` are `@MainActor`; network I/O is async off the main thread |
| Source of truth | Local store; UI never reads the API directly (except auth) |
| Push | Outbox (`PendingChange`) replayed in order via existing REST endpoints |
| Pull | `GET /sync/changes?cursor=` until `hasMore == false` |
| Conflicts | Server applies last-write-wins on `clientModifiedAt`; deletes always win (`410`) |
| Dashboard totals | All computed locally from synced rows: net worth = Σ pulled account balances + effect of pending transaction changes; cash flow, budget left and spending from local transactions with the server's formulas. No `/reports` or `/budgets/{id}` calls |
| Ids | Generated on the device as **lowercase** UUID strings (the API's `uuid` validator rejects uppercase) |
| Auth | 1 h access JWT + 90-day rotating refresh token; `401` pauses sync, never wipes data |
| Data wipe | Only on explicit **Log out** (with warning if changes are unsynced) or sign-in as a different user |

## 3. Structure

```
GerFin/Core/Persistence   EntityRecord, PendingChange, SyncState (@Model), LocalStore
GerFin/Core/Sync          SyncEntity, JSONValue, SyncRows (wire DTOs), SyncChangesResponse,
                          ChangeWriter (outbox), SyncEngine, SyncStatus, NetworkMonitor
GerFin/Core/Auth          TokenPair, AuthSession (actor)
GerFin/Core/Storage       TokenStore (pair), KeychainTokenStore, InMemoryTokenStore
GerFin/Shared/Repositories LocalReader (reads), TransactionRepository (mutations)
GerFin/Features/Dashboard DashboardFigures, SpendingInsights, SpendingCard, SyncBanner,
                          FailedChangesView, view model + existing cards
```

New files are picked up by the synchronized folders; no `project.pbxproj` edits.

## 4. Local store

### 4.1 EntityRecord

One `@Model` for every synced table, unique on (`entity`, `id`):

| Field | Meaning |
|---|---|
| `entity` | `SyncEntity` raw value: `account`, `category`, `transaction`, `budget`, `recurringTransaction`, `userSettings` |
| `id` | Row id (lowercase UUID string) |
| `json` | Current local version of the row, encoded from the entity's wire DTO |
| `serverJSON` | Last server-confirmed version (`nil` if never confirmed) — used to restore on discard |
| `date` | `transactionDate` for transactions (indexed, for range reads); `nil` otherwise |
| `isDeleted` | Locally deleted, awaiting server confirmation; hidden from every read |
| `balancePending` / `balanceBase` / `confirmedAt` | Transactions only — see §7.1 |

Wire DTOs (`SyncRows`) mirror the API's raw model rows: relations are ids only, no nested
objects, no computed fields. A missing `clientModifiedAt` decodes as `nil`. Repositories return
these value types, never `@Model` instances, so views and view models stay SwiftData-free.

### 4.2 Supporting models

- `PendingChange`: `seq` (local, monotonic), `target` (`SyncEntity` raw value or `transfer`),
  `entityId`, `kind` (`create`/`update`/`delete`), `payload` (JSON object; for updates only the
  changed fields), `attempts`, `lastError`, `status` (`queued`/`failed`), `createdAt`.
- `SyncState` (single row): `cursor`, `lastSyncedAt`, `ownerUserId`, `rates` (USD-based
  `[currency: rate]` from `GET /currencies/rates`), `nextChangeSeq`.

### 4.3 Container

`LocalStore` (`@MainActor`) owns the `ModelContainer` (in-memory for unit tests, previews and
the `-uiTestStubAPI` launch) and exposes typed helpers over `mainContext`. `storeRevision`
(observable counter) increments after every local save and every pull.

## 5. Write path (ChangeWriter + TransactionRepository)

- Every mutation performs **one `save()`** that updates the record and appends or merges a
  `PendingChange`, stamping `clientModifiedAt = now`.
- Merging happens only into a change that has **never been sent** (`attempts == 0`) and is
  `queued`; the engine increments `attempts` *before* sending. Rules per `entityId`:
  - update after an unsent create → merged into the create payload;
  - update after a sent create (outcome unknown) → separate update (a replayed create returns
    the first stored row and ignores a new payload);
  - consecutive unsent updates → merged (later fields win);
  - delete of a record whose create is unsent → record and create removed, nothing sent;
  - delete of a record whose create was sent but not confirmed → queued `delete`;
  - delete of a synced record → `isDeleted = true`, queued `delete` (unsent updates dropped).
- Transfers: one mutation creates two transaction records (source and destination legs, ids
  chosen on the device, linked through `relatedTransactionId`) and **one** `PendingChange`
  (`target = transfer`, `POST /transfers` with `id` and `relatedId`). Deleting either leg marks
  both `isDeleted` and queues one `delete` of that leg (the server deletes both).
- After saving, the writer bumps `storeRevision` and asks the engine to sync after 1 s.
- `TransactionRepository` offers `create`, `update`, `delete`, `transfer`; other entities get
  their mutation methods with their screens (spec 3), using the same `ChangeWriter`.
- `LocalReader` offers the reads the dashboard needs (accounts, categories, transactions in a
  date range, budgets, settings, rates, pending/failed counts); all exclude `isDeleted`.

## 6. Sync engine

`SyncEngine` is `@MainActor`, using the same `LocalStore`.

### 6.1 Triggers and single-flight

App launch, `scenePhase` becoming active, `NetworkMonitor` (`NWPathMonitor`) reporting
satisfied, 1 s after a local write, pull-to-refresh, and every 5 minutes while in the
foreground. At most one run at a time; requests during a run schedule exactly one follow-up.

### 6.2 A run

1. **Push** `queued` changes in `seq` order (increment `attempts` and save before each request).

   | Response | Action |
   |---|---|
   | 2xx | Apply the returned row unless a newer change for that record exists; record `confirmedAt`; remove the change. A replayed create answers `201`, a repeated delete `200` — both success |
   | 410 | Delete the local record; drop remaining changes for that record |
   | 400 / 404 / 409 / 422 | Mark `failed` with the server message; mark later changes for the same record `failed`; continue with others |
   | 401 | `AuthSession` refreshes and the request is retried once (inside `LiveAPIClient`); refresh failure → stop, phase `needsSignIn` |
   | network error / 5xx | Stop the run; exponential backoff 2 s → 5 min cap |

2. **Pull** `GET /sync/changes` until `hasMore == false`: upsert each row **unless the record
   has queued/failed changes**; delete records listed in `deleted` (same exception); persist
   `cursor` after each page.
   - Rows may reference records that are missing locally (e.g. a transaction whose account
     was deleted — the server keeps such transactions). Store them; the UI copes.
   - `409` means the cursor is ahead of the server (database reset/restore): set `cursor = 0`
     and pull again, keeping pending changes.
   - After a complete pull that started at `T`, clear `balancePending` on transactions with no
     pending changes and `confirmedAt < T` (their effect is now in the pulled balances).
3. **Rates**: `GET /currencies/rates` → `SyncState.rates`.
4. Bump `storeRevision`, update `SyncStatus` (`lastSyncedAt` on success).

### 6.3 SyncStatus

`@MainActor @Observable`: `phase` (`idle`, `syncing`, `offline`, `needsSignIn`, `error`),
`lastSyncedAt`, `pendingCount`, `failedCount`.

### 6.4 Failed changes

`FailedChangesView` lists failed changes with the server message. **Retry** → `queued`
(`attempts` reset). **Discard** → drop all unsynced changes for the item (and its transfer twin), restore the
record from `serverJSON` (or delete it if it never existed on the server), clear its pending
balance effect, and request a sync.

## 7. Dashboard

| Card | Source |
|---|---|
| Net worth | Σ live account balances (base currency) + pending transaction effect (§7.1) |
| Cash flow (this month) | Local transactions, 1st of month → now |
| Budget left | Overall monthly budget for the current period: `amount + carriedOver − spent` |
| Spending (new) | `SpendingInsights` |
| Recent transactions | Local, newest first, top 5; "Pending" / failed markers |

All figures use the server's rules: transfer legs (`relatedTransactionId != nil`) excluded
from cash flow, budgets and spending; conversion `amount / rate[from] × rate[to]` with USD-based
rates (same as the API); a missing rate excludes that amount and marks the figure approximate
(`≈`). Budget spending includes the budget category and its child categories.

### 7.1 Pending effect on net worth

Pulled account balances already include every transaction the server has applied. A local
transaction change is not in them until its push is confirmed **and** a later pull delivers the
updated balances. So each transaction record tracks:
- `balancePending` — set on the first local change since the last clear;
- `balanceBase` — the version reflected in the pulled balances at that moment (`nil` for a
  record created on the device).

`effect = amount in its account's currency (0 if deleted)`;
net worth adds `effect(current) − effect(balanceBase)` for every `balancePending` transaction,
converted to the base currency. Cleared as in §6.2 step 2. Cards show "includes N pending" when
any pending change exists.

### 7.2 SpendingInsights

Pure function of (transactions, categories, rates, base currency, overall budget, `now`,
`Calendar`). Uses the device calendar and time zone; may differ from server UTC grouping near
midnight at month boundaries — accepted.

Included: `type == expense`, `relatedTransactionId == nil`, not deleted; magnitude converted
at the current rate.

Outputs:
1. **Month-to-date vs same days last month** — 1…today vs 1…min(today, last month's length).
   Amount and percentage; green when lower; no percentage when last month's value is zero.
2. **6-month chart** (Swift Charts) — 5 full months + current month-to-date; current bar
   highlighted; dashed rule at the mean of the 5 full months.
3. **Top 3 category movers** — largest absolute change, same day windows as (1); categories
   with zero in both windows skipped.
4. **Projection** — `spentSoFar / daysElapsed × daysInMonth`, compared with last month's full
   total and the overall monthly budget if one exists. Hidden for days 1–5 ("Too early to
   project").

### 7.3 States and banner

- Skeleton only before the first sync completes; "Not available offline yet" when nothing has
  ever synced and the app is offline.
- `SyncBanner`, one at a time: "Offline · updated 2h ago", "Syncing…" (subtle, only after
  ~1 s), "Sign in to sync" (tap → sign-in sheet), "N changes couldn't sync" (tap →
  `FailedChangesView`).
- Pull-to-refresh calls `syncEngine.requestSync()`.
- New string keys: `sync.*`, `dashboard.spending.*`.

## 8. Auth

- `TokenStore` stores a `TokenPair` (access, refresh, access expiry) in the Keychain
  (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, unchanged). A legacy plain access token
  is read as a pair without a refresh token.
- `AuthSession` (actor):
  - `validAccessToken()` refreshes proactively when the access token expires within 60 s;
    concurrent callers await one shared refresh `Task`.
  - `refresh()` calls `POST /auth/refresh`, stores the rotated pair.
  - Refresh rejected (401) → `needsSignIn`; tokens and data kept until the user signs in.
    Network failure during refresh is a network error, not `needsSignIn`.
- `LiveAPIClient` gets its bearer token from `AuthSession`; on `401` it refreshes once and
  retries. A 401 never logs out.
- `SessionStore.isAuthenticated` is true when a token pair exists, so the app opens offline
  into local data.
- Endpoints: `POST /auth/login` → `{access_token, refresh_token, expires_in}`;
  `POST /auth/refresh` `{refresh_token}` → same shape (a retry with the old token within 60 s
  still succeeds); `POST /auth/logout` with optional `{refresh_token}` also ends that refresh
  session; `POST /auth/register` unchanged (message reply), so the app signs in right after.
- After login the app loads `GET /users/me`; if `id != SyncState.ownerUserId` the store is
  wiped first. First sign-in shows "Setting up…" during the initial full pull.
- Log out: if `pendingCount + failedCount > 0`, confirm with a warning; then
  `POST /auth/logout` (best effort, includes the refresh token), clear Keychain, wipe store.

## 9. Error handling

- All API errors remain `APIError`; UI shows `error.userMessage`.
- SwiftData save failures in the writer throw to the caller; in `SyncEngine` they abort the
  run and set `phase = .error`.
- A pulled row that fails to decode: skip the page's cursor advance and end the run with
  `error` — never silently lose data.

## 10. Testing (TDD, Swift Testing; in-memory container)

- **ChangeWriter / TransactionRepository**: atomic record + outbox write; every merge rule;
  transfers; reads exclude deleted records.
- **SyncEngine** with a scriptable `StubAPIClient`: push order; 2xx/410/4xx(+dependents)/
  network error → backoff; edit during an in-flight push is not lost; pull does not overwrite
  records with pending changes; deletions applied; cursor per page; 409 resets the cursor;
  balance-pending cleared only after a later full pull; single-flight with one follow-up.
- **AuthSession**: proactive refresh; concurrent callers share one refresh; rejection sets
  `needsSignIn` and keeps data.
- **LiveAPIClient** (`StubURLProtocol`): 401 → refresh → retry once.
- **DashboardFigures**: net worth with pending create/update/delete; cash flow and budget left
  rules (transfers excluded, child categories, period bounds, missing rate → approximate).
- **SpendingInsights**: fixed `now`/`Calendar`; 31 vs 30-day and February windows; transfers
  excluded; category movers; projection hidden before day 6.
- **Owner guard**: different user wipes; same user keeps data and outbox.
- **UI (XCTest)**: `-uiTestStubAPI` login shows dashboard from the synced stub feed;
  `-uiTestStubAPI -uiTestOffline` with a seeded store shows cached data and the offline banner;
  spending card visible.
