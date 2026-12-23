# GerFin — Product Specification

GerFin is a personal finance app for iPhone. It lets someone see where their money stands:
total net worth across accounts, what came in and went out this month, how much of the
monthly budget is left, and their latest transactions. It supports several currencies, with
Vietnamese đồng (VND) as the default.

This document describes what the app does for the user. For technical design, see
`docs/superpowers/specs/`.

Status labels used below:

- **Live**: works in the app today.
- **In progress**: the groundwork exists but the user can't reach it yet.
- **Placeholder**: shown on screen but does nothing yet.
- **Planned**: on the roadmap, not started.

---

## 1. Accounts and access

### 1.1 Sign up (Live)

A new user creates an account with:

| Field | Rule |
|---|---|
| Full name | Required. The first word is the first name; the rest is the last name ("Nguyen Van A" → first "Nguyen", last "Van A"). |
| Email | Required, must be a valid email address. Leading and trailing spaces are ignored. |
| Password | Required, at least 8 characters. |
| Confirm password | Required, must match the password. |

After a successful sign-up the user is signed in automatically and lands on the dashboard.

### 1.2 Log in (Live)

The user logs in with email and password. Both are required and the email must be valid.
A wrong email or password shows "Invalid email or password".

### 1.3 Form behaviour (Live)

- Login and Sign Up are two tabs on one screen. Switching tabs clears all errors.
- Each field shows its own error under it, and the error clears as soon as the user edits
  that field.
- Problems from the server (wrong credentials, no connection, timeout) appear in a red
  banner at the top. The user can close it.
- Password fields have a show/hide toggle.
- While a request is running, the submit button shows a spinner and the user can't submit
  again or switch tabs.
- Email and password fields work with iOS password autofill.

### 1.4 Staying signed in (Live)

- The user stays signed in after closing and reopening the app. Credentials are kept in the
  iOS Keychain on this device only.
- The session renews itself in the background, so a user who opens the app at least once
  every 90 days never has to type their password again.
- If the server ends the session (for example, the user signed out on the server), the app
  shows "Sign in to sync" and a sign-in sheet. Data on the device, including unsynced
  changes, is kept until the user signs in again.

### 1.5 Protecting data between users (Live)

When someone signs in, the app checks which account the data on the device belongs to. If it
belongs to a different user, that data is erased before anything is shown. If the check
can't be completed, the sign-in is cancelled, so one person never sees another's data.

### 1.6 Log out (Live)

Log out is in the account menu (top right of the dashboard). It:

- warns first if some changes haven't reached the server yet ("Log out with unsynced
  changes?"), because those changes will be lost;
- ends the session on the server if it can (waiting at most 2 seconds, so a bad connection
  never blocks logging out);
- erases the user's data from the device and returns to the login screen.

### 1.7 Forgot password (Placeholder)

The "Forgot Password?" link is shown but does nothing yet.

---

## 2. Dashboard (Live)

The dashboard is the home screen after sign-in. It greets the user ("Welcome back!") and
shows a financial overview. Every figure is computed on the device from synced data, so it
works offline. Pulling down syncs and refreshes.

### 2.1 Total Balance

- **Net worth**: the total of all active account balances, shown in the user's base currency,
  including changes that haven't synced yet.
- **This month's change**: income minus expenses for the current month, with an up arrow
  when positive and a down arrow when negative.
- "Includes N pending changes" appears when local changes haven't synced yet.
- Tapping the card opens the Accounts screen (§4.7). A chevron on the card shows that it can
  be tapped, and VoiceOver reads the hint "Shows your accounts".

### 2.2 This Month

Four tiles for the period from the 1st of the current month to today:

| Tile | Meaning |
|---|---|
| Income | Total money received |
| Expenses | Total money spent (shown as a positive amount) |
| Savings | Income minus expenses |
| Budget Left | What remains of the overall budget of the current period. Shows "—" if the user has none. Tapping the tile opens the Budgets screen (§4.10). |

The "overall budget" is an active budget that covers all spending, not a single category.
A monthly one is used first. Budget left = budget amount + amount carried over − spending so
far. Under the value, a line shows "≈ amount/day · N days" (what can be spent each day until
the period ends), or "Over budget" when spending is above the budget. No line shows when
nothing is left to spend.

### 2.3 Spending

See §4.6.

### 2.4 Quick Actions

- **Add Income**, **Add Expense** and **Transfer** are live. Each opens the transaction sheet
  (§4.4) on that tab.
- **View Reports** is a placeholder. It does nothing yet.

### 2.5 Recent Transactions

- Shows the 5 most recent transactions, newest first.
- Each row shows: an icon for its category, the description, the category name, the amount
  and the date (DD/MM/YYYY).
- Income is green with a "+"; expenses are red with a "−".
- Amounts are shown in the currency of the account the transaction belongs to.
- A transaction that hasn't synced yet is marked "Pending"; one the server rejected is marked
  "Not synced".
- If there are no transactions, the card says "No transactions this month".
- Tapping a row opens the transaction sheet to edit it (§4.4).
- "View All" opens the transaction list, month by month (§4.4).

#### Category icons

The icon is chosen from the category name:

| Category name contains | Icon |
|---|---|
| salary, wage, bonus, work | Briefcase |
| freelance | Laptop |
| coffee, cafe | Coffee cup |
| food, dining, grocer, restaurant | Shopping cart |
| electric, utilit, water, internet, bill | Lightning bolt |
| rent, home, house | House |
| health, medical, pharma | Medical case |
| transport, fuel, taxi, car | Car |
| shop, cloth | Shopping bag |
| entertain, movie, game | Film |
| anything else | Credit card |

The first match in this order wins, so "Healthcare" gets the medical icon, not the car.

### 2.6 Before the first sync

- Right after the first sign-in, the dashboard shows "Setting up…" with grey placeholders
  until the first sync finishes.
- If the device has never synced and is offline, it says "Not available offline yet".
- Once data has synced, the dashboard always opens with it, online or not.

### 2.7 Other dashboard controls

- The floating "+" button is live. It opens the transaction sheet to add an expense (§4.4).
- The notifications bell is a placeholder. It does nothing yet.

---

## 3. Money formatting (Live)

| Case | Example |
|---|---|
| VND | `₫1,250,000` (no decimals) |
| Other currencies | `USD 1,250.50` (code first, two decimals) |
| Negative amount | `−₫50,000` |
| Signed transaction amount | `+₫5,000,000` / `−₫120,000` |
| Dates | `21/10/2026` |

If an amount has no currency information, the user's base currency is used (VND by default).

---

## 4. Offline-first (Live)

GerFin works without a connection. Data is kept on the phone, and changes sync with the
server when a connection is available.

### 4.1 What the user gets

- **Opens offline**: the app opens straight to the dashboard with the last-known data and an
  "Offline · updated 2h ago" style banner.
- **Instant changes**: adding, editing or deleting something shows up at once, survives
  closing the app, and reaches the server exactly once when back online.
- **Accurate totals right away**: net worth and budget left include changes that haven't
  synced yet. The dashboard notes when figures include pending changes.
- **Instant changes** apply to transactions today (see §4.4).
- **Automatic sync**: when the app opens, when it comes back to the foreground, when the
  connection returns, shortly after each change, on pull-to-refresh, and every few minutes
  while the app is open.
- **Sync status banner**, one message at a time, in this order of importance: "Sign in to
  sync", "Offline · updated 2h ago", "N changes couldn't sync" (tap to review), a sync error,
  or "Syncing…" (only if a sync takes more than a second).

### 4.2 Data kept on the device

Accounts, categories, transactions, budgets, recurring transactions, user settings and
exchange rates.

### 4.3 Conflicts and failed changes

- If the same item was changed on two devices, the most recent change wins.
- A deletion always wins over an edit.
- If the server rejects a change (for example, invalid data), it is marked "couldn't sync"
  with the server's reason. Later changes to the same item wait behind it and show "Waiting
  for an earlier change to this item".
- Tapping "N changes couldn't sync" opens a list. For each failed change the user can **Retry** (send it again) or **Discard** (throw the
  local change away and go back to the server's version, or remove the item if the server
  never had it).
- Connection or server outages don't fail changes. The app keeps retrying, waiting longer
  each time (from 2 seconds up to 5 minutes).

### 4.4 Transactions (Live)

- **Create** income or expense: amount, description, category, account, date.
- **Edit** any of those fields.
- **Delete** a transaction.
- **Transfer** between two of the user's accounts. This creates two linked transactions
  (money out of one account, money in to the other) using the built-in "Outgoing transfer"
  and "Incoming transfer" categories. If the accounts use different currencies, the
  destination amount can differ. Deleting either side deletes both.
- Transfers are left out of income, expenses, budgets and spending figures, because they
  move money between the user's own accounts without changing their total.

#### The transaction sheet

- One sheet with three tabs: Expense, Income and Transfer.
- The short form asks for the amount and a category. "More details" shows the description,
  account and date.
- An amount in VND is kept to whole numbers.
- The date cannot be after today.
- Save is available when the amount, the category and the account are set. An empty
  description takes the category's name.
- A transfer asks for the amount and the two accounts. "More details" shows the description and
  the date. If the two accounts use different currencies, it also asks for the amount received.
- Save for a transfer is available when the two accounts are different active accounts and the
  amount is more than 0. If the two accounts use different currencies, the amount received is
  also required. The To list does not show the account selected in From.
- Before the first sync there are no active accounts. The sheet then shows "Available after the
  first sync" in place of the form, and there is no Save button.
- With fewer than two active accounts, the Transfer tab shows "You need two active accounts to
  make a transfer." and there is no Save button.
- Tapping an income or expense opens the same sheet to edit it, with a Delete button. Save is
  available only after at least one field changes, and it sends only the changed fields.
- Tapping a transfer shows its details. A transfer can only be deleted, not edited.
- Every delete asks for confirmation first.

#### The transaction list ("View All")

- Shows the transactions of one month, newest first, grouped by day.
- It starts on the current month. The user can go back month by month, but not forward past the
  current month.
- Each row looks like a Recent Transactions row (§2.5). Transfer legs are shown like other
  rows.
- A month with no transactions says "No transactions this month".
- Tapping a row opens the transaction sheet. Swiping a row left shows Delete, with the same
  confirmation as the sheet.

### 4.5 Multi-currency

Exchange rates come from the server and are stored on the device, so totals can be converted
offline. If a rate is missing, the figure leaves that amount out and is marked approximate (≈).

### 4.6 Spending card (Live)

A dashboard card, worked out from on-device data:

1. **This month vs last month**: spending so far this month compared with the same days of
   last month, as an amount and a percentage (green when spending is lower).
2. **6-month chart**: the last 5 full months plus this month so far, with a line at the
   5-month average.
3. **Top 3 category changes**: the categories whose spending changed the most compared
   with last month.
4. **End-of-month projection**: expected spending for the month at the current pace,
   compared with last month and the monthly budget. Hidden for the first 5 days of the
   month ("Too early to project").

### 4.7 Accounts (Live)

#### The account list

- Opened from the Total Balance card on the dashboard (§2.1).
- Active accounts are sorted by name. Each row shows the name, the currency code and the
  current balance in the account's currency.
- The current balance is the synced balance plus the changes that haven't synced yet. It is
  the same value the dashboard adds into net worth.
- A row that hasn't synced, or that failed to sync, shows the same marker as a transaction row.
- Archived accounts are in a collapsed "Archived (N)" section. The section is hidden when there
  are none.
- "+" opens the sheet to add an account. Tapping a row opens the sheet to edit it.
- With no accounts, the screen says "No accounts yet" and shows an "Add Account" button.

#### The account sheet

- Fields: name, currency, starting balance and description. When editing, it also shows the
  current balance as read-only text. The user cannot set the current balance directly.
- The name is required. Spaces at the start and end are removed.
- The currency list holds the codes of the synced exchange rates plus the user's base currency.
  A new account starts with the base currency.
- The currency cannot change when the account has transactions. The sheet then says why.
- The starting balance must be 0 or more. An amount in VND is kept to whole numbers.
- Changing the starting balance changes the current balance by the same difference.
- If the device does not know the starting balance yet, the field is disabled until the next
  sync ("Sync to edit the starting balance.").
- Save is available when the name is set and, when editing, at least one field changed. An edit
  sends only the changed fields.
- **Archive** asks for confirmation, saves at once and closes the sheet. An archived account
  leaves net worth and the account pickers. Its transactions stay in the history. If recurring
  transactions still use the account, the confirmation says how many.
- **Restore** makes an archived account active again. It saves at once and closes the sheet.
- **Delete** is shown only when the account has no transactions and no recurring transactions
  on the device. It asks for confirmation first.
- If the server refuses a delete (409, because of transactions made on another device), the
  change shows in failed changes. "Discard" there brings the account back from its server copy.

### 4.8 Categories (Live)

#### The category list

- Opened from the profile menu on the dashboard ("Categories", above "Log out").
- A segmented control picks Expense or Income. It starts on Expense.
- Top-level categories are sorted by name. Each is followed by its subcategories, sorted by
  name and indented. Each row shows an icon and the name. Default categories show "Default".
- The two default transfer categories are never listed.
- A row that hasn't synced, or that failed to sync, shows the same marker as a transaction row.
- Hidden categories are in a "Hidden" section. A visible subcategory of a hidden parent stays
  under its parent, and the parent row shows in grey.
- "+" opens the sheet to add a category of the selected type. Tapping a row opens the sheet to
  edit it.

#### The category sheet

- A default category shows its name as read-only text and the Active switch. It cannot be
  deleted.
- An own category has a name, a type (Expense or Income), a parent and the Active switch.
- The name is required. Spaces at the start and end are removed.
- The parent is "None" or a top-level category of the same type. It cannot be itself.
- The type cannot change when the category is in use or has subcategories. The parent cannot
  change when the category has subcategories. The sheet says why.
- Active off adds the category to the hidden list of the user settings. Hidden categories stay
  in lists, rows and dashboard figures, but the transaction form does not offer them, nor
  subcategories of a hidden parent. A transaction being edited keeps its own hidden category.
- If the device has no settings yet, the Active switch is disabled until the next sync.
- Save is available when the form is valid and, when editing, something changed. An edit sends
  only the changed fields.
- **Delete** is shown only when no transaction, recurring transaction, budget or subcategory
  uses the category on the device. It asks for confirmation. Otherwise the sheet says to hide
  the category instead.
- If the server refuses a delete (409), the change shows in failed changes.

### 4.9 Settings (Live)

- Opened from the profile menu on the dashboard ("Settings", below "Categories").
- **Base currency**: the currency of the dashboard totals. The choices are the currencies of
  the known exchange rates, USD and the current base currency.
- **Default account**: "Last used" (the default) or one of the active accounts. "Last used"
  means no default account is stored.
- **First day of week**: "Phone" (the day set on the phone, shown in the row) or one of the
  seven days, starting from the phone's first day. The choice sets the first column of every
  calendar in the app, such as the date picker of the transaction sheet. It is kept on the
  server with the other settings, so it applies on every device.
- Each change is saved at once. A change to the value already stored sends nothing.
- If the device has no settings yet, the rows are disabled and the screen says "Settings are
  available after the first sync."
- There is no language setting, no report setting and no profile editing.

### 4.10 Budgets (Live)

- Opened from the profile menu on the dashboard ("Budgets", between "Categories" and
  "Settings") or by tapping the Budget Left tile.
- The list has the sections Overall, Monthly, Yearly, Custom and Ended. A row shows the name
  ("Overall" or the category), a progress bar, "X left of Y", then "≈ amount/day · N days
  left", "Over budget by X" or "Nothing left", and the end date. A budget that is waiting
  for its next period shows "New period soon". An ended budget shows "Ended" with its date.
- **Add** (+): choose what the budget applies to (Overall or an expense category), the period
  (Monthly, Yearly or Custom) and the amount in the base currency. A custom budget also has
  an end date that is today or later. Monthly and yearly budgets have a Repeat switch: when
  on, a new period starts when the current one ends. Roll over unspent money is available
  only when Repeat is on. A custom budget does not repeat.
- A budget cannot be added twice for the same category and period.
- **Edit**: the amount, Repeat and Roll over can change. The target and the period cannot.
- **Ended**: a budget that has passed its end date and does not repeat. Its fields are
  disabled and it can only be deleted.
- **Delete** removes the budget and all its periods after a confirmation.

### 4.11 Recurring transactions (Live)

- **Repeat row**: the add-transaction form has a Repeat row under "More details" for expenses and
  incomes (not transfers). Choose Never, Daily, Weekly, Monthly or Yearly. A repeating
  transaction can have an end date that is not before its next due date. The transaction is saved
  as the first entry and as a template that creates the next entries. An existing transaction
  cannot be made to repeat.
- **Recurring screen**: opened from the profile menu on the dashboard ("Recurring", after
  "Budgets"). The list has the sections Active and Ended. A row shows the description, the signed
  amount, the frequency and "Next: date". A paused template shows "Paused". A template that has
  passed its end date shows "Ended" with its date. Paused and ended templates are in the Ended
  section.
- **Edit**: the amount, description, category, account, frequency and end date can change. The
  start date is read-only. A change applies to future entries only; entries that exist stay as
  they are. Pause stops new entries. Resume moves the next due date forward: to the first
  occurrence on or after the later of today and the current next due date. Resume is not
  available when that date is after the end date. A new end date must not be before the next due
  date. Delete removes the template after a confirmation; entries that exist stay in the
  transaction list.
- **Entries**: an entry created by a template shows a repeat icon in the transaction list and uses
  the description of the template. When a template is created, "today" is the local calendar day
  (sent as 12:00 UTC of that day). The resume rule, the server job and the budget figures use the
  UTC calendar date as "today" and compare UTC calendar dates. The server creates
  due entries at startup and every hour; the app then receives them with the next sync. There is
  no back-fill of entries missed before a template started.
- **Budgets**: an active template that is still due in the current budget period reduces the
  per-day figure only; the amount left does not change. The budget row shows "amount recurring
  still due". When the amount still due is equal to or more than the amount left, the row shows
  "All of it is needed for recurring payments".

---

## 5. Roadmap

| Order | Feature | Status |
|---|---|---|
| 1 | Sign up, log in, dashboard backed by the real server | Live |
| 2 | Staying signed in (automatic session renewal) | Live |
| 3 | Offline-first storage and sync, sync banner, failed-change handling | Live |
| 4 | Spending card | Live |
| 5 | Transaction screens (add, edit, delete, transfer, view all) | Live |
| 6 | Accounts, categories, settings, budgets and recurring transactions live | Live |

### Not in scope for now

Forgot password, notifications, background sync while the app is closed, merging edits field
by field, switching between several signed-in accounts, iPad/Mac versions, and languages other
than English.

---

## 6. Platform

- iPhone, iOS 26 or later.
- English only (all wording is ready to be translated).
- Needs a GerFin account on the GerFin server.
