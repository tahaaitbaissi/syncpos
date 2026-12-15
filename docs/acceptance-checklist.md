# SyncPOS Acceptance Checklist (`QA-SYNC-01` â€“ `QA-SYNC-11`)

> **Origin Note:** `QA-SYNC-01` through `QA-SYNC-11` are a **newly defined project acceptance checklist derived directly from the implemented SyncPOS codebase and test suites** (not an external pre-existing specification). Statuses reflect verified evidence on the current branch (`feat/issue-3-security-hardening`) and clearly note dependencies on unmerged PRs (**PR #6**, **PR #7**, **PR #8**).

---

## QA-SYNC-01 â€” Authentication & Role-Based Access Control
- **Objective:** Verify valid login issues a JWT + `HttpOnly` refresh cookie and enforces `ROLE_MANAGER` vs `ROLE_CASHIER` boundaries.
- **Preconditions:** Backend running with seeded `manager` and `cashier` accounts.
- **Execution Steps:**
  1. `POST /api/v1/auth/login` with valid `cashier` credentials and invalid password.
  2. Call `GET /api/v1/reports/sales` and `POST /api/v1/products` using the cashier JWT.
  3. Call `POST /api/v1/sync/transactions` using a `manager` JWT.
- **Expected Result:** Valid login returns `200` + `access_token` + `Set-Cookie: refresh_token=...`; invalid password returns `401`; cross-role requests return `403`.
- **Verification Method:** Automated integration tests + API.
- **Existing Tests:**
  - `backend`: `AuthControllerIntegrationTest` (`loginReturnsAccessTokenAndRefreshCookie`, `wrongPasswordReturnsGenericUnauthorized`), `CatalogControllerIntegrationTest` (`cashierCannotCreateProduct`), `ReportControllerIntegrationTest` (`cashierCannotReadReports`), `SyncControllerIntegrationTest` (`managerCannotUseCashierSyncEndpoint`).
  - `app`: `app_test.dart` (`cashier login opens the cashier home`, `manager session opens the manager home`).
- **Status:** **Verified** (all listed tests pass in `./mvnw -B verify` 48/48 and `flutter test` 54/54).

---

## QA-SYNC-02 â€” Seeded Catalogue & Offline Search
- **Objective:** Verify demo categories/products load from the backend, persist in local SQLite, and remain searchable offline.
- **Preconditions:** Seeded database (`R__seed_demo_data.sql`) and authenticated session.
- **Execution Steps:**
  1. Refresh catalogue from `GET /api/v1/products` via `CatalogueRepository`.
  2. Disconnect backend and search by product name (`Eau`) and barcode (`4006381333931`).
- **Expected Result:** Seeded products are cached in Drift SQLite and returned offline without duplicates.
- **Verification Method:** Automated repository/database tests + UI.
- **Existing Tests:**
  - `backend`: `PersistenceIntegrationTest` (`demoSeedIsIdempotentAndReadable`, `demoSeedCanRunTwiceWithoutDuplicatingRows`), `CatalogControllerIntegrationTest`.
  - `app`: `catalogue_repository_test.dart` (`full refresh caches the catalogue and supports search`, `delta refresh sends updated_since and upserts without duplicates`), `local_database_test.dart` (`catalogue search works by name and barcode`).
- **Status:** **Verified** (unit/integration tests pass; **PR #7** adds dedicated `DemoSeedIntegrationTest` and `demo_seed_e2e_test.dart` when merged).

---

## QA-SYNC-03 â€” Atomic Offline Sale Creation & Receipt Preview
- **Objective:** Verify a cashier can commit a sale offline, atomically persisting the sale, line items, local stock decrement, and `sync_queue` entry.
- **Preconditions:** Local SQLite catalogue populated; backend unreachable.
- **Execution Steps:**
  1. Add product `1` (`quantity = 2`) to the cart with optional line/global discount.
  2. Commit the sale in `SalePage`.
- **Expected Result:** Sale totals match shared centimes rules, local stock decrements atomically, `sync_queue` receives a `PENDING` entry, and receipt preview renders.
- **Verification Method:** Automated database/widget tests + UI.
- **Existing Tests:**
  - `backend`: `SaleTotalsVectorTest` (`javaTotalsMatchTheSharedSaleVectors`), `PersistenceIntegrationTest` (`savesAndReloadsTransactionWithLineItems`).
  - `app`: `local_database_test.dart` (`commits a sale, lines, stock movement and queue entry atomically`), `sale_page_test.dart` (`sale page commits the sale and previews a receipt`), `sale_totals_vectors_test.dart`, `sale_cart_test.dart`.
- **Status:** **Verified**.

---

## QA-SYNC-04 â€” Local Insufficient-Stock Guard
- **Objective:** Verify local sales cannot exceed available local stock and roll back atomically on failure.
- **Preconditions:** Local product has finite `stock_quantity`.
- **Execution Steps:**
  1. Attempt to add quantity above local stock in cart or commit a sale exceeding local stock in `LocalSaleDao`.
- **Expected Result:** Cart caps quantity; `LocalSaleDao` rolls back the transaction without creating partial rows or receipt.
- **Verification Method:** Automated database & widget tests.
- **Existing Tests:**
  - `app`: `sale_cart_test.dart` (`adds a product and caps quantity at local stock`, `inactive and out-of-stock items cannot enter the cart`), `local_database_test.dart` (`insufficient local stock rolls the whole sale back`), `sale_page_test.dart` (`insufficient local stock blocks the receipt`).
- **Status:** **Verified**.

---

## QA-SYNC-05 â€” Offline Persistence Across App Restart & 12h Grace Window
- **Objective:** Verify pending offline sales and cached session survive local DB close/reopen within the 12-hour offline grace window.
- **Preconditions:** Offline sale committed locally; session cached.
- **Execution Steps:**
  1. Close and reopen the Flutter app / SQLite database while offline.
  2. Verify session restores within 12 hours and expires after 12 hours.
- **Expected Result:** Cached session restores offline within 12 hours; pending `sync_queue` items remain intact; after 12 hours, reconnect screen is shown without discarding queued sales.
- **Verification Method:** Automated unit/widget tests + manual/E2E persistence test.
- **Existing Tests:**
  - `app`: `session_controller_test.dart` (`restore keeps a cached session when offline`, `offline window expires after twelve hours`), `app_test.dart` (`expired offline window shows the reconnect screen`).
  - **PR #6** (pending merge): `e2e_sync_integration_test.dart` covers persistent file-backed SQLite reopen against live backend.
- **Status:** **Partially verified** (in-memory/unit tests pass on current branch; full file-backed SQLite reopen + live backend E2E awaits PR #6 merge or manual runbook execution).

---

## QA-SYNC-06 â€” Reconnect & End-to-End Batch Synchronization
- **Objective:** Verify queued offline sales synchronize to PostgreSQL on reconnect and update server stock.
- **Preconditions:** Pending sale in `sync_queue`; backend restored and reachable.
- **Execution Steps:**
  1. Restore backend connectivity (`/actuator/health/readiness` returns `200`).
  2. Run `BatchSyncService` / trigger manual sync in UI.
- **Expected Result:** `POST /api/v1/sync/transactions` returns `ACCEPTED`, local queue marks `SYNCED`, and server stock decrements once.
- **Verification Method:** Automated backend integration + Flutter sync tests + E2E.
- **Existing Tests:**
  - `backend`: `SyncControllerIntegrationTest` (`acceptsSaleAndReplaysAsDuplicate`).
  - `app`: `batch_sync_service_test.dart` (`applies ACCEPTED, DUPLICATE, REJECTED and RETRY per item`, `builds at most 100 transactions per batch`), `sync_api_test.dart`.
  - **PR #6** (pending merge): `e2e_sync_integration_test.dart`.
- **Status:** **Partially verified** (backend integration and Flutter unit tests pass; live Flutter-to-Spring Boot E2E is in unmerged PR #6).

---

## QA-SYNC-07 â€” Duplicate Transaction Replay Idempotency (`uuid`)
- **Objective:** Verify replaying a transaction with the same `uuid` never creates duplicate sales or double-decrements stock.
- **Preconditions:** A transaction `uuid` was already `ACCEPTED` by the server.
- **Execution Steps:**
  1. Replay `POST /api/v1/sync/transactions` with the same `uuid` sequentially and concurrently.
- **Expected Result:** Server returns `status: "DUPLICATE"` (`summary.duplicate = 1`), database enforces unique `uuid`, and stock is unchanged.
- **Verification Method:** Automated integration & schema tests + API replay.
- **Existing Tests:**
  - `backend`: `SyncControllerIntegrationTest` (`acceptsSaleAndReplaysAsDuplicate`, `concurrentDuplicateIsAcceptedOnce`), `SchemaMigrationIntegrationTest` (`databaseRejectsDuplicateTransactionUuid`).
  - `app`: `batch_sync_service_test.dart` (`does not send a sale that is already synced`).
- **Status:** **Verified**.

---

## QA-SYNC-08 â€” Server Stock Conflict Handling & Manual Retry
- **Objective:** Verify insufficient server stock rejects only the conflicting item (`INSUFFICIENT_STOCK`), keeps stock non-negative, and surfaces failed items for manual retry.
- **Preconditions:** Queued sale requests more units than remaining server stock.
- **Execution Steps:**
  1. Submit a batch with a valid item and an insufficient-stock item, plus concurrent last-unit requests.
  2. Inspect failed sale in Flutter `SyncPage` and trigger manual retry.
- **Expected Result:** Valid item is `ACCEPTED`; conflicting item is `REJECTED` (`INSUFFICIENT_STOCK`), server stock stays `>= 0`, and Flutter keeps the failed sale visible for manual retry.
- **Verification Method:** Automated backend integration + Flutter widget/DB tests.
- **Existing Tests:**
  - `backend`: `SyncControllerIntegrationTest` (`mixedBatchAcceptsValidAndRejectsInsufficientStock`, `concurrentLastUnitIsAcceptedAtMostOnce`), `SchemaMigrationIntegrationTest` (`databaseRejectsNegativeStock`).
  - `app`: `local_database_test.dart` (`failed sales stay visible and manual retry resets the window`), `sync_page_test.dart` (`shows a failed sale and retries it manually`).
- **Status:** **Verified**.

---

## QA-SYNC-09 â€” Manager Stock Adjustment & Reporting
- **Objective:** Verify managers can adjust stock with a reason, view stock movements, and read sales/stock reports.
- **Preconditions:** Authenticated `manager` session and existing products/sales.
- **Execution Steps:**
  1. Call `POST /api/v1/products/{id}/stock-adjustments` and `GET /api/v1/products/{id}/stock-movements`.
  2. Open `ManagerReportsPage` (`GET /api/v1/reports/sales`, `GET /api/v1/reports/stock`).
- **Expected Result:** Stock ledger records the adjustment, negative adjustments below 0 return `422`, and reports aggregate totals accurately.
- **Verification Method:** Automated integration & widget tests.
- **Existing Tests:**
  - `backend`: `StockControllerIntegrationTest` (`managerCanAdjustStockAndReadLedger`, `insufficientStockReturns422AndKeepsStock`), `ReportControllerIntegrationTest` (`managerCanReadSalesAndStockReports`), `ReportServiceIntegrationTest`.
  - `app`: `manager_pages_test.dart` (`manager stock adjusts with a reason`), `manager_reports_test.dart` (`manager reports render totals, rows and stock`).
- **Status:** **Verified**.

---

## QA-SYNC-10 â€” Refresh Token Rotation, Single-Flight 401 & Queue Preservation
- **Objective:** Verify expired access tokens trigger a single-flight refresh, rotate refresh tokens, reject replay, and preserve queued offline sales on refresh failure.
- **Preconditions:** Active session with refresh cookie/token and pending offline sale in `sync_queue`.
- **Execution Steps:**
  1. Send concurrent API requests with an expired access token.
  2. Replay an old refresh token on `/api/v1/auth/refresh`.
  3. Trigger `BatchSyncService.syncPending()` when refresh fails with `401`.
- **Expected Result:** One refresh call executes; old refresh token replay is rejected; failed refresh throws `401` once (no loop) and preserves `sync_queue`.
- **Verification Method:** Automated backend integration + Flutter `HttpServer` integration tests.
- **Existing Tests:**
  - `backend`: `AuthControllerIntegrationTest` (`refreshRotatesAndRejectsReplay`).
  - `app`: `security_hardening_test.dart` (`ApiClient sends X-Request-Id, captures refresh cookie, and coalesces concurrent 401 refreshes`, `Failed refresh throws 401 once (no loop) and preserves BatchSyncService offline queue`), `batch_sync_service_test.dart` (`401 pauses without changing the queue`).
- **Status:** **Verified** (native Dart VM & backend; Flutter Web `BrowserClient` credentials still require browser runtime verification).

---

## QA-SYNC-11 â€” Session Logout, Revocation & Real Backend Reachability
- **Objective:** Verify logout revokes the server refresh token, clears local session storage, and `ServerReachability` reflects `/actuator/health/readiness`.
- **Preconditions:** Authenticated session; backend running.
- **Execution Steps:**
  1. Probe `/actuator/health/readiness` when `UP`, when `REFUSING_TRAFFIC` (`503`), and when unreachable.
  2. Call `SessionController.logout()` (`POST /api/v1/auth/logout`).
- **Expected Result:** `ServerReachability` distinguishes `reachable`, `unhealthy`, and `unreachable`; logout revokes refresh token on server and clears `SessionStore`.
- **Verification Method:** Automated integration tests.
- **Existing Tests:**
  - `backend`: `AuthControllerIntegrationTest` (`logoutRevokesRefreshToken`), `SecurityHardeningIntegrationTest` (`healthLivenessAndReadinessReflectApplicationAndAvailabilityState`).
  - `app`: `security_hardening_test.dart` (`SessionController.logout sends refresh cookie, clears SessionStore, and revokes session`, `ServerReachability distinguishes reachable, unhealthy, and unreachable states`), `session_controller_test.dart` (`logout clears local state even when the API is offline`).
- **Status:** **Verified**.
