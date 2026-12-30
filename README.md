# Ayyora – Medical Billing

Multi-store medical billing app built with Flutter (Windows desktop and Android
phones/tablets). The app talks to a small REST API hosted on **Netlify
Functions**, which stores data in a **Prisma Postgres** database (any managed
Postgres works). The database URL lives only in Netlify environment variables,
never in the app.

Every medical store registers its own account (Medical Name, User Name, Phone,
Gmail ID, Shop License Number and Password). The Gmail ID is verified with a
6-digit OTP emailed automatically during registration. On verification the
store receives its own **indexing code** (for example `AYY-7K2M9Q`) and starts
with a clean, private set of tablets, customers, bill layouts and bills.

## Architecture

```
Flutter app (phone / tablet / desktop)  ->  https://<your-site>.netlify.app/api  ->  Prisma Postgres
   lib/data/app_repository.dart              netlify/functions/api.js
   lib/data/session_store.dart               auth + OTP email + store-scoped billing
```

- **Multiple stores / multiple users**: each store is a row in `stores` with a
  unique `store_code` (its indexing code). Every product, customer, bill
  template, invoice and invoice item carries that `store_code`.
- **Tablet / phone isolation**: data requests send
  `Authorization: Bearer <session token>`. The API looks up the session, gets
  the store's `store_code` from the database and filters every read and write
  by it. A tablet logged into Store A can never list, edit or bill Store B's
  data, even if it guesses row ids.
- **Many devices per store**: several tablets/phones can log into the same
  store at the same time. Each login creates its own session; logging out one
  device does not log out the others.
- **Same tablet name in different stores** is allowed; names are unique only
  inside one store. Invoice numbers (`INV-<year>-0001`, ...) are also numbered
  independently per store.

## Login, registration and Gmail OTP

| Screen | What it does |
| --- | --- |
| **Login** | Medical Name + Password (with show/hide), Remember Me, Forgot Password? and New User / Register. Remember Me saves only an opaque session token on the device for 90 days; without it the session lasts 24 hours and is kept in memory only. |
| **New User Registration** | Medical Name*, User Name*, Phone Number*, Gmail ID*, Shop License Number*, Password*, Re-enter Password*. **Send OTP to Gmail** creates the store (unverified) and emails a 6-digit OTP automatically. |
| **Verify Email OTP** | Six digit boxes, `OTP expires in 05:00` countdown, **Verify & Save**, **Resend OTP** and the target Gmail ID. A code is valid for 5 minutes, can be resent after 30 seconds and allows 5 attempts. Verifying marks the Gmail ID as verified, creates the store's default bill layout and logs the store in. |
| **Forgot Password** | Enter the registered Gmail ID to receive a reset OTP, verify it, then set a new password. All old sessions of that store are revoked. |

- Logging in with an account whose Gmail is not verified yet returns
  `EMAIL_NOT_VERIFIED` and the app opens the Verify Email OTP screen directly
  for that email.
- An unverified registration (e.g. user closed the app before entering the
  OTP) can simply register again with the same Medical Name / Gmail ID; the
  pending row and its old OTP are replaced.
- Verified Medical Names and Gmail IDs are unique (case-insensitive).
- Passwords are hashed with `scrypt`, OTPs and session tokens are stored as
  hashes, never in plain text.

## Screens (left sidebar / drawer / icon rail)

The shell shows **Ayyora** with the logged-in store's medical name. The store
card (sidebar and drawer) shows the medical name, `Store Code: AYY-XXXXXX` and
a logout button; the tablet icon rail shows the code under the logo and a
logout button at the bottom.

| Screen | What it does |
| --- | --- |
| **Dashboard** | Total tablets in stock, today's sales, total earnings and total customers, plus a range-switchable sales chart, category donut, quick actions and recent bills (reprint or edit a bill). |
| **New Bill** | Type a saved customer's mobile number to auto-fill the name and layout, search a tablet by name or code, set quantity and morning/evening/night dosage, apply a discount and save/print. Stock is reduced when the bill is saved. New customers are saved once with their number. |
| **Invoices** | Search recent bills by invoice number, customer or phone, then open the bill actions to edit or reprint. |
| **Customers** | Search customers, then add/edit/delete with phone, address and their default bill layout. |
| **Stock / Tablets** | Search tablets by name or code, add/edit/delete stock (including HSN/SAC and GST %), and filter by All, Low Stock or Near Expiry. The list is paginated with five tablets per page. |
| **Inward** | Download the Excel template, upload a filled file to bulk add stock with a preview and import result, and search the current stock list. |
| **Customised Bill** | Create, edit and delete bill layouts: shop name, address, phone, GSTIN, footer note, terms and thank-you message. Choose the layout while billing. |

### Stock and dashboard rules

- Low stock means stock `<= 10`; near expiry means expiry within `90` days
  (inclusive). Month-only expiry values are treated as the last day of that
  month.
- On the Dashboard, category sales come from invoice items when available.
  Otherwise the category donut falls back to stock value, then to product
  counts when stock has no value.
- Dates are grouped into `7 Days` (daily), `30 Days` (3-day buckets) and
  `3 Months` (weekly buckets) for the sales charts.

## Database and API

The Netlify function (`netlify/functions/api.js`) connects to Postgres
(currently Prisma Postgres) using `DATABASE_URL`. On the first API call it
creates any missing tables and indexes:

Auth tables:

1. `stores` – medical store accounts + unique indexing code `store_code`
   (`AYY-` + 6 letters/digits), password hash, `email_verified`.
2. `email_otps` – hashed 6-digit OTPs per store and purpose (`register` /
   `reset`) with attempts, expiry and consumed time.
3. `store_sessions` – hashed Bearer session tokens per store, with expiry and
   Remember Me flag.
4. `password_resets` – hashed single-use reset tokens created after a reset
   OTP is verified (valid 15 minutes).

Billing tables (each row has `store_code`):

5. `bill_templates` – customised bill layouts (one default created per store)
6. `customers` – customer details + default layout (indexed per store on phone
   and name)
7. `products` – tablets with code, batch, HSN, GST %, price, stock, expiry
   (unique `(store_code, lower(name))`, indexed on
   `(store_code, lower(code))`)
8. `invoices` – bill header (number, customer, subtotal, discount, total);
   unique `(store_code, invoice_no)`, indexed per store
9. `invoice_items` – tablets on each bill with morning/evening/night dosage

Saving a bill runs in a Postgres transaction: it inserts the invoice and items,
then decreases `products.stock` for each tablet. Editing a bill puts the old
quantities back to stock, then re-applies the new items in the same
transaction. Invoice numbering takes a per-store advisory lock and picks the
next number for the current year. An inward upload adds to the existing stock
(or creates a new tablet row) inside the calling store.

### Upgrading from the single-store version

The schema migration runs automatically on the first request after deploying
the new API (or starting the local API):

- Old global indexes/constraints are dropped and replaced with per-store ones
  (`products_name_lower_idx`, `products_code_lower_idx`, `customers_*`,
  `invoices_*`, `invoices_invoice_no_key`).
- **Old single-store rows are deleted**: rows created before multi-store
  support have no `store_code` (`products` 30, `customers` 5, `invoices` 11 and
  their `invoice_items` / `bill_templates` from the old version). They are
  removed once by the migration, so every store starts with fresh data entered
  under its own indexing code. This cannot be undone.

### API routes (under `/api`)

Public auth routes:

| Method | Route | Purpose |
| --- | --- | --- |
| GET | `/health` | Health check + schema bootstrap (`mail` shows `smtp`, `resend`, `dev` or `not-configured`) |
| POST | `/auth/register` | Create store + email registration OTP. Body: `medical_name`, `user_name`, `phone`, `email`, `license_number`, `password` |
| POST | `/auth/login` | Login. Body: `medical_name`, `password`, `remember_me`. Unverified accounts get `403 EMAIL_NOT_VERIFIED` with `email` and `otp_expires_in_seconds` |
| POST | `/auth/verify-otp` | Verify registration OTP (`purpose: "register"` → returns session + store) or reset OTP (`purpose: "reset"` → returns short-lived `reset_token`) |
| POST | `/auth/resend-otp` | Send a new OTP. Body: `email`, `purpose` (`register` / `reset`) |
| POST | `/auth/forgot-password` | Email a reset OTP to a verified account |
| POST | `/auth/reset-password` | Set a new password. Body: `email`, `reset_token`, `password` |
| POST | `/auth/logout` | Revoke the current session token |
| GET | `/auth/me` | Store profile for the Bearer token (also used to restore Remember Me on startup) |

Store routes – all need `Authorization: Bearer <token>` and only touch the
token's store:

| Method | Route | Purpose |
| --- | --- | --- |
| GET | `/products?search=` | List/search tablets by name or code |
| POST | `/products` | Add a tablet (duplicate names are rejected inside the store). Body includes `name`, `code`, `batch`, `hsn`, `gst`, `price`, `stock`, `expiry` |
| PUT/DELETE | `/products/:id` | Edit or delete a tablet |
| GET/POST | `/customers` | List or add customers |
| GET | `/customers/by-phone?phone=` | Look up a customer + default layout |
| PUT/DELETE | `/customers/:id` | Edit or delete a customer |
| GET/POST | `/templates` | List or add bill layouts |
| PUT/DELETE | `/templates/:id` | Edit or delete a bill layout |
| GET | `/invoices/recent?limit=` | Recent bills (default 25, max 200) |
| GET | `/invoices/:id` | Bill header and items |
| POST/PUT | `/invoices`, `/invoices/:id` | Create / edit a bill (stock in one transaction) |
| GET | `/stats` | Store totals (tablets, today's sales/bills, total earnings/bills) |
| GET | `/stats/categories` | Category sales totals from invoice items |
| POST | `/inward/import` | Bulk stock import (adds stock or creates tablets) |

Auth errors: `400 INVALID_INPUT` / `INVALID_PASSWORD` / `INVALID_OTP` /
`OTP_INVALID` / `OTP_EXPIRED` / `RESET_EXPIRED`, `401 INVALID_CREDENTIALS` /
`UNAUTHORIZED`, `403 EMAIL_NOT_VERIFIED`, `404 STORE_NOT_FOUND`, `409
MEDICAL_NAME_TAKEN` / `EMAIL_TAKEN` / `ALREADY_VERIFIED`, `429 OTP_COOLDOWN` /
`OTP_LOCKED`, `503 EMAIL_NOT_CONFIGURED`.

## Gmail OTP email setup

The API sends OTP emails through Gmail SMTP with a Google **App Password**
(normal Gmail passwords are not accepted for SMTP).

1. Use the Gmail account that should send the OTPs (e.g.
   `ayyora.billing@gmail.com`).
2. Turn on **2-Step Verification** in the Google Account
   (Security → 2-Step Verification).
3. Open **Security → App passwords**, create a password for "Ayyora" and copy
   the 16-character value.
4. Set these environment variables on the server (Netlify → Site configuration
   → Environment variables, or `.env` for local testing):

| Variable | Meaning |
| --- | --- |
| `DATABASE_URL` | Postgres connection URI (`postgres://USER:PASSWORD@db.prisma.io:5432/postgres?sslmode=require`) |
| `GMAIL_USER` | Gmail address used to log in to SMTP |
| `GMAIL_APP_PASSWORD` | 16-character Google App Password |
| `MAIL_FROM` | Optional sender, e.g. `Ayyora Medical Billing <you@gmail.com>` (defaults to `GMAIL_USER`) |
| `SMTP_HOST` / `SMTP_PORT` / `SMTP_USER` / `SMTP_PASS` | Optional SMTP override (defaults to `smtp.gmail.com:465`, SSL) |
| `RESEND_API_KEY` | Optional fallback: if set (and Gmail SMTP is not configured), OTP emails are sent through Resend (https://resend.com) instead |
| `OTP_DEV_MODE` | **Local testing only.** `true` skips sending email, logs the OTP on the server and returns it as `dev_code` in the API response (the app shows it in an amber local-dev banner). Never set this on the live site. |

If no mail transport is configured, registration/forgot-password return
`503 EMAIL_NOT_CONFIGURED` and the app shows a clear message. `GET /api/health`
reports the active mode and real database name, e.g.
`{"ok":true,"database":"postgres","mail":"smtp"}`.

## Deploy the API to Netlify (one time)

The function lives in `netlify/functions/api.js`; `netlify.toml` publishes
`public/` and rewrites `/api/*` to the function. `package.json` lists the `pg`
and `nodemailer` dependencies that Netlify installs automatically.

Option A – Netlify CLI (no Git needed):

```bash
npm i -g netlify-cli
netlify login
netlify init          # create a new site (or link an existing one)
netlify env:set DATABASE_URL "postgres://<USER>:<PASSWORD>@db.prisma.io:5432/postgres?sslmode=require"
netlify env:set GMAIL_USER "ayyora.billing@gmail.com"
netlify env:set GMAIL_APP_PASSWORD "xxxxxxxxxxxxxxxx"
netlify deploy --build --prod
```

Option B – Netlify dashboard: create a site, connect this folder as a Git repo,
then add `DATABASE_URL`, `GMAIL_USER` and `GMAIL_APP_PASSWORD` under **Site
configuration → Environment variables** and deploy.

After deploying, check `https://<your-site>.netlify.app/api/health` in a
browser. It should return `{"ok":true,"database":"postgres","mail":"smtp"}`.
Then open the app, tap **New User / Register**, register with a real Gmail ID
and confirm the OTP email arrives.

### Local API testing

`node scripts/local-api.js` serves the same handler on
`http://127.0.0.1:8899/api` and loads `.env`. For local testing `.env` can set
`OTP_DEV_MODE=true` (already set) so you do not need a Gmail App Password: the
OTP is printed in the server log and shown in the app's dev banner. Remove or
set `OTP_DEV_MODE=false` locally once `GMAIL_USER` / `GMAIL_APP_PASSWORD` are
filled in `.env`.

## Run the app

Point the app at your API with `API_BASE_URL` (or edit the default in
`lib/config/api_config.dart`):

```bash
flutter pub get
flutter run -d windows --dart-define=API_BASE_URL=https://<your-site>.netlify.app/api
# local API:
flutter run -d windows --dart-define=API_BASE_URL=http://127.0.0.1:8899/api
```

Build a release desktop app:

```bash
flutter build windows --dart-define=API_BASE_URL=https://<your-site>.netlify.app/api
```

## Publish an app release (GitHub Releases)

Releases are published from the public GitHub repository
[`haarish363/ayyora-medical-billing`](https://github.com/haarish363/ayyora-medical-billing).
Pushing a version tag runs `.github/workflows/release.yml`, which:

1. runs `flutter test` (must pass),
2. builds the Android release APK and the Windows x64 release app, and
3. creates a GitHub Release named after the tag with two files attached:
   - `Ayyora-<tag>-android.apk`
   - `Ayyora-<tag>-windows-x64.zip` (extract and run `medic_billing.exe`)

To publish a new version:

```bash
# 1. Set the version in pubspec.yaml, e.g. version: 2.0.1+2 (2.0.1 = version, 2 = build number)
# 2. Commit the change, then tag the same version with a "v" prefix and push:
git add pubspec.yaml
git commit -m "Release v2.0.1"
git tag v2.0.1
git push origin main v2.0.1
```

The tag **must** match the `version:` in `pubspec.yaml` (the part before `+`);
the workflow fails early if they differ. Progress is visible under the
repository's **Actions** tab, and the finished release appears under
**Releases**. To re-run a failed release after fixing the problem, delete and
re-push the tag:

```bash
git tag -d v2.0.1
git push origin :refs/tags/v2.0.1
git tag v2.0.1
git push origin v2.0.1
```

Notes:

- Builds use the production API `https://medic-billing-api.netlify.app/api`
  (set by `API_BASE_URL` in the workflow).
- The repository is public, so anyone can download the release files without
  a GitHub login. Do not commit `.env` or other secrets (it is gitignored);
  the API keys live only in Netlify environment variables.
- The Android release APK is currently signed with the debug key
  (`android/app/build.gradle.kts`). That is fine for installing directly on
  phones/tablets; configure a release keystore before publishing to Google
  Play.

## Tests

```bash
flutter test
```

- `test/responsive_test.dart` – existing shell, billing, stock, inward and
  dialog tests (44 tests).
- `test/auth_test.dart` – login validation/password toggle, Remember Me vs
  memory-only login, unverified login → OTP, registration → OTP → resend →
  verify → dashboard, saved session restore/expiry, 401 logout, forgot-password
  reset, phone drawer/tablet rail store card + logout, and 360px/desktop layout
  checks (14 tests, using a mocked HTTP client and mock shared preferences).

## App icon

The launcher, taskbar and web icons are all generated from the logo in
`assets/icon/app_icon_source.png`:

- Windows: `windows/runner/resources/app_icon.ico` (16–256 px, embedded in the
  executable via `windows/runner/Runner.rc`).
- Android: legacy `mipmap-*/ic_launcher.png` tiles plus an adaptive icon
  (`mipmap-anydpi-v26/ic_launcher.xml` with `mipmap-*/ic_launcher_foreground.png`
  on a `#000000` background) for Android 8+.
- In-app brand logo: `assets/images/app_icon.png` (used by `BrandLogo`).
- Netlify landing page: `public/favicon.ico`, `public/favicon.png` and
  `public/apple-touch-icon.png`.

After replacing the source logo, regenerate every asset with Python (Pillow and
numpy required):

```bash
python scripts/generate_app_icons.py
```

## Thermal printing

Receipts are generated as PDF with a fixed **1 inch (72 pt) page width** and
printed with the system print dialog. This works with 1-inch thermal printers
installed in Windows. Select the thermal printer in the dialog, or set it as the
Windows default printer. The bill contains the shop name and address, bill
number, date, customer, and an item table with S.No, tablet, quantity,
morning-evening-night dosage (M-E-N), amount and total. Narrow paper wraps long
tablet names across lines.

## Inward Excel format

The downloaded template has one sheet with these columns:

| Medicine Name | Tablet Code | Batch No | HSN | Expiry (MM/YY) | Qty | Free | GST % | Price (MRP) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |

- `Medicine Name` and `Qty` are required; the other columns are optional.
- `HSN` is saved on the tablet as text (the template text-formats the column so
  codes like `0401` keep leading zeros).
- `Expiry` accepts supplier invoice style `MM/YY` (e.g. `05/28` = May 2028),
  `MM/YYYY`, `YYYY-MM-DD`, `DD/MM/YYYY` and real Excel dates. The template
  text-formats the expiry column so Excel does not turn `05/28` into a date
  with the current year.
- `Free` units are added to stock along with `Qty` (`Qty + Free`).
- `GST %` is saved on the tablet (0 to 100, e.g. `5` or `12`). It is stored
  for reference; bill totals are not changed by GST. A blank cell keeps the
  existing GST % for an existing tablet.
- `Price (MRP)` is the selling price per unit; `0` keeps the current price.
- Old template headers (`Tablet Name`, `Batch`, `Price`, `Quantity`,
  `Expiry (YYYY-MM-DD)`) still work.
- Supplier invoice layout also uploads directly: `S.No`,
  `Description & Packing` / `Medicine Name`, `HSN/SAC`, `Batch No`, `Exp`,
  `Qty`, `Free`, `Rate`, `PD %`, `MRP`, `GST %`, `Total`, `Amount`. When both
  `Rate` (purchase rate) and `MRP` (selling price) are present, `MRP` is used
  as the selling price, then `Price`, then `Rate`. `HSN` and `GST %` are saved
  on the tablet; `S.No`, `Amount` and other invoice-only columns are ignored.
- Rows are matched by code first (when given), otherwise by name,
  case-insensitively: stock is increased and code/price/batch/HSN/GST %/expiry
  are updated when the sheet has a value.
- Invalid rows are listed in the preview and skipped; valid rows still import.
