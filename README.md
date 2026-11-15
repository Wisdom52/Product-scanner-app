# Product Scanner & Database Management App (StockPulse)

An offline-first Android mobile application built with **Flutter**, **Dart**, **SQLite (sqflite)**, and **`mobile_scanner`** for two distinct user roles: **Administrators** who manage the master FMCG product catalog, and **Shop Owners / Merchants** who run their shop inventory, POS cashier, sales tracking, and financial analytics — all referencing the central SQLite database without filling in product details manually.

Styled with the **StockPulse Design System** (Deep Emerald `#0F766E`, Mint Accent `#14B8A6`, and Slate Charcoal `#0F172A`) for fast, high-contrast, sunlight-legible retail operations. Full design system specification is documented in [ScannerDesign.md](file:///c:/Users/Admin/Documents/PROJECTS/Product-Scanner-App/ScannerDesign.md).

---

## 🧭 Dual Role Architecture

| Role | Access | Key Capability |
|---|---|---|
| **Administrator** | Master Catalog + All Shops | Scan & register new barcodes; manage FMCG catalog; oversee registered shops; CSV/JSON bulk import |
| **Shop Owner / Merchant** | Their Shop Workspace | Scanner references SQLite catalog only; set custom shop prices & stock; run POS cashier; inspect profit analytics |

Switch between roles via the **Authentication Gateway** / **Shop Portal** banner on the Admin Dashboard or via the role switcher in the drawer/app bar.

> **Core Shop Rule**: Shop owners never need to type in master product details (name, brand, category, unit size). Their barcode scanner automatically references the central SQLite master catalog. If a barcode is unlisted, they are guided to request catalog registration from the Administrator.

---

## 🟢 Shop Owner / Merchant Workspace

The Shop Owner interface is structured around 4 dedicated operational tabs:

```
[Overview] ──── [Cashier] ──── [Inventory] ──── [Sales]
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
  - Subtotal calculation per item.
  - Individual item delete option to remove items from the current cart.
- **Checkout Modal**:
  - Payment tenders: **Cash**, **M-Pesa**, and **Card**.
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
- **Product Card Action Menu (`⋮`)**:
  - **Edit Price**: Adjust selling price and cost/buy price.
  - **Edit Restock Quantity**: Adaptable scrollable dialog with `+ Add Restock` and `Set Total Stock` modes, custom numeric input, projected stock preview, and keyboard overflow prevention.
  - **Remove from Shop**: Remove product from shop inventory without deleting master catalog data.
- **Inventory CSV Export**: Generate and share CSV inventory reports.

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
- **WhatsApp Summary Sharing**: Quick action button to share the financial summary via WhatsApp or messaging.
- **CSV Sales Export**: Full sales transaction log export to CSV.

---

## 🔴 Administrator Workspace

### 1. Master Dashboard (`DashboardScreen`)
- Live SQLite metrics for registered products, categories, and scan events.
- Recently added products carousel and recent scan match audit.
- Shop Owners Portal banner for managing or impersonating merchant workspaces.

### 2. Master Barcode Scanner (`ScanScreen`)
- Fullscreen camera viewfinder with laser targeting animation, flashlight toggle, and camera flip.
- Existing barcode: opens `ProductDetailSheet` with full master details.
- New barcode: opens 5-field `ProductRegistrationSheet` (Barcode, Name, Brand, Category, Unit Size).
- Manual keyboard entry for damaged barcodes.

### 3. Central Catalog (`ProductsScreen`)
- Complete CRUD operations for all 5-field master FMCG products.
- Instant search, category filter pills, and sorting sheet.

### 4. Merchant Shops (`AdminShopsScreen`)
- Register new merchant shop accounts (name, owner, phone, location, currency).
- View all registered shops with real-time stocked item counts.
- One-click **"Open Shop"** to switch into any merchant's workspace.
- Delete shop accounts with cascading cleanup of shop inventory and sales history.

### 5. Data Sync, Export & Batch Import (`ExportScreen` & `ProductImportDialog`)
- **Bulk Product Import**: Ingest external product catalogs from device storage (`.csv`, `.json`, `.txt`) or clipboard.
- **Smart Column Detection**: Automatic mapping for headers across common naming conventions (`Barcode`, `Name`, `Brand`, `Category`, `Unit Size`).
- **Conflict Resolution**: Choose between safe skipping of duplicates or in-place detail updates.
- **Sample Template Generators**: Built-in 1-tap sample CSV and JSON generators for testing.
- **Catalog Exports**: CSV and JSON exports of the master product catalog.

---

## 🗄️ Database Schema (SQLite — v2)

| Table | Purpose | Key Columns |
|---|---|---|
| `products` | Central master catalog (Admin writes; Shops read via JOINs) | `id`, `barcode`, `name`, `brand`, `category`, `unit_size`, `created_at` |
| `scan_history` | Barcode audit log for Admin scanner | `id`, `barcode`, `product_id`, `scanned_at`, `status` |
| `shops` | Merchant shop accounts | `id`, `name`, `owner_name`, `phone`, `location`, `currency`, `created_at` |
| `shop_inventory` | Per-shop pricing and stock | `id`, `shop_id`, `barcode`, `selling_price`, `cost_price`, `stock_quantity`, `low_stock_threshold`, `shelf_location`, `updated_at` |
| `sales` | Completed POS transactions | `id`, `shop_id`, `receipt_number`, `total_amount`, `total_cost`, `items_count`, `payment_method`, `created_at` |
| `sale_items` | Line items per sale | `id`, `sale_id`, `barcode`, `product_name`, `unit_size`, `quantity`, `unit_price`, `subtotal` |

---

## 🎨 Design System

The application follows the **StockPulse Design System**, specified in [ScannerDesign.md](file:///c:/Users/Admin/Documents/PROJECTS/Product-Scanner-App/ScannerDesign.md):

- **Palette**: Deep Emerald (`#0F766E`), Mint Accent (`#14B8A6`), Slate Charcoal (`#0F172A`), Settlement Green (`#10B981`), Amber Warning (`#F59E0B`), and Error Crimson (`#EF4444`).
- **Typography**: Plus Jakarta Sans for headlines and branding; Inter with tabular numbers (`tnum`) for prices, currencies (KSh), and stock counts.
- **Ergonomics**: 48px minimum touch targets, high contrast ratios for bright outdoor sunlight, and tonal layering.

---

## 📂 Project Structure

```
lib/
├── main.dart                                 # App entry + AppModeService init
├── models/
│   ├── product.dart                          # 5-field FMCG master product
│   ├── scan_record.dart                      # Admin scan history record
│   ├── shop.dart                             # Merchant shop account
│   ├── shop_item.dart                        # Shop inventory item (JOINed with master product)
│   ├── sale.dart                             # POS sale header + line items
│   └── cart_item.dart                        # Transient POS cart line item
├── services/
│   ├── database_helper.dart                  # SQLite — CRUD, batch import, POS transactions, analytics
│   ├── export_service.dart                   # CSV / JSON export for master catalog & shop data
│   ├── import_service.dart                   # External file ingestion (CSV/JSON)
│   └── app_mode_service.dart                 # Role manager (Admin ↔ Shop Owner)
├── screens/
│   ├── auth/
│   │   ├── auth_gateway_screen.dart          # Role selection & login entry
│   │   └── shop_login_screen.dart            # Merchant PIN / email authentication
│   ├── root_navigation.dart                  # Role router: Admin → MainShell, Shop → ShopShell
│   ├── main_shell.dart                       # Admin bottom nav (5 tabs)
│   ├── dashboard/dashboard_screen.dart       # Admin dashboard & KPI feed
│   ├── scan/                                 # Admin barcode scanner & registration sheets
│   ├── products/                             # Admin master product management & import dialog
│   ├── admin/admin_shops_screen.dart         # Admin: merchant account registry
│   ├── export/export_screen.dart             # Admin catalog export & backup
│   └── shop/
│       ├── shop_shell.dart                   # Shop bottom nav (4 tabs: Overview, Cashier, Inventory, Sales)
│       ├── account/shop_dialogs.dart         # Create Shop & profile switcher
│       ├── dashboard/shop_dashboard_screen.dart
│       ├── pos/shop_pos_screen.dart          # Cashier register with search & modal scanner
│       ├── inventory/
│       │   ├── shop_inventory_screen.dart    # Inventory audit, price & restock editing
│       │   └── shop_add_stock_sheet.dart     # Barcode catalog reference & stock addition
│       ├── sales/shop_sales_history_screen.dart # Profit analytics, tender breakdown & sales log
│       ├── scanner/
│       │   └── shop_barcode_scanner_modal.dart # Persistent camera scanner popup
│       └── receipt_dialog.dart               # Thermal digital receipt inspector & sharer
├── theme/
│   ├── app_colors.dart                       # StockPulse palette constants
│   └── app_theme.dart                        # Material 3 theme configurations
└── widgets/                                  # Reusable UI cards, barcode strips, pills, and empty states
```

---

## 🛠️ Build & Run

### Prerequisites:
- Flutter SDK ≥ 3.22 (tested on 3.47.9 stable)
- Android SDK API 21+
- Connected Android device or emulator

```bash
# Get dependencies
flutter pub get

# Run static analysis
flutter analyze lib

# Run unit & widget tests
flutter test

# Run app on connected device
flutter run

# Build release APK
flutter build apk --release
```

APK output: `build/app/outputs/flutter-apk/app-release.apk`
