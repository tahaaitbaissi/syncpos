# SyncPOS Acceptance Checklist (`QA-SYNC-01` - `QA-SYNC-11`)

> **Origin Note:** `QA-SYNC-01` through `QA-SYNC-11` are a **newly defined project acceptance
> checklist derived directly from the implemented SyncPOS codebase and test suites** (not an
> external pre-existing specification). Statuses reflect verified evidence on the current `main`
> branch: all 11 scenarios are **Verified**. Live E2E tests run against a backend started with the
> `dev` profile in CI (`.github/workflows/e2e.yml`). See
> [Verification Status and Performance](#verification-status-and-performance-task-030) for exact
> commands, counts, and the remaining physical Android target-device verification item tracked in
> issue #5.

---

## QA-SYNC-01 - Authentication & Role-Based Access Control
- **Objective:** Verify valid login issues a JWT + `HttpOnly` refresh cookie and enforces
  `ROLE_MANAGER` vs `ROLE_CASHIER` boundaries.
- **Preconditions:** Backend running with seeded `manager` and `cashier` accounts (`dev`
  profile).
- **Execution Steps:**
  1. `POST /api/v1/auth/login` with valid `cashier` credentials and invalid password.
  2. Call `GET /api/v1/reports/sales` and `POST /api/v1/products` using the cashier JWT.
  3. Call `POST /api/v1/sync/transactions` using a `manager` JWT.
- **Expected Result:** Valid login returns `200` + `access_token` +
  `Set-Cookie: refresh_token=...`; invalid password returns `401`; cross-role requests return
  `403`.
- **Verification Method:** Automated integration tests + API.
- **Existing Tests:**
  - `backend`: `AuthControllerIntegrationTest` (`loginReturnsAccessTokenAndRefreshCookie`,
    `wrongPasswordReturnsGenericUnauthorized`), `CatalogControllerIntegrationTest`
    (`cashierCannotCreateProduct`), `ReportControllerIntegrationTest` (`cashierCannotReadReports`),
    `SyncControllerIntegrationTest` (`managerCannotUseCashierSyncEndpoint`).
  - `app`: `app_test.dart` (`cashier login opens the cashier home`, `manager session opens the
    manager home`).
- **Status:** **Verified**.

---

## QA-SYNC-02 - Seeded Catalogue & Offline Search
- **Objective:** Verify demo categories/products load from the backend under the `dev` profile,
  persist in local SQLite, and remain searchable offline.
- **Preconditions:** Backend started with the `dev` profile (`docker-compose.dev.yml`), so
  `classpath:db/seed/R__seed_demo_data.sql` is applied, and an authenticated session.
- **Execution Steps:**
  1. Refresh catalogue from `GET /api/v1/products` via `CatalogueRepository`.
  2. Disconnect backend and search by product name (`Eau`) and barcode (`4006381333931`).
- **Expected Result:** Seeded products are cached in Drift SQLite and returned offline without
  duplicates; the default (non-`dev`) configuration never loads the demo seed.
- **Verification Method:** Automated integration/repository tests + live demo-seed E2E.
- **Existing Tests:**
  - `backend`: `DemoSeedIntegrationTest`
    (`repeatedSeedExecutionIsIdempotentAndPreservesIntegrity`,
    `demoAccountsAuthenticateAndCatalogueEndpointsServeSeededData`),
    `DevProfileFlywaySeedIntegrationTest`
    (`explicitDevProfileIncludesSeedLocationAndSeedsDemoData`),
    `ProductionFlywaySafetyIntegrationTest` (`defaultProfileDoesNotIncludeSeedLocationOrSeedDemoData`,
    `dockerComposeDoesNotDefaultToDevProfile`), `PersistenceIntegrationTest`
    (`demoSeedIsIdempotentAndReadable`, `demoSeedCanRunTwiceWithoutDuplicatingRows`),
    `CatalogControllerIntegrationTest`.
  - `app`: `catalogue_repository_test.dart` (`full refresh caches the catalogue and supports
    search`, `delta refresh sends updated_since and upserts without duplicates`),
    `local_database_test.dart` (`catalogue search works by name and barcode`),
    `demo_seed_e2e_test.dart` (`Demo manager and cashier login via real API and demo catalogue is
    searchable offline`, reopening file-backed SQLite offline).
- **Status:** **Verified**.

---

## QA-SYNC-03 - Atomic Offline Sale Creation & Receipt Preview
- **Objective:** Verify a cashier can commit a sale offline (via search or barcode/QR scan),
  atomically persisting the sale, line items, local stock decrement, and `sync_queue` entry, and
  preview a receipt with its QR code.
- **Preconditions:** Local SQLite catalogue populated; backend unreachable.
- **Execution Steps:**
  1. Add product `1` (`quantity = 2`) to the cart with optional line/global discount; optionally
     scan a product barcode or `syncpos://product/<barcode>` QR label with the scanner or manual
     code entry.
  2. Commit the sale in `SalePage`.
- **Expected Result:** Sale totals match shared centimes rules, local stock decrements atomically,
  `sync_queue` receives a `PENDING` entry, receipt preview renders with a QR code encoding
  `syncpos://sale/<uuid>`, and unrelated QR codes are rejected by the scanner.
- **Verification Method:** Automated database/widget/unit tests + UI.
- **Existing Tests:**
  - `backend`: `SaleTotalsVectorTest` (`javaTotalsMatchTheSharedSaleVectors`),
    `PersistenceIntegrationTest` (`savesAndReloadsTransactionWithLineItems`).
  - `app`: `local_database_test.dart` (`commits a sale, lines, stock movement and queue entry
    atomically`), `sale_page_test.dart` (`sale page commits the sale and previews a receipt`
    including the receipt QR, `insufficient local stock blocks the receipt`, `sale page fits the
    mobile register layout`), `sale_totals_vectors_test.dart`, `sale_cart_test.dart`,
    `qr_feature_test.dart` (`manual entry returns a normalized product barcode`, `manual entry
    rejects an unrelated code`, `SyncPosQrCode renders a QR image`), `qr_payload_test.dart`
    (`sale receipt QR payload` group, `product QR payload` group).
- **Status:** **Verified**.

---

## QA-SYNC-04 - Local Insufficient-Stock Guard
- **Objective:** Verify local sales cannot exceed available local stock and roll back atomically
  on failure.
- **Preconditions:** Local product has finite `stock_quantity`.
- **Execution Steps:**
  1. Attempt to add quantity above local stock in cart or commit a sale exceeding local stock in
     `LocalSaleDao`.
- **Expected Result:** Cart caps quantity; `LocalSaleDao` rolls back the transaction without
  creating partial rows or receipt.
- **Verification Method:** Automated database & widget tests.
- **Existing Tests:**
  - `app`: `sale_cart_test.dart` (`adds a product and caps quantity at local stock`, `inactive and
    out-of-stock items cannot enter the cart`), `local_database_test.dart` (`insufficient local
    stock rolls the whole sale back`), `sale_page_test.dart` (`insufficient local stock blocks the
    receipt`).
- **Status:** **Verified**.

---

## QA-SYNC-05 - Offline Persistence Across App Restart & 12h Grace Window
- **Objective:** Verify pending offline sales and cached session survive local DB close/reopen
  within the 12-hour offline grace window.
- **Preconditions:** Offline sale committed locally; session cached.
- **Execution Steps:**
  1. Close and reopen the Flutter app / SQLite database while offline.
  2. Verify session restores within 12 hours and expires after 12 hours.
- **Expected Result:** Cached session restores offline within 12 hours; pending `sync_queue` items
  remain intact; after 12 hours, reconnect screen is shown without discarding queued sales.
- **Verification Method:** Automated unit/widget tests + live file-backed E2E.
- **Existing Tests:**
  - `app`: `session_controller_test.dart` (`restore keeps a cached session when offline`,
    `offline window expires after twelve hours`), `app_test.dart` (`expired offline window shows
    the reconnect screen`), `e2e_sync_integration_test.dart` (`E2E-01: cashier login, offline
    sale, app restart, reconnect, sync, report check`, which closes and reopens file-backed
    SQLite and session files on disk), `demo_seed_e2e_test.dart` (reopens file-backed SQLite
    offline and verifies the cached catalogue).
- **Status:** **Verified** (unit/widget tests pass and the live E2E suite passes against a
  dev-profile backend in CI).

---

## QA-SYNC-06 - Reconnect & End-to-End Batch Synchronization
- **Objective:** Verify queued offline sales synchronize to PostgreSQL on reconnect and update
  server stock.
- **Preconditions:** Pending sale in `sync_queue`; backend restored and reachable.
- **Execution Steps:**
  1. Restore backend connectivity (`/actuator/health/readiness` returns `200`).
  2. Run `BatchSyncService` / trigger manual sync in UI.
- **Expected Result:** `POST /api/v1/sync/transactions` returns `ACCEPTED`, local queue marks
  `SYNCED`, and server stock decrements once.
- **Verification Method:** Automated backend integration + Flutter sync unit tests + live
  Flutter-to-Spring Boot E2E.
- **Existing Tests:**
  - `backend`: `OfflineToOnlineE2EIntegrationTest` (`e2e01_loginSyncStockReconciliationAndSalesReport`,
    `e2e02_twoDevicesSellLastUnitConcurrently`, `e2e03_replaySameBatchIsDuplicateWithoutSecondDecrement`,
    `e2e04_expiredJwtReturnsUnauthorizedAndReloginRestoresSync`,
    `e2e05_managerAdjustsStockCashierRefreshesAndSellsUpdatedQuantity`),
    `SyncControllerIntegrationTest` (`acceptsSaleAndReplaysAsDuplicate`).
  - `app`: `batch_sync_service_test.dart` (`applies ACCEPTED, DUPLICATE, REJECTED and RETRY per
    item`, `builds at most 100 transactions per batch`, `does not send a sale that is already
    synced`), `sync_api_test.dart`, `e2e_sync_integration_test.dart` (`E2E-01` through `E2E-05`).
- **Status:** **Verified** (backend integration tests, Flutter unit tests, and live
  Flutter-to-Spring Boot E2E pass in CI).

---

## QA-SYNC-07 - Duplicate Transaction Replay Idempotency (`uuid`)
- **Objective:** Verify replaying a transaction with the same `uuid` never creates duplicate sales
  or double-decrements stock.
- **Preconditions:** A transaction `uuid` was already `ACCEPTED` by the server.
- **Execution Steps:**
  1. Replay `POST /api/v1/sync/transactions` with the same `uuid` sequentially and concurrently.
- **Expected Result:** Server returns `status: "DUPLICATE"` (`summary.duplicate = 1`), database
  enforces unique `uuid`, and stock is unchanged.
- **Verification Method:** Automated integration & schema tests + live E2E + API replay.
- **Existing Tests:**
  - `backend`: `SyncControllerIntegrationTest` (`acceptsSaleAndReplaysAsDuplicate`,
    `concurrentDuplicateIsAcceptedOnce`), `SchemaMigrationIntegrationTest`
    (`databaseRejectsDuplicateTransactionUuid`), `OfflineToOnlineE2EIntegrationTest`
    (`e2e03_replaySameBatchIsDuplicateWithoutSecondDecrement`).
  - `app`: `batch_sync_service_test.dart` (`does not send a sale that is already synced`),
    `e2e_sync_integration_test.dart` (`E2E-03: replaying the same batch returns DUPLICATE with no
    second stock decrement`).
- **Status:** **Verified**.

---

## QA-SYNC-08 - Server Stock Conflict Handling & Manual Retry
- **Objective:** Verify insufficient server stock rejects only the conflicting item
  (`INSUFFICIENT_STOCK`), keeps stock non-negative, and surfaces failed items for manual retry.
- **Preconditions:** Queued sale requests more units than remaining server stock.
- **Execution Steps:**
  1. Submit a batch with a valid item and an insufficient-stock item, plus concurrent last-unit
     requests.
  2. Inspect failed sale in Flutter `SyncPage` and trigger manual retry.
- **Expected Result:** Valid item is `ACCEPTED`; conflicting item is `REJECTED`
  (`INSUFFICIENT_STOCK`), server stock stays `>= 0`, and Flutter keeps the failed sale visible
  for manual retry.
- **Verification Method:** Automated backend integration + Flutter widget/DB tests + live E2E.
- **Existing Tests:**
  - `backend`: `SyncControllerIntegrationTest`
    (`mixedBatchAcceptsValidAndRejectsInsufficientStock`, `concurrentLastUnitIsAcceptedAtMostOnce`),
    `SchemaMigrationIntegrationTest` (`databaseRejectsNegativeStock`),
    `OfflineToOnlineE2EIntegrationTest` (`e2e02_twoDevicesSellLastUnitConcurrently`).
  - `app`: `local_database_test.dart` (`failed sales stay visible and manual retry resets the
    window`), `sync_page_test.dart` (`shows a failed sale and retries it manually`),
    `e2e_sync_integration_test.dart` (`E2E-02: two devices sell the last unit concurrently; one
    accepted, one rejected, stock never negative`).
- **Status:** **Verified**.

---

## QA-SYNC-09 - Manager Stock Adjustment, Reporting & Product QR Labels
- **Objective:** Verify managers can adjust stock with a reason, view stock movements, read
  sales/stock reports, and display a product QR label for the catalogue.
- **Preconditions:** Authenticated `manager` session and existing products/sales.
- **Execution Steps:**
  1. Call `POST /api/v1/products/{id}/stock-adjustments` and
     `GET /api/v1/products/{id}/stock-movements`.
  2. Open `ManagerReportsPage` (`GET /api/v1/reports/sales`, `GET /api/v1/reports/stock`).
  3. In `ManagerCataloguePage`, select **Afficher le QR code** for a product and open the
     **Étiquette QR** dialog encoding `syncpos://product/<barcode>`.
- **Expected Result:** Stock ledger records the adjustment, negative adjustments below 0 return
  `422`, reports aggregate totals accurately, and the manager catalogue renders the product QR
  label.
- **Verification Method:** Automated integration & widget tests.
- **Existing Tests:**
  - `backend`: `StockControllerIntegrationTest` (`managerCanAdjustStockAndReadLedger`,
    `insufficientStockReturns422AndKeepsStock`), `ReportControllerIntegrationTest`
    (`managerCanReadSalesAndStockReports`), `ReportServiceIntegrationTest`.
  - `app`: `manager_pages_test.dart` (`manager stock adjusts with a reason`, `manager catalogue
    shows the product QR label`, `manager catalogue lists categories and products`),
    `manager_reports_test.dart` (`manager reports render totals, rows and stock`),
    `qr_payload_test.dart` (`product QR payload` group).
- **Status:** **Verified**.

---

## QA-SYNC-10 - Refresh Token Rotation, Single-Flight 401 & Queue Preservation
- **Objective:** Verify expired access tokens trigger a single-flight refresh, rotate refresh
  tokens, reject replay, preserve queued offline sales on refresh failure, and work in Flutter Web
  with credentialed `BrowserClient` requests.
- **Preconditions:** Active session with refresh cookie/token and pending offline sale in
  `sync_queue`.
- **Execution Steps:**
  1. Send concurrent API requests with an expired access token.
  2. Replay an old refresh token on `/api/v1/auth/refresh`.
  3. Trigger `BatchSyncService.syncPending()` when refresh fails with `401`.
  4. Run the Flutter Web client and confirm refresh cookies are stored and sent via
     `BrowserClient()..withCredentials = true`.
- **Expected Result:** One refresh call executes; old refresh token replay is rejected; failed
  refresh throws `401` once (no loop) and preserves `sync_queue`; Flutter Web sends/stores the
  `HttpOnly` refresh cookie with credentials enabled.
- **Verification Method:** Automated backend integration + Flutter `HttpServer` integration tests
  + Flutter Web `BrowserClient` runtime verification.
- **Existing Tests:**
  - `backend`: `AuthControllerIntegrationTest` (`refreshRotatesAndRejectsReplay`),
    `SecurityHardeningIntegrationTest` (`corsAllowsConfiguredOriginAndRejectsUnconfiguredOrigin`,
    `corsRejectsWildcardAndEmptyOriginsAtStartup`).
  - `app`: `security_hardening_test.dart` (`ApiClient sends X-Request-Id, captures refresh cookie,
    and coalesces concurrent 401 refreshes`, `Failed refresh throws 401 once (no loop) and
    preserves BatchSyncService offline queue`), `batch_sync_service_test.dart` (`401 pauses
    without changing the queue`); `lib/core/api/http_client_factory_web.dart` builds
    `BrowserClient()..withCredentials = true`.
- **Status:** **Verified** (native Dart VM, backend security hardening tests, and Flutter Web
  `BrowserClient` runtime verification in the browser).

---

## QA-SYNC-11 - Session Logout, Revocation & Real Backend Reachability
- **Objective:** Verify logout revokes the server refresh token, clears local session storage, and
  `ServerReachability` reflects `/actuator/health/readiness`.
- **Preconditions:** Authenticated session; backend running.
- **Execution Steps:**
  1. Probe `/actuator/health/readiness` when `UP`, when `REFUSING_TRAFFIC` (`503`), and when
     unreachable.
  2. Call `SessionController.logout()` (`POST /api/v1/auth/logout`).
- **Expected Result:** `ServerReachability` distinguishes `reachable`, `unhealthy`, and
  `unreachable`; logout revokes refresh token on server and clears `SessionStore`; liveness and
  readiness probes behave as configured and `X-Request-Id` is propagated.
- **Verification Method:** Automated integration tests.
- **Existing Tests:**
  - `backend`: `AuthControllerIntegrationTest` (`logoutRevokesRefreshToken`),
    `SecurityHardeningIntegrationTest`
    (`healthLivenessAndReadinessReflectApplicationAndAvailabilityState`,
    `requestIdIsGeneratedValidatedPropagatedAndIsolatedConcurrently`,
    `sensitiveCredentialsTokensAndCookiesNeverAppearInLogs`,
    `openApiDocsEndpointReturnsValidOpenApiSpec`).
  - `app`: `security_hardening_test.dart` (`SessionController.logout sends refresh cookie, clears
    SessionStore, and revokes session`, `ServerReachability distinguishes reachable, unhealthy,
    and unreachable states`), `session_controller_test.dart` (`logout clears local state even
    when the API is offline`).
- **Status:** **Verified**.

---

## QR & Barcode Feature Coverage

- **Product labels:** `ManagerCataloguePage` opens an **Étiquette QR** dialog rendering
  `syncpos://product/<barcode>` via `SyncPosQrCode`
  (`manager_pages_test.dart`, `qr_payload_test.dart`).
- **Scanner:** `BarcodeScannerPage` scans product barcodes and product QR labels with the device
  camera, normalizes `syncpos://product/<barcode>`, plain barcodes and `barcode`/`code` query
  URLs, rejects sale receipts and unrelated URLs, and provides manual entry fallback
  (`qr_feature_test.dart`, `qr_payload_test.dart`, `sale_page_test.dart`).
- **Receipt QR:** The offline receipt preview renders a QR code encoding `syncpos://sale/<uuid>`
  (`sale_page_test.dart`, `qr_payload_test.dart`).

---

## Verification Status and Performance (TASK-030)

### Normal suites

- **Backend:** `cd backend` then `./mvnw -B verify` (Windows: `.\mvnw.cmd -B verify`) reports
  **63 tests, 1 skipped**. The skipped test is `enforceOfficialBackendLatencyTargets`, which is
  opt-in via `-Dperf.enforce=true`.
- **Flutter (non-E2E):** `cd app` then `flutter test --exclude-tags e2e` reports **55 tests**
  (CI `.github/workflows/flutter.yml` also runs `flutter analyze`). E2E tests are tagged `e2e` and
  excluded from this normal run.
- **Live E2E:** with the backend running under the `dev` profile on port `8080`, set
  `SYNCPOS_E2E_URL=http://localhost:8080` (the test default fallback is
  `http://localhost:8085`), then run:
  ```powershell
  cd app
  flutter test -t e2e test/e2e_sync_integration_test.dart test/demo_seed_e2e_test.dart
  ```

### Enforced performance commands

- **Backend enforced latency target** (100-transaction batch sync and duplicate replay each
  `< 2000 ms`, plus SQL statement gates):
  ```powershell
  cd backend
  ./mvnw -B test -Dtest=PerformanceVerificationIntegrationTest#enforceOfficialBackendLatencyTargets -Dperf.enforce=true
  ```
  Windows equivalent: `.\mvnw.cmd -B test -Dtest=PerformanceVerificationIntegrationTest#enforceOfficialBackendLatencyTargets -Dperf.enforce=true`.
  The SQL gates are `sync <= 905`, `replay <= 205`, `sales report <= 2`, `stock report <= 1`
  prepared statements. TASK-030 measured `902/202/2/1` against those gates. The normal
  `measureSyncBatchReplayReportsCatalogueAndAuthPerformance` test always asserts the SQL gates;
  only the wall-clock latency assertions require `-Dperf.enforce=true`.
- **Flutter enforced performance target** (file-backed SQLite local sale p50/p95/p99, search,
  and 100-transaction batch sync; enforces local sale p95 `< 50 ms`):
  ```powershell
  cd app
  flutter test --dart-define=ENFORCE_PERF=true test/performance_verification_test.dart
  ```
  Without `--dart-define=ENFORCE_PERF=true` the test prints `PERF_FLUTTER` metrics and checks that
  all 100 queued transactions are accepted, but only enforces the p95 threshold when the define is
  `true`.

### Remaining verification

- **Physical Android target-device p95 latency has not been measured.** It remains a documented
  remaining verification item tracked in issue #5; CI/desktop/TASK-030 measurements are not a
  substitute for measurement on the physical Android target device.
