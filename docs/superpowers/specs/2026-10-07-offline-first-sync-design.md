# Offline-First Store, Sync Engine and Spending Insights — Design

Date: 2026-10-07
Status: Approved in conversation, pending written-spec review
Depends on: `ger_fin_api/docs/superpowers/specs/2026-10-07-sync-and-refresh-tokens-design.md`
(the sync contract and refresh tokens; the API ships first).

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
  server exactly.
- A user who opens the app at least once every 90 days never re-enters their password; an
  expired session never discards local data or pending changes.
- The dashboard shows month-to-date spending vs the same days last month, a 6-month chart,
  the top 3 category movers and an end-of-month projection — all computed offline.

### Roadmap context

1. API sync contract + refresh tokens (`ger_fin_api`, companion spec).
2. **This spec** — store, sync engine, auth session, dashboard on local data, spending card.
3. Feature screens, each offline-first: transactions (create/edit/delete) first, then
   accounts, budgets, categories, recurring transactions, settings.

### Out of scope

Feature screens (create/edit forms), background sync via `BGTaskScheduler`, conflict UI
beyond "failed change" retry/discard, field-level merge, CloudKit, multi-account switching,
the Flutter app (retired).

## 2. Decisions

| Topic | Decision |
|---|---|
| Persistence | SwiftData, no third-party dependencies |
| Source of truth | Local store; UI never reads the API directly (except auth) |
| Push | Outbox (`PendingChange`) replayed in order via existing REST endpoints |
| Pull | `GET /sync/changes?cursor=` until `hasMore == false` |
| Conflicts | Server applies last-write-wins on `clientModifiedAt`; deletes always win (`410`) |
| Dashboard totals | Net worth and budget left: server snapshot + local delta of pending changes. Cash flow and spending: computed locally |
| Auth | 1 h access JWT + 90-day rotating refresh token; `401` pauses sync, never wipes data |
| Data wipe | Only on explicit **Log out** (with warning if changes are unsynced) or sign-in as a different user |

## 3. Structure

```
GerFin/Core/Persistence   @Model records, PendingChange, SyncState, ReportSnapshot,
                          LocalStore (ModelContainer factory), mappers DTO <-> record
GerFin/Core/Sync          SyncEngine (@ModelActor), SyncStatus (@Observable), NetworkMonitor,
                          SyncChangesResponse DTO, PushOutcome mapping
GerFin/Core/Auth          AuthSession (actor), TokenPair, KeychainTokenStore (pair)
GerFin/Shared/Repositories  TransactionRepository, AccountRepository, CategoryRepository,
                          BudgetRepository, RecurringTransactionRepository, SettingsRepository
GerFin/Features/Dashboard DashboardFigures, SpendingInsights, SpendingCard, SyncBanner,
                          FailedChangesView
```

New files are picked up by the synchronized folders; no `project.pbxproj` edits.

## 4. Local store

### 4.1 Records

One `@Model` per synced entity: `AccountRecord`, `CategoryRecord`, `TransactionRecord`,
`BudgetRecord`, `RecurringTransactionRecord`, `UserSettingsRecord`, plus
`ExchangeRateRecord` (read-only).

Every synced record has:
- `@Attribute(.unique) var id: UUID` and the server fields (relations stored as ids, e.g.
  `accountId`, `categoryId`, `relatedTransactionId`).
- `clientModifiedAt: Date?`, `serverSeq: Int64?`.
- `syncedBase: Data?` — JSON of the last server-confirmed version; kept while the record
  has pending changes **or** its effect is not yet in a newer snapshot (§7.1). `nil` for
  records created locally and never confirmed.
- `pendingDeletion: Bool` — locally deleted, awaiting server confirmation; hidden from UI.

The existing `Decodable` DTOs in `Shared/Models` remain the network models; each entity
gets a mapper DTO ↔ record. Repositories return value types (DTO-like structs), never
`@Model` instances, so views and view models stay SwiftData-free and testable.

### 4.2 Supporting models

- `PendingChange`: `seq: Int64` (local, monotonic), `entity`, `entityId: UUID`,
  `kind` (`create`/`update`/`delete`), `payload: Data` (request body JSON), `createdAt`,
  `attempts`, `lastError: String?`, `status` (`queued`/`failed`), `pushedAt: Date?`.
- `SyncState` (single row): `cursor: Int64`, `lastSyncedAt: Date?`, `ownerUserId: UUID?`.
- `ReportSnapshot`: `key` (`netWorth`, `budgetProgress`), `body: Data`, `fetchedAt`.

### 4.3 Container

`LocalStore.makeContainer(inMemory:)` owned by `AppEnvironment`. In-memory for unit tests,
previews and the `-uiTestStubAPI` launch.

## 5. Repositories and the write path

- `@MainActor`, using the container's `mainContext`.
- Every mutation performs **one `save()`** that updates the record and appends a
  `PendingChange`, setting `clientModifiedAt = now` and capturing `syncedBase` if not set.
- Outbox coalescing (per `entityId`, only among `queued` changes):
  - update after a queued create → merged into the create payload;
  - consecutive updates → merged into the latest update payload;
  - delete of a record whose create is still queued → record and create removed, nothing sent;
  - delete of a synced record → `pendingDeletion = true`, queued `delete`.
- After saving, the repository bumps `storeRevision` and calls `syncEngine.requestSync(after: 1s)`.
- Reads: e.g. `TransactionRepository.recent(limit:)`, `.inRange(_:)`; all exclude
  `pendingDeletion`. View models reload when `storeRevision` changes.

Feature screens (spec 3) are the first callers of the mutation API; this spec ships the
repositories with full unit tests.

## 6. Sync engine

`SyncEngine` is a `@ModelActor` with its own context.

### 6.1 Triggers and single-flight

App launch, `scenePhase` becoming active, `NetworkMonitor` (`NWPathMonitor`) reporting
satisfied, 1 s after a local write, pull-to-refresh, and every 5 minutes while in the
foreground. At most one run at a time; requests during a run schedule exactly one follow-up.

### 6.2 A run

1. **Push** `queued` changes in `seq` order. Each request carries the client `id` (creates)
   and `clientModifiedAt`.

   | Response | Action |
   |---|---|
   | 2xx | Apply the returned row unless a newer `PendingChange` for that entity exists; remove the change; set `pushedAt` bookkeeping for §7.1 |
   | 410 | Delete the local record; drop remaining changes for that entity |
   | 400 / 404 / 409 / 422 | Mark `failed` with the server message; also mark later changes for the same entity `failed` (preserves order); continue with others |
   | 401 | `AuthSession.refresh()` then retry once; refresh failure → stop, status `needsSignIn` |
   | network error / 5xx | Stop the run; exponential backoff 2 s → 5 min cap |

2. **Pull** `GET /sync/changes` until `hasMore == false`: upsert each row **unless the
   record has queued/failed changes** (local intent is kept until its push resolves); apply
   `deleted`; persist `cursor` after each page.
3. **Refresh** `ReportSnapshot`s (net worth, overall budget progress) and exchange rates.
   Snapshot success clears `syncedBase` of records whose push completed before `fetchedAt`
   and that have no further pending changes.
4. Bump `storeRevision`, update `SyncStatus`.

### 6.3 SyncStatus

`@MainActor @Observable`: `phase` (`idle`, `syncing`, `offline`, `needsSignIn`, `error`),
`lastSyncedAt`, `pendingCount`, `failedCount`.

### 6.4 Failed changes

`FailedChangesView` lists failed changes with the server message. **Retry** → `queued`.
**Discard** → drop the change (and later ones for that entity), restore the record from
`syncedBase` (or delete it if it never existed on the server), and request a sync.

## 7. Dashboard

| Card | Source |
|---|---|
| Net worth | `ReportSnapshot.netWorth` + delta of pending changes |
| Budget left | `ReportSnapshot.budgetProgress` + delta of pending changes |
| Cash flow (this month) | Computed locally from transactions |
| Spending (new) | `SpendingInsights`, computed locally |
| Recent transactions | Local, newest first, top 5; "Pending" / failed markers |

### 7.1 DashboardFigures (snapshot + delta)

For every record with a non-nil `syncedBase` or `pendingDeletion`:
`delta = effect(current) − effect(syncedBase)` (missing side counts as zero; a pending
deletion's current effect is zero).

- **Net worth**: transaction effect = signed amount (expenses are negative) in the account
  currency → base currency; transfers net out naturally; account create/edit contributes its
  opening balance change.
- **Budget left**: expenses in the budget's category (any category for the overall budget)
  inside its period, converted to the budget currency, reduce `remaining`; a budget amount
  change shifts it.
- Conversion uses cached `ExchangeRateRecord`s at the current rate (same as the server). A
  missing rate excludes that delta and marks the figure approximate (`≈`).
- A pushed record keeps contributing its delta until a snapshot fetched **after** its push
  exists (prevents a gap if a run pushes but fails before refreshing snapshots).
- Cards show "includes N pending" when a delta is applied.

### 7.2 SpendingInsights

Pure function of (transactions, rates, base currency, `now`, `Calendar`). Uses the device
calendar and time zone; may differ from server UTC grouping near midnight at month
boundaries — accepted.

Included: `type == expense`, `relatedTransactionId == nil` (transfer legs excluded),
not `pendingDeletion`; magnitude of the amount converted at the current rate. Missing rate →
excluded and result marked approximate.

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

- Skeleton only before the first data exists; "Not available offline yet" only when there is
  no snapshot and the app is offline.
- `SyncBanner`, one at a time: "Offline · updated 2h ago", "Syncing…" (subtle, only after
  ~1 s), "Sign in to sync" (tap → sign-in sheet), "N changes couldn't sync" (tap →
  `FailedChangesView`).
- Pull-to-refresh calls `syncEngine.requestSync()`.
- New string keys: `sync.*`, `dashboard.spending.*`.

## 8. Auth

- `TokenStore` stores a `TokenPair` (access, refresh, access expiry) in the Keychain
  (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, unchanged).
- `AuthSession` (actor):
  - `validAccessToken()` refreshes proactively when the access token expires within 60 s;
    concurrent callers await one shared refresh `Task`.
  - `refresh()` calls `POST /auth/refresh`, stores the rotated pair.
  - Refresh failure → `SyncStatus.phase = .needsSignIn`; tokens kept until the user signs in.
- `LiveAPIClient` gets its bearer token from `AuthSession`; on `401` it refreshes once and
  retries. `onUnauthorized` no longer logs out.
- `SessionStore.isAuthenticated` is true when a refresh token exists, so the app opens
  offline into local data.
- Sign-in: `LoginResponse` gains `refresh_token`, `expires_in`. After login the app loads
  `GET /users/me`; if `id != SyncState.ownerUserId` the store is wiped first. First sign-in
  shows a "Setting up…" state during the initial full pull.
- Log out: if `pendingCount + failedCount > 0`, confirm with a warning; then
  `POST /auth/logout` (best effort, includes the refresh token), clear Keychain, wipe store.
- Migration from the current build: an existing access-only token keeps working until it
  expires; the next sign-in obtains a refresh token.

## 9. Error handling

- All API errors remain `APIError`; UI shows `error.userMessage`.
- SwiftData save failures in repositories throw to the caller (feature screens surface them);
  in `SyncEngine` they abort the run and set `phase = .error`.
- Decoding failures of a single pulled row: log, skip the row, do **not** advance the cursor
  past the page (run ends with `error`) — never silently lose data.

## 10. Testing (TDD, Swift Testing; in-memory container)

- **Repositories**: atomic record + outbox write; all coalescing rules; reads exclude
  `pendingDeletion`.
- **SyncEngine** with a scriptable `StubAPIClient`: push order; 2xx/410/4xx(+dependents)/
  401→refresh/5xx→backoff; pull does not overwrite records with pending changes; deletions
  applied; cursor persisted per page; single-flight with exactly one follow-up.
- **AuthSession**: proactive refresh; concurrent callers share one refresh; failure sets
  `needsSignIn` and keeps data.
- **LiveAPIClient** (`StubURLProtocol`): 401 → refresh → retry once.
- **DashboardFigures**: create/update/delete deltas for net worth and budget; missing rate →
  approximate; delta persists until a newer snapshot.
- **SpendingInsights**: fixed `now`/`Calendar`; 31 vs 30-day and February windows; transfers
  excluded; category movers; projection hidden before day 6.
- **Owner guard**: different user wipes; same user keeps data and outbox.
- **UI (XCTest, `-uiTestStubAPI`)**: launch with stubbed offline state shows cached dashboard
  and offline banner; spending card visible.
