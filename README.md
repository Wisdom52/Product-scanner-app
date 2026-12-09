# StockPulse — Product Scanner & Retail Management App

An offline-first Android mobile application built with **Flutter**, **Dart**, **SQLite (sqflite)**, and **`mobile_scanner`** for two distinct user roles: **Administrators** who manage the master FMCG product catalog, and **Shop Owners / Merchants** who run their shop inventory, POS cashier, sales tracking, expense management, customer credit/debts, and financial analytics — all referencing the central SQLite database without filling in product details manually.

Styled with the **StockPulse Design System** (Deep Emerald `#0F766E`, Mint Accent `#14B8A6`, and Slate Charcoal `#0F172A`) for fast, high-contrast, sunlight-legible retail operations.

---

## 🧭 Dual-Role Architecture

| Role | Access | Key Capability |
|---|---|---|
| **Administrator** (web app) | Master Catalog + All Shops | Scan & register new barcodes; manage FMCG catalog; oversee registered shops; CSV/JSON bulk import; data backup & export |
| **Shop Owner / Merchant** (mobile app) | Their Shop Workspace | Scanner references SQLite catalog only; set custom shop prices, offers & discounts; run POS cashier; manage expenses & customer debts; inspect profit analytics |

The two roles ship as **separate apps** built from the same codebase:
- **Administrator** — a **web app** (`lib/main_admin.dart`, code under `lib/admin/`) with Supabase email/password login. It is not reachable from the mobile app.
- **Shop Owner** — the **mobile app** (`lib/main.dart`). Owners register a Duka and log in with their **phone number and password**, checked by the Supabase database (passwords are stored only as bcrypt hashes). After the first login the shop also opens offline. It contains no admin screens or admin login.

> 🌐 **Online + offline, connected through Supabase.**
> - Each shop keeps the products it uses in **SQLite on the phone**, so daily scanning works with no internet.
> - When a scanned barcode isn't in the shop's SQLite, the shop taps **Check Online Database**. The app pulls the product from the admin's **master catalog in Supabase** and saves it to SQLite for future offline scans.
> - If the product isn't online either, the shop fills in the form and **sends it to the admin**. With no connection, the request is saved on the phone and sent automatically when the shop is back online.
> - The admin sees new requests **in real time** in the web portal (inbox button on the dashboard), corrects the details if needed, and **approves** them into the master catalog or **rejects** them.

> **Core Shop Rule**: Shop owners never need to type in master product details (name, brand, category, unit size). Their barcode scanner automatically references the central SQLite master catalog. If a barcode is unlisted, they are guided to request catalog registration from the Administrator.

---

## 🟢 Shop Owner / Merchant Workspace

The Shop Owner interface is structured around 4 dedicated operational tabs:

```
[Overview] ──── [Cashier] ──── [Inventory] ──── [Analytics]
```

### 1. Overview Dashboard (`ShopDashboardScreen`)
- **Key Financial Metrics**: Today's Sales Revenue, Today's Profit, Completed Orders, and Total Stock Units.
- **Low Stock Warnings**: Interactive alert panel highlighting items at or below alert thresholds with direct one-tap navigation to restock in Inventory.
- **Quick Links**: One-tap shortcuts to open Cashier, jump to Inventory, or view Sales Analytics.
- **Recent Transactions Feed**: Live stream of the latest completed sales orders.

### 2. Cashier POS Register (`ShopPosScreen`)
- **Product Name Search**: Cashiers can search stocked items by name to add directly to the cart.
- **Persistent Floating Barcode Scanner Modal**: A camera popup that occupies the top viewport area while keeping the cart visible below. Remains persistent for rapid, continuous scanning across multiple products.
- **Interactive Cart**:
  - Quantity increment / decrement steppers.
  - Subtotal calculation per item (applies active offer/discount price automatically).
  - Individual item delete option to remove items from the current cart.
- **Checkout Modal**:
  - Payment tenders: **Cash**, **M-Pesa**, and **Card**.
  - **Credit / Debt Option**: Record sale on credit with customer name, phone, and optional due date — creates a tracked `CustomerDebt` entry.
  - Cash mode: Real-time change calculator with quick tender denomination shortcuts.
  - Deep Emerald **"Confirm Sale & Deduct Stock"** button.
- **Atomic POS Transactions**: Single atomic SQLite transaction records the sale header, line items, and deducts the inventory stock simultaneously.
- **Digital Receipt (`ReceiptDialog`)**: Thermal-styled digital receipt generated instantly on checkout, shareable via Android share sheet.

### 3. Shop Inventory Manager (`ShopInventoryScreen`)
- **Real-Time Stock Audit**: Complete list of all products stocked in the shop with live inventory levels and status indicators (`In Stock`, `Low Stock`, `Out of Stock`).
- **Category & Status Filtering**: Quick filter chips by category (Dairy, Beverages, Pantry, etc.) and stock status.
- **Search Bar**: Deep Emerald focused search bar with instant query filtering.
- **Quick Restock Steppers**: Inline `+1`, `+5`, and `+10` restock buttons directly on each product card.
- **Floating "Scan to Restock" Button**: Opens the barcode scanner modal to scan barcodes directly into the shop inventory.
- **Offers & Discounts System**:
  - Set a **discount price** alongside the regular selling price.
  - Toggle offer **active/inactive** with an optional label (e.g., "Weekend Special", "Buy 2 Get 1").
  - Automatic calculation of discount percentage and amount saved.
  - Active offers are reflected in POS checkout at the effective (discounted) price.
- **Product Card Action Menu (`⋮`)**:
  - **Edit Price**: Adjust selling price, cost/buy price, and offer/discount settings.
  - **Edit Restock Quantity**: Adaptable scrollable dialog with `+ Add Restock` and `Set Total Stock` modes, custom numeric input, projected stock preview, and keyboard overflow prevention.
  - **Remove from Shop**: Remove product from shop inventory without deleting master catalog data.
- **Inventory CSV Export**: Generate and share CSV inventory reports.
- **Store Items (own codes)** for loose and unbranded goods: sugar or beans weighed out from a sack, flour, cooking oil, farm produce (`StoreItemsSheet`, the barcode icon in the Inventory header):
  - Each item gets an automatically **generated 13-digit code** in the GS1 in-store range (starts with `20`, valid check digit). Manufacturers never use this range, so it can't clash with a real barcode. The code is for **tracking**: no labels are printed and the items are not scanned.
  - Choose the **selling unit** (1 kg, ½ kg, ¼ kg, 1 litre, gorogoro, piece, bunch… or your own). Stock is counted in that unit: a 50 kg sack sold per ½ kg is 100 units.
  - At the till the cashier adds the item to the cart from **Browse Stock**. Stock, low-stock alerts, offers, sales and analytics then work as for catalog products. A "Store Items" filter lists them in Inventory.
  - **Edit** name, unit, brand and category (the code never changes, so the item's sales history stays together). **Delete** removes the item and its stock; past sales stay in the history.
  - Branches share the main shop's codes. Store items stay on the phone: they are never sent to the online catalog, product requests or market insights.

### 4. Sales Reports & Profit Analytics (`ShopSalesHistoryScreen`)
- **Time Period Filter**: Quick filter bar for **Today**, **Week**, **Month**, and **Custom** (calendar date range picker).
- **Realized Net Profit Hero Card**:
  - Deep Emerald / Teal gradient container.
  - Realized Net Profit figure after deducting Cost of Goods Sold (COGS).
  - Mint margin percentage badge (e.g., `24.6% Margin`).
  - Net Trajectory comparison (`+KSh ... vs previous period`).
  - Custom-painted micro sparkline curve showing trendline performance.
- **Gross Sales vs COGS Split Cards**:
  - **Gross Sales**: Total gross revenue with POS indicator and period trend.
  - **COGS (Stock Cost)**: Total replacement cost of goods sold.
- **Payment Methods Breakdown**:
  - Status indicator (`100% Reconciled`).
  - Proportional multi-segment bar visualizer showing **M-Pesa** (Emerald), **Cash** (Slate), and **Card** (Blue) distribution.
  - Channel legend chips showing exact percentages and amounts per tender.
- **Product Velocity Insights**:
  - **#1 Best Seller**: Star badge, units moved, revenue generated, and realized net profit.
  - **#2 Runner-Up**: Volume moved, revenue, and profit.
  - **Dead Stock Alert**: Warning card identifying dormant items with zero sales, showing capital idle on shelf, with direct action buttons (`Bundle Discount` and `Review Stock`).
- **Recent Sales Log Stream**:
  - Tender filter chips: `All Tenders`, `M-Pesa Only`, `Cash Only`, `Card Only`.
  - Transaction cards showing receipt number, payment badge, date & time, units count, cashier attribution, and profit.
  - **Reprint Button**: Instant one-tap inspection and sharing of digital receipts.
- **Shop Expenses Manager** (accessible from Analytics header):
  - Record operating expenses with title, amount, category, payment method, date, and notes.
  - Predefined expense categories: Rent, Utilities, Staff Wages, Transport, Packaging, Repairs, License & Permits, Marketing, Stock Losses, and Other.
  - View, filter, and delete expenses.
  - Total expenses summary per period.
- **Customer Debts & Credit Tracking** (`ShopCustomerDebtsSheet`):
  - View all outstanding customer credits/debts linked to POS sales.
  - Record partial or full debt payments with reconciliation tracking.
  - Status tracking: `Unpaid`, `Partially Paid`, `Reconciled`.
  - Customer contact info (name, phone) for follow-ups.
- **WhatsApp Summary Sharing**: Quick action button to share the financial summary via WhatsApp or messaging.
- **CSV Sales Export**: Full sales transaction log export to CSV.

---

## 🔴 Administrator Workspace

A standalone **web app** (`lib/main_admin.dart`), fully separated from the shop mobile app. Administrators sign in with a **Supabase Auth** email and password. Only accounts listed in the `admins` table can enter. The master catalog is read from and written to Supabase.

Four tabs: **Home · Catalog · Shops · Backup**.

### 1. Master Dashboard (`DashboardScreen`)
- Live catalog metrics (products, categories) and recent scan activity.
- Recently added products and recent scan match audit.
- **Product Requests** inbox button with a live badge of pending shop requests.
- Quick action grid: Scan, Catalog, Shops, Backup.

### 2. Central Catalog with built-in Scanner (`ProductsScreen` + `ScanScreen`)
- Complete CRUD operations for all 5-field master FMCG products, stored in Supabase.
- Instant search, category filter pills, and sorting sheet.
- **Scan** button: opens the camera. A barcode already in the catalog opens its details; a new barcode opens the 5-field registration form with the barcode filled in.
- **Add Product** form: tap the scanner icon in the barcode field to fill it with the camera instead of typing. Duplicate barcodes are flagged immediately.
- Manual barcode entry for damaged labels.

### 3. Product Requests (`ProductRequestsScreen`)
- Products shops couldn't find, arriving in real time.
- Correct details, then **approve** (adds to the master catalog) or **reject**.

### 4. Merchant Shops Directory (`AdminShopsScreen`) — read-only
- Lists shops that have signed in to the mobile app: name, owner, phone, location, currency, branch count, registration date, last active, and number of product requests sent.
- **Privacy:** the admin cannot open a shop's workspace. Shops' sales, stock, prices, customers, debts and expenses stay on their phones and are not visible to the admin. The only exception is the opt-in, anonymised totals described under Market Insights.

### Market Insights (`InsightsScreen`): opt-in, anonymised
Aggregated sell-out data for FMCG brands, built only from shops that turned on **Market Insights** in the shop menu (off by default).
- **What a shop sends** (once a week, for the finished Monday–Sunday week, and only while the switch is on): per catalog product, the units sold, sales value, lowest and highest price, units sold on offer, and the number of days it was out of stock or low; plus the week's number of sales and the M-Pesa, cash, card and credit split. The only location sent is the **county**.
- **Never sent:** receipts or single sales, times of day, customers, debts, expenses, cost prices, profit, or the shop's name, phone and exact location.
- **Protections on the server** (`admin_insights`): the raw rows sit in locked tables that no one can read directly. Each figure shown combines **at least 10 shops**, and **no shop makes up more than 40%** of it; anything else is left out. The latest complete week is held back for one week. Turning the switch off deletes everything the shop has sent.
- **Portal page:** filters for county and 4, 8 or 12 weeks; KPIs; top products (units, sales value, distribution, median price and 10th–90th percentile range, share sold on offer, out-of-stock rate); weekly trend; payment mix; brand share by category; most out-of-stock products; and a **CSV export** (recorded in the audit log).

### 5. Data Sync, Export & Batch Import (`ExportScreen` & `ProductImportDialog`)
- **Bulk Product Import**: Ingest external product catalogs from device storage (`.csv`, `.json`, `.txt`) or clipboard.
- **Smart Column Detection**: Automatic mapping for headers across common naming conventions (`Barcode`, `Name`, `Brand`, `Category`, `Unit Size`).
- **Conflict Resolution**: Choose between safe skipping of duplicates or in-place detail updates.
- **Sample Template Generators**: Built-in 1-tap sample CSV and JSON generators for testing.
- **Catalog Exports**: CSV and JSON exports of the master product catalog.
- **Shops Directory Export**: CSV of the directory details above (no shop sales or stock data).

---

## 🗄️ Database Schema (SQLite — v3)

| Table | Purpose | Key Columns |
|---|---|---|
| `products` | Central master catalog (Admin writes; Shops read via JOINs) | `id`, `barcode`, `name`, `brand`, `category`, `unit_size`, `created_at` |
| `scan_history` | Barcode audit log for Admin scanner | `id`, `barcode`, `product_id`, `scanned_at`, `status` |
| `shops` | Merchant shop accounts | `id`, `name`, `owner_name`, `phone`, `location`, `currency`, `is_branch`, `parent_shop_id`, `created_at` |
| `shop_inventory` | Per-shop pricing, stock, and offers | `id`, `shop_id`, `barcode`, `selling_price`, `cost_price`, `stock_quantity`, `low_stock_threshold`, `discount_price`, `is_offer_active`, `offer_label`, `shelf_location`, `updated_at` |
| `sales` | Completed POS transactions | `id`, `shop_id`, `receipt_number`, `total_amount`, `total_cost`, `items_count`, `payment_method`, `created_at` |
| `sale_items` | Line items per sale | `id`, `sale_id`, `barcode`, `product_name`, `unit_size`, `quantity`, `unit_price`, `subtotal` |
| `customer_debts` | Customer credit/debt records | `id`, `shop_id`, `sale_id`, `receipt_number`, `customer_name`, `customer_phone`, `total_amount`, `amount_paid`, `status`, `due_date`, `notes`, `created_at`, `reconciled_at` |
| `debt_payments` | Individual debt payment entries | `id`, `debt_id`, `amount`, `payment_method`, `notes`, `paid_at` |
| `shop_expenses` | Shop operating expenses | `id`, `shop_id`, `title`, `amount`, `category`, `payment_method`, `expense_date`, `notes`, `created_at` |

---

## 🎨 Design System

The application follows the **StockPulse Design System**. Tokens live in `lib/theme/`. Both Admin and Shop portals share a unified visual language:

- **Palette**: Deep Emerald (`#0F766E`), Mint Accent (`#14B8A6`), Slate Charcoal (`#0F172A`), Settlement Green (`#10B981`), Amber Warning (`#F59E0B`), and Error Crimson (`#EF4444`).
- **Typography**: Plus Jakarta Sans for headlines and branding; Inter with tabular numbers (`tnum`) for prices, currencies (KSh), and stock counts.
- **Ergonomics**: 48px minimum touch targets, high contrast ratios for bright outdoor sunlight, and tonal layering.
- **Bottom Navigation**: White backdrop with top hairline border, frosted shadow dock, and center raised scan button in Deep Emerald.

---

## 📂 Project Structure

```
lib/
├── main.dart                                 # Shop mobile app entry (no admin code)
├── main_admin.dart                           # Administrator web app entry
├── admin/                                    # ── Administrator web app only ──
│   ├── admin_root.dart                       # Admin router: Login → MainShell
│   ├── services/
│   │   ├── admin_auth_service.dart           # Admin login (Supabase Auth + admins table)
│   │   ├── catalog_service.dart              # Master catalog & product requests in Supabase
│   │   └── import_service.dart               # External file ingestion (CSV/JSON)
│   └── screens/
│       ├── auth/admin_login_screen.dart      # Administrator email / password login
│       ├── main_shell.dart                   # Admin bottom nav (Home, Catalog, Shops, Backup)
│       ├── dashboard/dashboard_screen.dart   # Admin dashboard & KPI feed
│       ├── scan/                             # Scanner page (opened from Catalog) & product sheets
│       ├── products/                         # Master product management & import dialog
│       ├── requests/product_requests_screen.dart # Live shop requests: approve / reject
│       ├── shops/admin_shops_screen.dart     # Read-only shops directory (privacy-safe)
│       └── export/export_screen.dart         # Catalog export & backup (downloads in browser)
├── config/supabase_config.dart               # Supabase URL / key (from --dart-define)
├── models/
│   ├── product.dart                          # 5-field FMCG master product
│   ├── scan_record.dart                      # Admin scan history record
│   ├── shop.dart                             # Merchant shop account (main + branch)
│   ├── shop_item.dart                        # Shop inventory item with offers & discounts
│   ├── sale.dart                             # POS sale header + line items
│   ├── cart_item.dart                        # Transient POS cart line item
│   ├── customer_debt.dart                    # Customer credit/debt + payment records
│   └── shop_expense.dart                     # Shop operating expense model
├── services/
│   ├── database_helper.dart                  # SQLite — CRUD, batch import, POS, analytics, debts, expenses
│   ├── export_service.dart                   # CSV / JSON export for master catalog & shop data
│   ├── app_mode_service.dart                 # Shop owner session & branch switching
│   ├── remote_catalog_service.dart           # Shop ↔ Supabase: catalog pull, requests, offline queue
│   ├── shop_auth_service.dart                # Shop sign-up / sign-in / sessions (phone + password)
│   ├── shop_directory_service.dart           # Shares a shop's directory details (only) with the admin
│   └── online_lookup_service.dart            # Optional barcode lookup service
├── screens/
│   ├── auth/
│   │   ├── auth_gateway_screen.dart          # Shop landing: Log in / Register a Duka
│   │   ├── shop_login_screen.dart            # Phone number + password login
│   │   ├── shop_register_screen.dart         # Register a Duka (opens the online account)
│   │   └── auth_widgets.dart                 # Shared form fields for the auth screens
│   ├── root_navigation.dart                  # Shop router: Gateway → ShopShell
│   └── shop/
│       ├── shop_shell.dart                   # Shop bottom nav (4 tabs)
│       ├── account/shop_dialogs.dart         # Create/Edit Shop & profile switcher
│       ├── dashboard/shop_dashboard_screen.dart
│       ├── pos/shop_pos_screen.dart          # Cashier register with search & modal scanner
│       ├── inventory/
│       │   ├── shop_inventory_screen.dart    # Inventory audit, price, offers & restock editing
│       │   └── shop_add_stock_sheet.dart     # Barcode catalog reference & stock addition
│       ├── sales/shop_sales_history_screen.dart # Profit analytics, tender breakdown & sales log
│       ├── expenses/shop_expenses_sheet.dart # Shop operating expenses manager
│       ├── debts/shop_customer_debts_sheet.dart # Customer credit/debt tracking & reconciliation
│       ├── scanner/
│       │   └── shop_barcode_scanner_modal.dart # Persistent camera scanner popup
│       └── receipt_dialog.dart               # Thermal digital receipt inspector & sharer
├── theme/
│   ├── app_colors.dart                       # StockPulse palette constants
│   └── app_theme.dart                        # Material 3 theme configurations
└── widgets/                                  # Reusable UI cards, barcode strips, pills, and empty states
```

---

## ☁️ Supabase Setup

1. Create a project at [supabase.com](https://supabase.com) (or self-host with Docker).
2. Open **SQL Editor**, paste the contents of [`supabase/schema.sql`](supabase/schema.sql), and run it. It creates the `products`, `product_requests` and `admins` tables, the security rules (Row Level Security), and the approve function.
3. Create your admin login: **Authentication → Users → Add user** (email + password). Then in the SQL Editor run:
   ```sql
   insert into public.admins (user_id)
   select id from auth.users where email = 'you@example.com';
   ```
4. Copy `supabase.json.example` to `supabase.json` and fill in your values from **Project Settings → API**: the Project URL, and the **publishable** key (or legacy **anon** key). `supabase.json` is git-ignored. Never use the secret / service_role key in the apps.
5. Pass the file to every `flutter run` / `flutter build` with `--dart-define-from-file=supabase.json`.

**Shop logins:** shops sign up and log in with a phone number and password through the `shop_sign_up` / `shop_sign_in` functions in the schema. No SMS provider or Supabase Auth setup is needed for shops. Passwords are bcrypt-hashed (cost 12). Sign-in is rate limited per network and per number, with an account lock that grows longer each time. Owners see and can sign out their devices. Owners who forget their password are helped by support: **Shops → (shop) → Reset login** in the admin portal sets a temporary password, records how the owner's identity was checked, and makes the owner choose a new password at the next login.

**Administrators** must use two-factor authentication. They set up an authenticator app on their first sign-in. Only invited email addresses can create an account.

Codes sent by email can't replace the authenticator app. Supabase's built-in two-factor support only offers authenticator apps and SMS, and admin access in the database (`admin_role()`) requires a verified second factor. Email codes would need a custom verification step, an Edge Function and an email provider. They are also weaker, because whoever controls the inbox can reset the password too.

**Before going live**, work through the checklist in [docs/OPERATIONS.md](docs/OPERATIONS.md). It covers Supabase settings, release signing, hosting headers, backups and incident response. Security reports: see [SECURITY.md](SECURITY.md).

Without `supabase.json`, the shop app can't log in or register. Only "Check Online Database" and sending requests are unavailable; requests are queued until the app is built with Supabase settings.

> **Free tier note:** free Supabase projects pause after about a week without activity. Resume the project from the dashboard, or use a paid plan for production.

---

## 🛠️ Build & Run

### Prerequisites
- Flutter SDK ≥ 3.47 (tested on 3.47.9 stable)
- JDK 17 (needed for the Android build)
- Android SDK API 21+
- Connected Android device or emulator

```bash
# Get dependencies
flutter pub get

# Run static analysis
flutter analyze --no-fatal-infos

# Run unit & widget tests
flutter test

# Run the shop app on a connected device
flutter run --dart-define-from-file=supabase.json

# Build the shop release APK
flutter build apk --release --dart-define-from-file=supabase.json
```

**Release builds** are signed with the key in `android/key.properties` (copy `android/key.properties.example`; never commit it). Without it, the build warns and uses the debug key, which is fine for testing but must never be published. For the Play Store, build an app bundle with `--obfuscate --split-debug-info=build/symbols`, and replace the `com.example` application id first (see docs/OPERATIONS.md).

APK output: `build/app/outputs/flutter-apk/app-release.apk`

### Administrator web app

```bash
# Run the admin portal in Chrome
flutter run -d chrome -t lib/main_admin.dart --dart-define-from-file=supabase.json

# Build the admin portal for hosting
flutter build web -t lib/main_admin.dart --dart-define-from-file=supabase.json
```

Web output: `build/web/`. Deploy it to any static host (Firebase Hosting, Netlify, Nginx…) **over HTTPS only**, with the security headers from [`web/_headers`](web/_headers). Netlify and Cloudflare Pages apply them automatically; for other hosts see docs/OPERATIONS.md.

`web/sqlite3.wasm` and `web/sqflite_sw.js` provide SQLite in the browser. If they go missing, regenerate them with `dart run sqflite_common_ffi_web:setup`.

### Android build notes

The Android build uses Groovy Gradle files (`android/settings.gradle`, `android/build.gradle`, `android/app/build.gradle`) and AGP's built-in Kotlin (`android.builtInKotlin=true` in `android/gradle.properties`). `settings.gradle` declares the Kotlin plugin with `apply false`. That line only sets the Kotlin version (AGP 9.0 bundles 2.2.10, below Flutter's minimum). Don't add `kotlin-android` back to `app/build.gradle`.

### Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| Phone: *"StockPulse's server couldn't complete this request"* | The server was reached but rejected the call. Usually the database is older than the app: re-run `supabase/schema.sql`. |
| Phone: *"Couldn't reach StockPulse. Check your internet connection"* | No connection, or the request timed out. If the phone is online, check that the Supabase project isn't paused. |
| Phone: *"The StockPulse server is not configured in this build"* | The app was built without `--dart-define-from-file=supabase.json`. |
| Admin portal shows *"This part of the portal could not be displayed"* | A screen failed to build. Open the browser console (F12) for the error, and check that `supabase/schema.sql` has been run. |

---

## 📜 Changelog

### Dec 2026: Production clean-up and build fixes
- Removed design mockups, the design spec and duplicate Kotlin DSL Gradle files from the repository.
- Android moved to AGP built-in Kotlin (Flutter had warned that applying the Kotlin Gradle Plugin will break future builds). Java target raised to 17.
- Upgraded `mobile_scanner` 5 → 7, `share_plus` 10 → 13 and `file_picker` 8 → 13, and ported the code to their new APIs.
- The admin portal no longer starts blank when a startup step fails, and shows a message if a screen can't be built.
- The phone no longer reports server errors (for example, a database that hasn't been updated) as a lost internet connection.

### Dec 2026: Security hardening for production
**Re-run `supabase/schema.sql`** after updating. Shops and admins must also install or open the new app and portal versions: the old ones can no longer send requests or look up products.

- **Shop sign-in:**
  - rate limits per network, per number and globally, checked before any password work;
  - an account lock that doubles on every repeat (up to 24 hours);
  - bcrypt cost raised to 12, and old hashes are upgraded at the next login;
  - wrong current passwords during "Change password" are throttled and end the session.
- **Sessions:** a 180-day absolute limit; each session is labelled with its device; new **Signed-in Devices** screen (sign out one device or all others).
- **Shop phone:**
  - the session token moved to secure storage (Keystore);
  - a mandatory **app PIN** when "Keep me logged in" is on: asked at start and after 2 minutes in the background, and 5 wrong PINs sign out;
  - Android backups are turned off for app data;
  - after 14 days without reaching the server, the shop only reopens online.
- **Requests and lookups:** these now need a signed-in shop (`submit_product_request`, `lookup_product(p_token, …)`, `shop_requests(p_token)`). They are rate limited, shop details come from the account, and phone numbers are no longer copied onto requests.
- **Admin portal:**
  - two-factor authentication is mandatory, enforced in the database (`admin_role()` needs aal2), with a setup step at first sign-in;
  - only invited addresses can create Supabase accounts;
  - the idle sign-out also applies when the portal is reopened;
  - **Reset login** needs a reason and forces a password change;
  - phone numbers are shown to support staff only;
  - the audit log is visible to super admins only.
- **Market insights:**
  - fixed periods only (4/8/12/26 weeks);
  - counties with fewer than 10 shops are left out everywhere;
  - totals carry ±5% seeded noise;
  - the version of the consent text the owner agreed to is recorded.
- **Data protection:**
  - IP addresses are stored as keyed HMACs (secret in the locked `app_secrets` table);
  - sign-ups are also limited per network;
  - deleting a shop also removes its lookup stats, its sign-in history, and its personal details in requests and the audit log;
  - CSV exports are protected against spreadsheet formula injection.
- **Database hygiene:** every function uses `search_path = public, pg_temp`, and clients can no longer create objects in `public`.
- **Release and operations:**
  - release signing from `android/key.properties`;
  - `web/_headers` (CSP, HSTS, …);
  - GitHub Actions CI (analyze, tests, secret check, OSV dependency scan), Dependabot, and an optional encrypted nightly database backup;
  - `SECURITY.md` and the `docs/OPERATIONS.md` runbook.
- **New tests:** `test/security_helpers_test.dart` (PBKDF2 against the RFC vectors, PIN rules, CSV protection).

### Dec 2026: Store items with their own codes
- Create, edit and delete store-specific codes for loose and unbranded goods to track their stock and sales; cashiers add them from Browse Stock (see Shop Inventory Manager). Local SQLite gets a `products.store_shop_id` column, added automatically on start-up.
- Tests: code generation and check digits (`test/store_barcode_test.dart`); the full create, look-up, edit and delete flow on a real SQLite database (`test/store_items_db_test.dart`, using `sqflite_common_ffi`, now a dev dependency).

### Dec 2026: Market Insights (opt-in)
- **Shop app:** Market Insights in the profile menu, with an explanation of what is and isn't shared, a county picker (all 47 counties) and an on/off switch. It is off by default. Weekly totals are sent automatically by the background sync; a daily stock snapshot (kept on the phone for 70 days) supplies the out-of-stock and low-stock days.
- **Admin portal:** new **Market Insights** page with a CSV export.
- **Server:** `set_insights_consent`, `submit_insights` and `admin_insights`, plus the `insight_items` and `insight_weeks` tables (locked). **Re-run `supabase/schema.sql`** to add them.

### Latest (Dec 2026) — Real shop accounts
- **Phone number + password login** for shops, checked by the Supabase database (bcrypt hashes, lockout after 5 wrong attempts, revocable sessions). The shop picker, preset shop names and the default `1234` PIN are gone.
- **Register a Duka** opens the shop's online account; logging in on a new phone sets the shop up there.
- **Change password** in the shop menu; **Reset login** for support staff in the admin portal.
- **Sign-up rate limits:** per network, 10 attempts an hour and 3 new shops a day; 300 new shops an hour overall. Only a hash of the IP address is stored, for 2 days.
- **Accurate sales totals:** the analytics totals, tender split and WhatsApp summary now cover every sale in the period (previously only the latest 100); the sales CSV export includes every sale.
- **Password rules** (app and server): at least 8 characters with letters and numbers, not a common password, not the phone number or shop name; live strength meter when registering.
- **No dummy data:** the demo shop ("Nairobi Central Mart") and the six sample products are no longer created and are removed from existing installs; the dashboard and sales screens show only real figures (trend vs yesterday / previous period, 7-day sparkline, best sellers with profit from recorded cost prices).

### Nov 2026 — Admin web portal & Supabase
- **Separate apps:** the shop mobile app no longer contains any admin screens or the "Administrator Portal" button. Admin is now a **Flutter web app** (`lib/main_admin.dart`).
- **Supabase backend:** the master catalog lives in Supabase. Shops keep scanning offline from SQLite; unknown barcodes are pulled from the online catalog and cached locally.
- **Product requests:** products missing online are sent to the admin (queued offline and sent automatically when back online). The admin reviews them live and approves or rejects.
- **Admin login** with Supabase Auth (email + password, `admins` table) replaces the hard-coded PIN.
- **Shop privacy:** the admin can no longer open a shop's workspace. The Shops tab is a read-only directory of administrative details; sales, stock and finances stay on the shop's phone.
- **Scanner merged into Catalog:** the Scan tab is gone. The Catalog has a Scan button, and the Add Product form can fill the barcode by scanning.
- Exports download in the browser; SQLite runs in the browser via `sqflite_common_ffi_web`.

### Earlier (Nov 2026)
- **Unified StockPulse Design System** across both Admin and Shop portals — Deep Emerald (`#0F766E`) replaces all legacy coral/orange admin colors.
- **Offers & Discounts** on shop inventory — set discount prices, toggle offers active/inactive with custom labels; reflected in POS checkout.
- **Shop Expenses Manager** — record, categorize, and track operating expenses (Rent, Utilities, Wages, Transport, etc.).
- **Customer Debts & Credit System** — sell on credit, track outstanding debts, record partial/full payments, reconciliation status.
- **Branch Shop Support** — register shops as Main or Branch with parent-child relationships.
- **Frosted shadow dock** on bottom navigation matching the StockPulse design spec.
- 20/20 unit & widget tests passing; 0 analysis errors/warnings.
