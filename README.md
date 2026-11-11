# Product Scanner & Database Management App (StockPulse)

An offline-first Android mobile application built with **Flutter**, **Dart**, **SQLite (sqflite)**, and **`mobile_scanner`** for two distinct user roles: **Administrators** who manage the master FMCG product catalog, and **Shop Owners / Merchants** who run their shop inventory, POS cashier, sales tracking, and reports — all referencing the central SQLite database without filling in product details themselves.

Designed with the **Warm Minimal Utility** aesthetic while strictly enforcing the product specification defined in `DESCRIPTION.docx`.

---

## 🧭 Dual Role Architecture

| Role | Access | Key Capability |
|---|---|---|
| **Administrator** | Master Catalog + All Shops | Scan & register new barcodes; manage FMCG catalog; oversee registered shops |
| **Shop Owner / Merchant** | Their Shop Only | Scanner lookup references SQLite only; set shop prices & stock; run POS checkout |

Switch between roles via the **"Shop Portal"** banner on the Admin Dashboard, or via the **"Switch"** button in any Shop shell.

> **Core Shop Rule**: Shop owners can **never fill in product details** (name, brand, category, unit size). Their scanner only references the central SQLite master catalog. If a barcode is not in the catalog, they are shown a clear message directing them to contact the Administrator.

---

## 🔴 Administrator Side (Original + New)

### 1. Dashboard (`DashboardScreen`)
- Total registered products & categories — live SQLite counts.
- Recently added products (horizontal carousel).
- Recently scanned barcodes with match status.
- **New: Shop Owners Portal Banner** — one-tap access to register or enter any shop.

### 2. Master Scan (`ScanScreen`)
- Fullscreen camera with laser animation, torch, and camera flip.
- Existing barcode → opens `ProductDetailSheet`.
- New barcode → opens 5-field `ProductRegistrationSheet`.
- Manual keyboard entry for damaged labels.

### 3. Product Catalog (`ProductsScreen`)
- Full CRUD on all 5-field master products.
- Real-time search, category filter pills, sort sheet.

### 4. Shops (`AdminShopsScreen`) ← **New Tab**
- View all registered merchant shop accounts with inventory counts.
- Create new shop accounts (name, owner, phone, location, currency).
- One-click **"Open Shop"** to impersonate any merchant's workspace.
- Delete shop accounts (cascades all inventory & sales).

### 5. Data Sync, Export & Import (`ExportScreen` & `ProductImportDialog`)
- **External Products Import**: Ingest bulk external product catalogs directly into the central SQLite database from device storage (`.csv`, `.json`, `.txt`) or pasted clipboard text.
- **Smart Column Detection**: Automatically detects headers (`Barcode`, `Name`, `Brand`, `Category`, `Unit Size`) across common naming conventions, with fallbacks for missing fields.
- **Conflict Resolution**: Switch between safe duplicate skipping or in-place detail updating for existing barcodes.
- **Interactive Previews**: Review all parsed records before committing to the SQLite database.
- **Built-in Sample Templates**: 1-tap sample CSV and JSON generators for rapid testing.
- **Catalog Exports**: CSV and JSON exports of the master product catalog, plus a multi-shop directory summary export.

---

## 🟣 Shop Owner Side (All New)

### Shop Shell Navigation (5 Tabs)
| Tab | Screen | Description |
|---|---|---|
| Overview | `ShopDashboardScreen` | Business KPIs, low-stock alerts, recent sales feed |
| Cashier POS | `ShopPosScreen` | Full barcode checkout register |
| Lookup (center) | `ShopAddStockSheet` | Scan / type barcode → reference SQLite master catalog |
| My Stock | `ShopInventoryScreen` | Shop inventory with quick restock & price edit |
| Sales | `ShopSalesHistoryScreen` | Full transaction audit log with digital receipts |

### Shop Dashboard (`ShopDashboardScreen`)
- **KPI Cards**: Today's Sales Revenue, Today's Profit, Orders Count, Total Stock Units.
- **Low Stock Alert Panel**: Items at or below their alert threshold with one-tap +10 restock button.
- **Quick Actions**: "Open POS" and "Lookup Barcode" shortcuts.
- **Recent Sales Feed**: Last 5 checkouts with receipt preview.

### POS Cashier Register (`ShopPosScreen`)
- Scan barcodes in real-time with the camera (compact inline viewfinder).
- Manual barcode keyboard entry for each line item.
- **Pick from Stock** bottom sheet for no-scanner browsing.
- Cart with quantity steppers and subtotal display.
- Checkout Sheet:
  - Payment method: **Cash / M-Pesa / Card**.
  - Cash: auto-calculates change due with quick denomination buttons.
- **On Confirm**: atomic SQLite transaction — records sale + deducts stock simultaneously.
- **Digital Receipt** dialog displayed immediately on completion (shareable as a `.txt` file).

### Barcode Lookup / Add Stock (`ShopAddStockSheet`)
- Shop owner enters or scans a barcode.
- **If found in master catalog**: product details shown as **locked read-only** (name, brand, category, unit size from SQLite). Shop owner then sets:
  - Selling Price (required)
  - Cost / Buy Price (for profit tracking)
  - Stock Quantity (with quick +5 / +10 / +20 / +50 buttons)
  - Low Stock Alert Threshold
  - Shelf / Aisle Location
- **If NOT found in catalog**: clear warning explaining the 'Admin-only' restriction, with a "Switch to Admin" shortcut button.

### Shop Inventory Manager (`ShopInventoryScreen`)
- Full list of products stocked in this specific shop.
- Search bar + category filter pills + stock status filters (All / In Stock / Low Stock / Out of Stock).
- Per-item quick restock buttons (+1, +5, +10).
- One-tap price editor dialog.
- Low-stock / out-of-stock visual badges with colored borders.
- Barcode strip, shelf location, and category labels per card.
- **CSV Inventory Export** via share sheet.

### Sales History & Transactions (`ShopSalesHistoryScreen`)
- Complete ordered list of all completed POS transactions.
- Shows receipt number, date, payment method, item count, total revenue, and gross profit per row.
- Tap any transaction to open the full **Receipt Dialog**.
- **CSV Sales Export** with all fields including cost and profit.

### Digital Receipts (`ReceiptDialog`)
- Thermal-printer style formatted dialog with:
  - Shop name, location, phone.
  - Receipt number, date/time, payment method.
  - Itemized line list (name, qty × price, subtotal).
  - Total due, cash tendered, change due.
- **Share button**: exports a `.txt` receipt via Android share sheet (WhatsApp, email, etc.).

---

## 🗄️ Database Schema (SQLite — v2)

| Table | Purpose |
|---|---|
| `products` | Master FMCG catalog (Admin writes; Shops read-only via JOINs) |
| `scan_history` | Barcode audit log for Admin Dashboard |
| `shops` | Merchant shop account registry |
| `shop_inventory` | Per-shop pricing, stock levels, threshold, shelf location |
| `sales` | Completed POS transactions |
| `sale_items` | Line items per sale |

---

## 📂 Project Structure

```
lib/
├── main.dart                                 # App entry + AppModeService init
├── models/
│   ├── product.dart                          # 5-field FMCG master product
│   ├── scan_record.dart                      # Admin scan history record
│   ├── shop.dart                             # Merchant shop account
│   ├── shop_item.dart                        # Shop inventory item (JOINed)
│   ├── sale.dart                             # POS sale header + line items
│   └── cart_item.dart                        # Transient POS cart line
├── services/
│   ├── database_helper.dart                  # SQLite — all CRUD, batch import, POS txn, metrics
│   ├── export_service.dart                   # CSV / JSON export (master + shop inventory/sales)
│   ├── import_service.dart                   # CSV / JSON external file parsing & ingestion
│   └── app_mode_service.dart                 # Admin ↔ Shop Owner role switcher (ChangeNotifier)
├── screens/
│   ├── root_navigation.dart                  # Role router: Admin → MainShell, Shop → ShopShell
│   ├── main_shell.dart                       # Admin bottom nav (5 tabs)
│   ├── dashboard/dashboard_screen.dart       # Admin KPI + recent products/scans
│   ├── scan/                                 # Admin barcode scanner + product sheets
│   ├── products/                             # Admin CRUD catalog & ProductImportDialog
│   ├── admin/admin_shops_screen.dart         # Admin: manage merchant shop accounts
│   ├── export/export_screen.dart             # Admin CSV/JSON export & import launcher
│   └── shop/
│       ├── shop_shell.dart                   # Shop bottom nav (5 tabs)
│       ├── account/shop_dialogs.dart         # Create Shop + Switch Profile dialogs
│       ├── dashboard/shop_dashboard_screen.dart
│       ├── pos/shop_pos_screen.dart          # Cashier POS register
│       ├── inventory/
│       │   ├── shop_inventory_screen.dart
│       │   └── shop_add_stock_sheet.dart     # Barcode lookup (SQLite read-only for shops)
│       ├── sales/shop_sales_history_screen.dart
│       └── receipt_dialog.dart               # Digital receipt viewer + sharer
├── theme/                                    # Warm Minimal Utility palette + typography
└── widgets/                                  # Stat cards, barcode strip, category pills, empty states
```

---

## 🛠️ Build & Run

### Prerequisites:
- Flutter SDK ≥ 3.22 (tested on 3.47.9 stable)
- Android SDK API 21+
- JDK 17+

```bash
# Install dependencies
flutter pub get

# Run on device / emulator
flutter run

# Build release APK
flutter build apk --release
```

APK output: `build/app/outputs/flutter-apk/app-release.apk`

---

## 📦 Key Dependencies

| Package | Purpose |
|---|---|
| `sqflite` | Local SQLite database (all offline data) |
| `mobile_scanner` | Barcode camera scanning |
| `csv` | CSV export |
| `share_plus` | Native Android file sharing |
| `intl` | Date/time formatting |
| `google_fonts` | Plus Jakarta Sans typography |
| `path_provider` | File system path resolution |
