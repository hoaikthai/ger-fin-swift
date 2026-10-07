# GerFin Native (SwiftUI) — Design

Date: 2026-10-06
Status: Approved in conversation, pending written-spec review

## 1. Goal

Rebuild `ger_fin_app` (Flutter) as a native iOS app, `ger_fin_app_swift`, with the same
screens and look, but backed by the real Go API (`ger_fin_api`) instead of dummy data:

- Real login and sign-up against `/auth/*`.
- Real dashboard data from reports, budgets and transactions endpoints.

Success: a user can sign up or log in against a locally running `ger_fin_api`, see their
real net worth, this month's income/expense/net, remaining overall budget and five most
recent transactions, pull to refresh, and log out. The token survives app relaunch.

### Out of scope

Quick actions, the FAB, notifications, "Forgot Password?" and "View All" remain no-op
placeholders, as in Flutter. No transactions/budgets/settings screens, no refresh tokens
(API has none), no certificate pinning, no macOS target, English only.

## 2. Platform and tooling

- iOS 26.0+ deployment target, iPhone-first SwiftUI, Swift 6 language mode, Xcode 26.2+ (device testing on iOS 27 may need a newer Xcode).
- Plain Xcode project using file-system synchronized groups (no XcodeGen/Tuist).
- No third-party dependencies (URLSession, Security framework, Swift Testing, XCTest).
- Targets: `GerFin` (app), `GerFinTests` (Swift Testing unit tests), `GerFinUITests` (XCTest UI).
- Bundle id: `com.gerfin.app.swift`.

## 3. Project layout

```
ger_fin_app_swift/
├── GerFin.xcodeproj
├── Config/
│   ├── Dev.xcconfig         # Debug   → API_BASE_URL = http://localhost:3000/api/v1
│   ├── Prod.xcconfig        # Release → API_BASE_URL = https://<fill in>/api/v1
│   ├── Info.plist           # Release: APIBaseURL = $(API_BASE_URL)
│   └── Info-Dev.plist       # Debug: same + NSAllowsLocalNetworking
├── GerFin/
│   ├── App/                 # GerFinApp, RootView (auth gate), AppEnvironment
│   ├── Core/
│   │   ├── Network/         # APIClient protocol, LiveAPIClient, Endpoint, APIError, JSON coding
│   │   ├── Storage/         # TokenStore protocol, KeychainTokenStore
│   │   ├── Theme/           # AppColors, CardStyle, PrimaryButtonStyle
│   │   └── Utils/           # Formatters, Validators, FieldError, PersonName, CategoryIcon
│   ├── Features/
│   │   ├── Auth/            # AuthView, LoginForm, SignUpForm, AuthViewModel
│   │   └── Dashboard/       # DashboardView, BalanceCard, MonthSummaryCard,
│   │                        # QuickActionsCard, RecentTransactionsCard, DashboardViewModel
│   ├── Shared/
│   │   ├── Models/          # Codable DTOs (see §5)
│   │   ├── Session/         # SessionStore
│   │   └── Views/           # FormField, SubmitButton, ErrorBanner, InlineErrorView
│   └── Resources/           # Localizable.xcstrings, Assets.xcassets (AppIcon)
├── GerFinTests/
├── GerFinUITests/
├── CLAUDE.md
└── README.md
```

`API_BASE_URL` flows xcconfig → Info.plist key `APIBaseURL` → `AppEnvironment.apiBaseURL`.
In xcconfig `//` starts a comment, so URLs are written as `http:/$()/localhost:3000/api/v1`.

## 4. Architecture

- **State:** `@Observable @MainActor` view models, passed in through view initialisers;
  `RootView` builds them from `AppEnvironment`.
- **SessionStore** (`@Observable`): owns `isAuthenticated`, reads/writes the token through
  `TokenStore`, exposes `login(token:)` and `logout()`. On launch it is authenticated iff a
  non-empty token exists in the Keychain (same rule as Flutter `AuthService.initialize`).
- **RootView** switches between `AuthView` and `DashboardView` based on
  `session.isAuthenticated`. This replaces Flutter's `AuthGuard` + go_router redirect.
- **APIClient** protocol:
  `func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response`
  (untyped `throws`, but every error thrown is an `APIError`).
  - `LiveAPIClient` uses `URLSession`, base URL from `AppEnvironment`, adds
    `Authorization: Bearer <token>` when the endpoint requires auth and a token exists,
    `Content-Type`/`Accept: application/json`, 30 s timeout.
  - On HTTP 401 from an authenticated endpoint it calls its `onUnauthorized` closure
    (wired to `session.logout()`) before throwing
    `.unauthorized`.
  - `StubAPIClient` (in app target, used by previews and UI tests) returns canned data.
- **AppEnvironment**: composition root building `KeychainTokenStore`, `SessionStore` and
  the API client. Launch argument `-uiTestStubAPI` selects `StubAPIClient` and an in-memory
  token store.

## 5. API contract used

All endpoints are served under `/api/v1` (base URL includes it, so endpoint paths below are relative to it). Default dev port 3000. This prefix requires a pending `ger_fin_api` change (`r.Group("/api/v1")`, handled in a separate session); `/health` and `/swagger` stay at root.

| Use | Request | Response fields used |
|---|---|---|
| Login | `POST /auth/login` `{email, password}` | `access_token` |
| Sign up | `POST /auth/register` `{email, password, firstName?, lastName?}` | (body ignored — user object or message) → then login |
| Balance | `GET /reports/net-worth` | `total`, `baseCurrency` |
| This month | `GET /reports/cash-flow` (defaults: 1st of month → today) | `actual.income`, `actual.expense`, `actual.net` |
| Budget list | `GET /budgets` (defaults: current month/year) | `id`, `categoryId`, `periodType`, `isActive` |
| Budget detail | `GET /budgets/{id}` | `progress.remaining`, `currency` |
| Recent tx | `GET /transactions?period=month` (ordered `transactionDate DESC`) | `id`, `type`, `amount`, `description`, `transactionDate`, `category.name`, `baseCurrency` |

Error body: `{statusCode: Int, message: String | [String], error: String}`.

Budget Left: choose the first budget with `categoryId == nil`, `periodType == "monthly"`,
`isActive == true`; fetch its detail. None found → display "—" (not an error).

Expense transaction `amount`s and `actual.expense` are negative from the API; the Expenses tile
shows the magnitude (`abs`), Income and Savings keep their signs.

Transaction `type` is `"income" | "expense"`. Display sign comes from `type`, not from the
sign of `amount`.

### Date decoding

Custom `JSONDecoder.DateDecodingStrategy` trying, in order: ISO 8601 with fractional
seconds, ISO 8601 without, `yyyy-MM-dd` (UTC, POSIX locale). Failure → `DecodingError`.

## 6. Screens

### Auth

- Header: "GerFin" (bold, primary green, large title size), subtitle "Personal Finance Management".
- Segmented `Picker`: Login | Sign Up.
- **Login form:** Email (email keyboard, no autocapitalization, `.username` content type),
  Password (secure with eye toggle, `.password` content type), primary "Login" button with
  inline `ProgressView` while loading and disabled during load, "Forgot Password?" text
  button (no-op).
- **Sign Up form:** Full Name, Email, Password, Confirm Password (each secure field has its
  own eye toggle), primary "Sign Up" button.
- **Validation** runs on submit; per-field error text shown beneath the field; editing a
  field clears its error.
  - Email: required; must not contain `..`; must match `^[a-zA-Z0-9._+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$`.
  - Login password: required.
  - Sign-up password: required, ≥ 8 chars.
  - Confirm password: required, equals password.
  - Full name: required after trimming.
- **Name split:** trim, split on first whitespace run → `firstName` = first token,
  `lastName` = remainder (omitted from JSON if empty).
- **Sign-up flow:** register → login with same credentials → `session.login(token:)`.
- **Errors:** dismissible banner at top of form showing the mapped message (§7).

### Dashboard

- `NavigationStack`, title "Dashboard"; toolbar trailing: bell button (no-op) and a
  `Menu` with person icon containing "Logout" (destructive) → `session.logout()`.
- Scroll content, 16 pt padding, 16 pt spacing:
  1. "Welcome back!" (title2 bold) + "Here's your financial overview" (secondary).
  2. **BalanceCard:** green gradient (`#4CAF50` → 80 % opacity), white text. "Total Balance",
     amount in large bold, subtitle row with trend icon: "This month: +₫X" / "This month: −₫X"
     from cash-flow `actual.net` (arrow up/green-ish for ≥ 0, down for < 0, text stays white).
  3. **MonthSummaryCard** "This Month": 2×2 grid — Income (arrow.down, green),
     Expenses (arrow.up, red), Savings = net (banknote/savings, blue),
     Budget Left (wallet, orange). Icon in 10 %-tinted rounded square, label in caption
     secondary, amount in subheadline bold.
  4. **QuickActionsCard:** Add Income, Add Expense, Transfer, View Reports — no-op buttons.
  5. **RecentTransactionsCard:** header with "Recent Transactions" + "View All" (no-op);
     up to 5 rows separated by dividers. Row: tinted icon (green for income, red for expense;
     SF Symbol picked by keyword match on category name, fallback `creditcard`), description,
     category name (secondary), signed coloured amount, date `dd/MM/yyyy`. Empty →
     "No transactions this month".
- Floating "+" circular green button bottom-trailing (no-op).
- **Loading:** `DashboardViewModel.load()` runs the four fetches concurrently
  (`async let`: net worth, cash flow, budget-left chain, transactions). Each card has its
  own `LoadState<T>` (`idle | loading | loaded(T) | failed(String)`). First load shows
  `.redacted(reason: .placeholder)` skeletons; `.refreshable` triggers reload; a failed
  card shows `InlineErrorView` with "Retry" that reloads only that card. BalanceCard's
  subtitle depends on cash flow; if cash flow failed the subtitle is hidden.
- `.task` triggers the initial load once.

## 7. Errors

`APIError: Error, Equatable`:

- `.unauthorized`
- `.server(status: Int, message: String)` — message from body (array joined by `\n`),
  falling back to `HTTPURLResponse.localizedString(forStatusCode:)`
- `.network(URLError.Code)`
- `.decoding(String)`
- `.invalidResponse`

User-facing mapping (localized):

| Error | Message |
|---|---|
| `.unauthorized` on login | "Invalid email or password" |
| `.unauthorized` elsewhere | (session cleared, no message) |
| `.server` | server message as-is |
| `.network(.timedOut)` | "Connection timeout. Please check your internet connection." |
| `.network(other)` | "Connection error. Please check your internet connection." |
| `.decoding`, `.invalidResponse` | "An unexpected error occurred" |

## 8. Formatting

- Display currency for net worth and cash-flow amounts is `NetWorth.baseCurrency`
  (cash-flow has no currency field), defaulting to `VND` until net worth loads. Budget Left
  uses the budget's own `currency`; transactions use `account.currency ?? baseCurrency`.

- Currency: `baseCurrency == "VND"` → `₫` prefix; otherwise ISO code + space prefix.
  Grouping `,`, no decimals for VND, 2 decimals for others; `en_US_POSIX`-style grouping
  via `NumberFormatter` with fixed locale `en_US`. Example: `₫25,430,000`, `USD 1,200.50`.
- Signed display: `+` for income, `−` (U+2212) for expense, applied to absolute value.
- Dates: `dd/MM/yyyy`, device time zone.

## 9. Theme

- Primary `#4CAF50`, dark green `#2E7D32`, light green `#81C784`, accent `#66BB6A`.
- Colours defined in code (`AppColors`, dynamic `UIColor` light/dark providers): background, surface
  (light `#FFFFFF` / dark `#1A1A1A`), card (light `#FFFFFF` / dark `#2A2A2A`),
  field fill (light `#F5F5F5` / dark `#2A2A2A`).
- Cards 12 pt corner radius with subtle shadow in light mode; buttons 8 pt radius;
  text fields filled, 8 pt radius, 2 pt primary border when focused.
- Follows system appearance. App accent colour = primary.

## 10. Localization

`Localizable.xcstrings`, English only, keys namespaced like Flutter ARB:
`common.*`, `auth.*`, `dashboard.*`, `errors.*`, `validation.*`. All UI text uses keys;
no literal user-facing strings in views.

## 11. Security

- Token in Keychain: `kSecClassGenericPassword`, service `com.gerfin.app.swift`,
  account `access_token`, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
- ATS: Release (`Config/Info.plist`) enforces HTTPS. Debug (`Config/Info-Dev.plist`) adds
  `NSAllowsLocalNetworking = YES` only.
- No logging of request bodies or tokens.

## 12. Testing

Swift Testing for unit tests; XCTest for UI tests.

- `ValidatorsTests` — cases ported from Flutter `validators_test.dart`.
- `FormattersTests` — VND, non-VND, signed, dates.
- `NameSplitterTests`.
- `JSONCodingTests` — date strategy (fractional/non-fractional/date-only), error body with
  string and array `message`.
- `LiveAPIClientTests` — stub `URLProtocol`: Bearer header present/absent, 401 → logout +
  `.unauthorized`, server error mapping, timeout mapping, decoding each endpoint fixture.
- `SessionStoreTests` — in-memory `TokenStore`: initial state, login, logout.
- `AuthViewModelTests` — fake `APIClient`: validation errors, login success, login 401
  message, register 409 message, register → auto-login.
- `DashboardViewModelTests` — all loaded; one card fails while others load; no overall
  budget → "—"; retry single card. (401 → logout is covered by `LiveAPIClientTests`.)
- `GerFinUITests.testLoginShowsDashboardAndLogout` — launches with `-uiTestStubAPI`.

Command:
`xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination 'platform=iOS Simulator,name=<installed iPhone>'`

## 13. Conventions

- Swift API Design Guidelines; one primary type per file; files named after the type.
- Git: Conventional Commits (`type(scope): subject`, imperative, ≤ 72 chars, optional body).
- `CLAUDE.md` in project root documents structure, commands and conventions above.
