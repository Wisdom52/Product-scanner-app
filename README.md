# Product Scanner & Database Management App (StockPulse)

An offline-first Android mobile application built with **Flutter**, **Dart**, **SQLite**, and **`mobile_scanner`** for scanning, identifying, registering, storing, and managing fast-moving consumer products (FMCG) using barcodes.

Designed with the **Warm Minimal Utility** aesthetic from the Stitch UI specifications while strictly enforcing the product specification defined in `DESCRIPTION.docx`.

---

## 🎯 1. Alignment with `DESCRIPTION.docx`

The Stitch UI prototype featured advanced warehouse inventory features (e.g. stock quantities, quick +1 counters, bin/dock locations, valuation, reorder warnings) that exceeded the scope of the core project. 

In this application, those extra features have been stripped back to strictly match **Section 6 & Section 11 of `DESCRIPTION.docx`**:

### Exactly 5 Required Product Fields:
1. **Barcode**: Automatically populated by the scanner, unique, and read-only by default.
2. **Product Name**: Required descriptive name (e.g., *Pembe Maize Meal Flour*).
3. **Brand**: Required brand name (e.g., *Pembe Flour Mills*).
4. **Product Category**: Required classification (e.g., *Food & Staples*, *Dairy*, *Beverages*).
5. **Unit / Package Size**: Required sizing (e.g., *2 kg*, *500 ml*, *200 g*, *Pack of 6*).

> **Excluded per Section 11**: No selling price, no stock inventory counts, no warehouse bays, no expiry dates, no manufacturer addresses, and no product photographs.

---

## 📱 2. Four Main Sections (Section 5)

### 2.1 Dashboard (`DashboardScreen`)
- **Total Registered Products**: Live count of SQLite database records.
- **Total Product Categories**: Unique classifications count.
- **Recently Added Products**: Horizontal scrolling typographic cards.
- **Recently Scanned Products**: Real-time audit log of recent barcode scans (with match status).
- **Single-Tap Actions**: Quick Scan, View All Products, and Export Data.

### 2.2 Scan (`ScanScreen`)
- Fullscreen camera viewfinder powered by `mobile_scanner`.
- Torch / flashlight toggle, camera flip, and targeting reticle with animated laser beam.
- **Workflow**:
  - **Existing Barcode**: Automatically queries SQLite, displays all 5 fields in `ProductDetailSheet`.
  - **Unmapped Barcode**: Automatically displays the 5-field `ProductRegistrationSheet` with the scanned barcode locked in place. Prevents duplicate registrations.
- Manual barcode keyboard entry dialog for damaged labels or testing.

### 2.3 Products (`ProductsScreen`)
- Full catalog view of all products stored in SQLite.
- Real-time search across barcode, product name, and brand.
- Horizontal category filter pills (*All*, *Food & Staples*, *Beverages*, *Personal Care*, etc.).
- Sort bottom sheet (Product name A-Z, Brand A-Z, Recently Added).
- Full CRUD operations:
  - View details.
  - Edit product information.
  - Permanent deletion with confirmation prompt.
- Floating Action Button to manually register products.

### 2.4 Export (`ExportScreen`)
- **CSV Spreadsheet (`.csv`)**: RFC 4180 standard file format with all 5 fields + registration timestamps. Opens directly in Excel or Google Sheets.
- **JSON Database Backup (`.json`)**: Complete raw database backup.
- **Native Android Sharing**: Share exports via Bluetooth, WhatsApp, email, or Google Drive via `share_plus`.

---

## 📂 3. Project Structure

```
product_scanner_app/
├── android/
│   ├── app/
│   │   ├── build.gradle               # minSdkVersion 21, compileSdkVersion 34
│   │   └── src/main/
│   │       ├── AndroidManifest.xml    # Camera permissions & hardware declarations
│   │       └── kotlin/com/example/product_scanner_app/MainActivity.kt
│   ├── build.gradle
│   └── settings.gradle
├── lib/
│   ├── main.dart                      # App entry point & SQLite initialization
│   ├── models/
│   │   ├── product.dart               # Strict 5-field product model
│   │   └── scan_record.dart           # Scan history audit log model
│   ├── services/
│   │   ├── database_helper.dart       # SQLite database helper (CRUD & indexing)
│   │   └── export_service.dart        # CSV & JSON export generator
│   ├── theme/
│   │   ├── app_colors.dart            # Warm Minimal Utility palette
│   │   └── app_theme.dart             # Plus Jakarta Sans typography
│   ├── widgets/
│   │   ├── barcode_strip.dart         # Barcode number & simulated barcode graphic
│   │   ├── category_pill.dart         # Category pill filter
│   │   ├── empty_state.dart           # Clean empty state widget
│   │   └── stat_card.dart             # Dashboard metric card
│   └── screens/
│       ├── main_shell.dart            # Bottom navigation bar with central Scan FAB
│       ├── dashboard/
│       │   └── dashboard_screen.dart  # Overview metrics, recent products, and scan feed
│       ├── scan/
│       │   ├── scan_screen.dart       # Camera scanner & overlay reticle
│       │   ├── product_detail_sheet.dart      # Matched product viewer
│       │   └── product_registration_sheet.dart# 5-field registration modal
│       ├── products/
│       │   ├── products_screen.dart   # Searchable catalog & category filtering
│       │   └── product_form_dialog.dart       # Manual entry & product editor
│       └── export/
│           └── export_screen.dart     # CSV / JSON exporter with share sheet
└── pubspec.yaml                       # Dependencies: sqflite, mobile_scanner, csv, share_plus
```

---

## 🛠️ 4. Build & Distribution (Android APK)

### Prerequisites:
- [Flutter SDK](https://flutter.dev/docs/get-started/install) (version `>=3.22.0` or stable `>=3.24.x/3.47.x`)
- Android SDK (API Level 21 minimum, compiled with SDK 36 for latest SQLite/plugins)
- Java Development Kit (JDK 17 or higher)
- Physical Android device with USB debugging enabled, or an Android emulator

### Steps to Run & Build:

1. **Clone the repository**:
   ```bash
   git clone https://github.com/Wisdom52/Product-scanner-app.git
   cd Product-scanner-app
   ```

2. **Install Flutter dependencies**:
   ```bash
   flutter pub get
   ```

3. **Verify Connected Devices**:
   ```bash
   flutter devices
   ```

4. **Run the App in Debug Mode (Directly on Device or Emulator)**:
   ```bash
   flutter run --debug
   ```
   Or target a specific device:
   ```bash
   flutter run -d <DEVICE_ID> --debug
   ```

5. **Build Android APK**:
   - **Debug APK**:
     ```bash
     flutter build apk --debug
     ```
     The output APK is at: `build/app/outputs/flutter-apk/app-debug.apk`

   - **Release APK**:
     ```bash
     flutter build apk --release
     ```
     The output APK is at: `build/app/outputs/flutter-apk/app-release.apk`

   This standalone APK can be transferred and installed directly on any Android device via USB (`adb install <path-to-apk>`) or shared directly.
