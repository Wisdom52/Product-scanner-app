---
name: StockPulse Design System
colors:
  surface: '#f8f9ff'
  surface-dim: '#cbdbf5'
  surface-bright: '#f8f9ff'
  surface-container-lowest: '#ffffff'
  surface-container-low: '#eff4ff'
  surface-container: '#e5eeff'
  surface-container-high: '#dce9ff'
  surface-container-highest: '#d3e4fe'
  on-surface: '#0b1c30'
  on-surface-variant: '#3e4947'
  inverse-surface: '#213145'
  inverse-on-surface: '#eaf1ff'
  outline: '#6e7977'
  outline-variant: '#bdc9c6'
  surface-tint: '#006a63'
  primary: '#005c55'
  on-primary: '#ffffff'
  primary-container: '#0f766e'
  on-primary-container: '#a3faef'
  inverse-primary: '#80d5cb'
  secondary: '#565e74'
  on-secondary: '#ffffff'
  secondary-container: '#dae2fd'
  on-secondary-container: '#5c647a'
  tertiary: '#005e3f'
  on-tertiary: '#ffffff'
  tertiary-container: '#007952'
  on-tertiary-container: '#99ffcd'
  error: '#ba1a1a'
  on-error: '#ffffff'
  error-container: '#ffdad6'
  on-error-container: '#93000a'
  primary-fixed: '#9cf2e8'
  primary-fixed-dim: '#80d5cb'
  on-primary-fixed: '#00201d'
  on-primary-fixed-variant: '#00504a'
  secondary-fixed: '#dae2fd'
  secondary-fixed-dim: '#bec6e0'
  on-secondary-fixed: '#131b2e'
  on-secondary-fixed-variant: '#3f465c'
  tertiary-fixed: '#6ffbbe'
  tertiary-fixed-dim: '#4edea3'
  on-tertiary-fixed: '#002113'
  on-tertiary-fixed-variant: '#005236'
  background: '#f8f9ff'
  on-background: '#0b1c30'
  surface-variant: '#d3e4fe'
typography:
  display-lg:
    fontFamily: Plus Jakarta Sans
    fontSize: 36px
    fontWeight: '800'
    lineHeight: 44px
    letterSpacing: -0.02em
  display-lg-mobile:
    fontFamily: Plus Jakarta Sans
    fontSize: 30px
    fontWeight: '800'
    lineHeight: 38px
    letterSpacing: -0.02em
  headline-lg:
    fontFamily: Plus Jakarta Sans
    fontSize: 28px
    fontWeight: '700'
    lineHeight: 34px
    letterSpacing: -0.015em
  headline-lg-mobile:
    fontFamily: Plus Jakarta Sans
    fontSize: 24px
    fontWeight: '700'
    lineHeight: 30px
    letterSpacing: -0.015em
  headline-md:
    fontFamily: Plus Jakarta Sans
    fontSize: 20px
    fontWeight: '700'
    lineHeight: 26px
    letterSpacing: -0.01em
  headline-sm:
    fontFamily: Plus Jakarta Sans
    fontSize: 18px
    fontWeight: '600'
    lineHeight: 24px
  body-lg:
    fontFamily: Plus Jakarta Sans
    fontSize: 16px
    fontWeight: '500'
    lineHeight: 24px
  body-md:
    fontFamily: Plus Jakarta Sans
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
  body-sm:
    fontFamily: Plus Jakarta Sans
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
  label-lg:
    fontFamily: Inter
    fontSize: 15px
    fontWeight: '600'
    lineHeight: 20px
    letterSpacing: 0.01em
  label-md:
    fontFamily: Inter
    fontSize: 13px
    fontWeight: '600'
    lineHeight: 18px
    letterSpacing: 0.02em
  label-sm:
    fontFamily: Inter
    fontSize: 11px
    fontWeight: '700'
    lineHeight: 14px
    letterSpacing: 0.04em
  tabular-amount-lg:
    fontFamily: Inter
    fontSize: 24px
    fontWeight: '700'
    lineHeight: 28px
    letterSpacing: -0.01em
  tabular-amount-md:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '600'
    lineHeight: 20px
    letterSpacing: 0em
  tabular-amount-sm:
    fontFamily: Inter
    fontSize: 13px
    fontWeight: '600'
    lineHeight: 16px
    letterSpacing: 0em
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  gutter: 1rem
  gutter-mobile: 0.75rem
  margin: 1.25rem
  margin-mobile: 1rem
  space-2xs: 0.25rem
  space-xs: 0.375rem
  space-sm: 0.5rem
  space-md: 0.75rem
  space-lg: 1rem
  space-xl: 1.5rem
  space-2xl: 2rem
  space-3xl: 3rem
---

## Brand & Style

This design system delivers a high-efficiency, reliable, and tactical operational workspace built specifically for kiosk operators, dukas, corner bodegas, and independent retail store owners. The brand personality blends institutional fintech trust with pragmatic, fast-paced retail utility: calm, precise, daylight-legible, and uncompromisingly direct.

The aesthetic fuses **Modern Operational Fintech** with **Tactile Utility**. High-contrast typography and clear status hierarchy dominate the interface, ensuring readability under harsh direct sunlight, dim shop interiors, or fast-paced counter transactions. Interactions favor quick-hit ergonomics with generous tap zones (minimum 48px), immediate visual verification, and physical point-of-sale cues that instill financial confidence and stock precision.

## Colors

The palette leverages a deep, grounded teal base offset by crisp operational dark neutrals and distinct functional signposts:

- **Primary (`#0F766E` - Deep Emerald)**: Anchors core navigation, main action triggers, active tabs, and identity anchors. Paired with `#14B8A6` (Mint Accent) for interactive highlights, active state borders, and barcode targeting frames.
- **Secondary (`#0F172A` - Slate Charcoal)**: High-emphasis text, high-value metrics, and key data labels. Supported by `#1E293B` and `#334155` for secondary data, column headers, and structural borders.
- **Tertiary (`#10B981` - Settlement Green / Digital Pay)**: Reserved for positive cash balance, cleared sales, successful transactions, and mobile-money confirmations (such as M-Pesa).
- **Warning & Attention (`#F59E0B` - Amber Flare)**: Critical stock thresholds ('Low Stock', 'Expiring Soon', shelf alerts). 
- **Destructive (`#EF4444` - Crimson Alert)**: 'Out of Stock', payment voids, negative variance, system debt alerts.
- **Surface & Backgrounds**: Canvas lives on `#F8FAFC` and `#F1F5F9` (cool, anti-glare light slates), lifting pure `#FFFFFF` cards, drawers, and modal sheets with razor-thin structural dividers (`#E2E8F0`).

## Typography

The type system pairs **Plus Jakarta Sans** for clear layout legibility and modern brand presence with **Inter** for operational UI labels, dense stock inventories, and pricing tables.

### Key Rules
- **Tabular Numerics**: All price displays, currency indicators (KSh, $, USD), SKU numbers, and inventory stock counts must explicitly enforce `font-feature-settings: 'tnum' 1, 'cv05' 1` via `Inter`. This prevents layout jitter during rapid tallying, checkout scans, and live tally counters.
- **Hierarchy of Capitalization**: Status indicators, stock pills, and table category captions use small uppercase formatting (`label-sm`) with tracking (+0.04em) to ensure effortless readability on small, low-cost smartphone screens.

## Layout & Spacing

The layout operates on an 8-point base grid (with 4px increments for micro-compact retail data cells) designed for edge-to-edge mobile shop management:

- **Mobile Viewport (Primary)**: Standard 4-column layout with `1rem` outer canvas margins and `0.75rem` gutters. Crucial operational controls (such as the quick scan button and checkout bar) anchor firmly to the bottom viewport safe areas.
- **Tablet / Countertop POS Mode (Landscape & Large Screens)**: Shifts to an asymmetric 12-column split: 7 columns dedicated to item catalogs, category chips, and search, with 5 columns locked to the persistent transactional cart and total tally.
- **Touch Target Law**: All interactive elements (keypad numbers, quantity steppers, cart rows, scanner triggers) strictly require a minimum clickable boundary of 48px × 48px to prevent mistaps during fast counter traffic.

## Elevation & Depth

This system intentionally departs from heavy, floaty skeuomorphism in favor of **Tonal Card Layering with Crisp Structural Borders and Soft Ambient Grounds**:

- **Ground (Level 0)**: Background canvases (`#F8FAFC`) establish the structural floor.
- **Raised Containers (Level 1)**: Primary product cards, order tiles, and stock list rows sit on `#FFFFFF` bordered by a 1px solid hairline (`#E2E8F0`). Elevation is provided by a soft, ground-hugging shadow: `0px 1px 3px rgba(15, 23, 42, 0.05), 0px 1px 2px rgba(15, 23, 42, 0.03)`.
- **Active / Focused Blocks (Level 2)**: Active cart items, selected payment methods, and dropdown pickers gain a distinct `#0F766E` 1.5px border paired with `0px 4px 12px -2px rgba(15, 118, 110, 0.12)`.
- **Docked Actions & Bottom Sheets (Level 3)**: Sticky bottom navigation, checkout summary drawers, and camera scanner sheets lift off the surface with `0px -4px 16px rgba(15, 23, 42, 0.08)` and a top edge divider (`#E2E8F0`).

## Shapes

The design system maintains a balanced, friendly, yet rigorous shape geometry using `roundedness: 2` (base 8px radius):

- **Buttons & Form Fields**: Default to `0.5rem` (8px) for balanced, sturdy ergonomics that resist accidental visual distortion.
- **Cards & Data Groups**: Styled with `rounded-lg` (`1rem` / 16px) to define self-contained modules like daily revenue summaries and transaction receipt cards.
- **Pills & Status Chips**: Strictly fully-rounded (`9999px`) for payment options (Cash, M-Pesa, Card), stock tags (`In Stock`, `Low Stock`), and catalog filters.
- **Scanner Viewfinder**: `1.5rem` (24px) corner radii with a dynamic highlight accent frame.

## Components

### 1. Primary Action & Point-of-Sale Buttons
- **Primary POS Button**: Height of 52px; background `#0F766E`; text `#FFFFFF`; font `label-lg`; radius `0.5rem`. States: hover/pressed `#0D9488`, disabled `#94A3B8`.
- **Floating / Center Scan Button**: 56px circular or squircle (18px radius) floating trigger centered inside the bottom navigation dock. Filled with deep emerald (`#0F766E`), layered with a high-contrast white barcode/camera icon, and framed with a 4px white spacer stroke to visually punch through the dock.

### 2. Stock Status Pills
- High-visibility badges using `label-sm` with full-pill radii (9999px) and padded `0.25rem 0.625rem`:
  - **In Stock**: Background `#ECFDF5`, text `#065F46`, left-aligned 6px dot `#10B981`.
  - **Low Stock**: Background `#FFFBEB`, text `#92400E`, left-aligned 6px dot `#F59E0B`.
  - **Expiring Soon**: Background `#FEF3C7`, text `#B45309`, alert icon prefix.
  - **Out of Stock**: Background `#FEF2F2`, text `#991B1B`, left-aligned 6px dot `#EF4444`.

### 3. Payment Method Selectors (Multi-Payment Pills)
- Segmented selection cards (minimum height 48px) for swift multi-tender checkouts (e.g., M-Pesa, Cash, Split, Card).
- **Default State**: Surface `#FFFFFF`, border 1px solid `#CBD5E1`, text `#334155`.
- **Selected State**: Surface `#F0FDFA`, border 2px solid `#0F766E`, text `#0F766E`, accompanied by a right-aligned checkmark badge.

### 4. Tabular Sales & Inventory Rows
- Compact single-line or two-line inventory lists.
- Left column: Product title (`body-md`, `#0F172A`), subtitle SKU/barcode (`body-sm`, `#64748B`).
- Right column: Tabular live quantity (`tabular-amount-sm`), price (`tabular-amount-md`, `#0F172A`).
- Active swipe gestures trigger instant '+1' increment or item removal.

### 5. Input Fields & Quick-Search Bar
- Height of 48px; background `#FFFFFF`; border 1px solid `#CBD5E1`; corner radius `0.5rem`; text `body-md` in `#0F172A`.
- Persistent barcode scanner icon button inside the trailing edge of the search bar for instant inventory lookup.
- Focus state: Border color `#0F766E` with a 2px outer ring in `#CCFBF1`.

### 6. Bottom Navigation Dock
- Fixed at the bottom of the screen with a frosted or solid pure white backdrop (`#FFFFFF`), top hairline border (`#E2E8F0`), and safe-area insets.
- Four flanking icon-text slots (Sales, Inventory, Customers, Analytics) centered around the raised **Barcode Scan** quick-action button.
