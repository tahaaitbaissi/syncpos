# Updates since the last pull

This note records the features and product changes added in the current working tree.

## Upstream changes incorporated

- Added end-to-end coverage for offline-to-online sale synchronization and repeatable demo data seeding.
- Hardened API authentication and request handling, added request IDs and security checks, and separated development demo seed data from production migrations.
- Added backend reachability checks to cashier and manager sync indicators, with shared platform-specific HTTP client handling.
- Added performance verification for representative sale and synchronization workloads, plus CI workflows for end-to-end and security checks.

## Cashier sales overview

- The cashier dashboard now calculates today's completed sale total and count from the local transaction ledger.
- Cash and card takings are shown separately, and the five latest sales show payment type, time, short receipt reference, and amount.
- Dashboard figures refresh after checkout, synchronization, or returning to the dashboard. The view works offline and reports local read errors instead of showing misleading zeros.

## Cashier sales history and receipts

- Added a searchable local history of up to 500 recent sales, with filters for pending, synchronized, failed, and cancelled records.
- Cashiers can open a receipt to view its QR code, reference, date, payment method, item lines, discounts, total, and sync error details, and copy the reference.
- The history reads the local database and remains available without a backend connection.

## Manager replenishment and continuity tools

- Added intelligent replenishment estimates using configurable 30/60/90-day sales periods and 7/14/30-day stock coverage targets, with a copyable suggested order.
- Added a continuity screen for backend availability, local sale queue consistency, and optional pending-sale synchronization. It can copy a privacy-conscious diagnostic summary.
- Added dashboard shortcuts and manager navigation for both tools. Calculation assumptions and operational limits are described in [MANAGER_FEATURES.md](MANAGER_FEATURES.md).

## Branding and launch experience

- Added the supplied SyncPOS logo to Flutter assets, Android launch resources, Android adaptive launcher icons, and web app icons.
- Replaced the generic in-app mark with the full supplied SyncPOS wordmark across login, navigation, checkout, and session screens, with a light variant for blue backgrounds. Added a branded Android splash screen and an in-app startup screen shown while the saved session is restored.
- Added a pre-render web loading screen with the full logo; it stays visible until Flutter paints the first frame.
- Updated the application accent palette from teal to the logo's blue and cyan, including the shared brand mark and controls.

## Supporting changes

- Added an ordered local query for recent transactions to support the cashier overview and sales history.
- Updated cashier and manager navigation to expose the new features.
- Updated Windows Flutter plugin registration generated for the current app dependencies.
