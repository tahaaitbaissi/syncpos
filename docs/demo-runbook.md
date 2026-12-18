# SyncPOS Local Demo Runbook

> **Scope:** Verified against the current `main` branch of the SyncPOS repository
> (`tahaaitbaissi/syncpos`), including the `dev`-profile demo seed, security hardening
> (`X-Request-Id`, health probes, CORS), live E2E tests, QR features, and performance
> verification.

---

## 1. Prerequisites

- **Docker Desktop** (Docker Engine + Docker Compose v2)
- **Java 21** (for running `./mvnw` / `.\mvnw.cmd` locally outside Docker)
- **Flutter SDK** (for running the Flutter client and `flutter test`)
- **HTTP client** (`curl` or PowerShell `Invoke-RestMethod`) for optional API replay demos

---

## 2. Environment Configuration

1. Copy `.env.example` to `.env` (`.env` is gitignored):
   ```powershell
   Copy-Item .env.example .env
   ```
2. Edit `.env` and replace the placeholder values:
   - `POSTGRES_DB=syncpos`
   - `POSTGRES_USER=syncpos`
   - `POSTGRES_PASSWORD=<choose-local-db-password>`
   - `SYNCPOS_JWT_SECRET=<at-least-32-random-characters>` (for example, output of `openssl rand -base64 32`)
   - `SYNCPOS_AUTH_COOKIE_SECURE=false` (keep `false` only for local HTTP; use `true` behind HTTPS)
   - `SYNCPOS_CORS_ALLOWED_ORIGINS=http://localhost:3000,http://localhost:8090`

> **Never commit `.env` or paste real secrets/tokens into documentation.**

---

## 3. Starting the Backend and Database

### Production-safe startup (no demo data)

```powershell
docker compose up -d --build
```

- Starts `syncpos-postgres` (`postgres:16-alpine`) and `syncpos-backend` (`8080:8080`).
- Flyway applies only `V1`-`V7` from `classpath:db/migration`.
- The `dev` Spring profile is **not** active, so `classpath:db/seed` is not loaded and no demo
  accounts or catalogue rows are created. This is the correct default for production-like runs.
- The Compose backend healthcheck probes `http://127.0.0.1:8080/actuator/health/readiness` and
  waits for the container to become healthy.

### Demo / local development startup (dev profile with demo seed)

```powershell
docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d --build
```

- `docker-compose.dev.yml` sets `SPRING_PROFILES_ACTIVE=dev` on the backend service.
- `application-dev.yml` adds `classpath:db/seed` to the Flyway locations, so the repeatable,
  idempotent `backend/src/main/resources/db/seed/R__seed_demo_data.sql` is applied after the
  versioned migrations.
- Use this command for the demo accounts, the walkthrough below, and the live E2E tests.
- `docker compose up -d --build` alone does **not** load the demo seed.

### Alternative: Run backend directly with Maven (local Postgres running)

```powershell
cd backend
$env:SPRING_PROFILES_ACTIVE="dev"
.\mvnw.cmd spring-boot:run
```

Set `SPRING_PROFILES_ACTIVE=dev` to load the demo seed data; omit it to run without demo data.

---

## 4. Starting the Flutter Application

From `app/`:

```powershell
cd app
flutter pub get
flutter run -d chrome --web-port 8090 --dart-define=API_BASE_URL=http://localhost:8080
```

- `http://localhost:8090` is included in `SYNCPOS_CORS_ALLOWED_ORIGINS` by default.
- For an Android emulator targeting the host machine, pass
  `--dart-define=API_BASE_URL=http://10.0.2.2:8080`.
- Optional terminal identifier override: `--dart-define=SYNCPOS_DEVICE_ID=POS-LOCAL-01`.
- On supported mobile platforms the register scanner uses the device camera (Android camera
  permission is declared in `AndroidManifest.xml`); where the camera is unavailable, the scanner
  screen offers manual barcode/QR entry.

---

## 5. Health & Readiness Verification

```powershell
curl.exe -i http://localhost:8080/actuator/health
curl.exe -i http://localhost:8080/actuator/health/liveness
curl.exe -i http://localhost:8080/actuator/health/readiness
```

- `/actuator/health` returns `200 OK` with `{"status":"UP","groups":["liveness","readiness"]}`
  (`show-details: never` hides component details).
- `/actuator/health/liveness` checks the application liveness state and returns
  `{"status":"UP"}`.
- `/actuator/health/readiness` includes the application readiness state **and the database**;
  it returns `200 OK` when ready and `503 Service Unavailable` when the app is refusing traffic
  or the database is unavailable.
- Every response carries an `X-Request-Id` header: a well-formed incoming value
  (`^[A-Za-z0-9._-]{1,64}$`) is echoed unchanged, otherwise a fresh UUID is generated. The
  value is also bound to the backend log MDC key `requestId`.
- The Compose backend healthcheck probes `/actuator/health/readiness`.
- Optional API docs are exposed at `/v3/api-docs` and `/swagger-ui.html`.

---

## 6. Demo Data & Demo Accounts

Loaded from `backend/src/main/resources/db/seed/R__seed_demo_data.sql` only when the `dev`
profile is active (see Section 3). The local-only demo password for both accounts is documented
in the seed file's header comment; supply it interactively as `$DEMO_PASSWORD` during local demos.

- **Users**:
  - `manager` - *Nadia El Fassi* (`ROLE_MANAGER`)
  - `cashier` - *Karim Bennani* (`ROLE_CASHIER`)
- **Categories**:
  - `1`: `Boissons` (*Boissons fraîches et eaux*)
  - `2`: `Épicerie` (*Produits d'épicerie*)
- **Products**:
  - `1`: `Eau minérale 1.5L` (`4006381333931`, price `6.50`, stock `48`)
  - `2`: `Jus d'orange 1L` (`5901234123457`, price `12.00`, stock `24`)
  - `3`: `Huile d'olive 1L` (`9780201379624`, price `85.00`, stock `12`)
  - `4`: `Sucre 1kg` (`8801234567893`, price `11.50`, stock `30`)

The seed is repeatable and idempotent, aligns identity sequences, and fails loudly if fixed demo
IDs conflict with existing data (`DemoSeedIntegrationTest`).

---

## 7. Complete Cashier / Manager Demonstration

1. **Manager Login & Catalogue/Reports**:
   - Sign in as `manager` in the Flutter app (or `POST /api/v1/auth/login`).
   - Open **Catalogue** and **Stock** to view the seeded categories/products and adjust stock
     (e.g., `POST /api/v1/products/1/stock-adjustments`).
   - From the catalogue, select **Afficher le QR code** on a product to open its **Étiquette QR**
     dialog, which renders a product QR label encoding `syncpos://product/<barcode>`.
   - Open **Rapports** (`GET /api/v1/reports/sales`, `GET /api/v1/reports/stock`) to inspect
     sales and stock totals.
   - Sign out (`POST /api/v1/auth/logout`).
2. **Cashier Login & Catalogue Cache**:
   - Sign in as `cashier`.
   - The app fetches the catalogue from `GET /api/v1/products` and caches it in local Drift
     SQLite (`CatalogueRepository`).

---

## 8. Offline Sale Demonstration

1. Stop only the backend container so the client is genuinely offline:
   ```powershell
   docker compose stop backend
   ```
2. In the Flutter cashier view:
   - Search product `1` (`Eau minérale 1.5L`, barcode `4006381333931`) from the cached local
     SQLite catalogue, or use the scanner button (**Scanner un code**) to scan a product barcode
     or `syncpos://product/<barcode>` QR label. Manual code entry is available as a fallback.
   - Add quantity `2` to the cart and commit the sale.
3. Observe:
   - Local Drift SQLite (`LocalSaleDao`) atomically records the sale, line items, local stock
     decrement (`48` -> `46`), and a pending entry in `sync_queue` under a client-generated UUID v4.
   - A receipt preview is generated immediately offline and includes a receipt QR code encoding
     `syncpos://sale/<uuid>`.
   - `ServerReachability` reports `unreachable` and the sync status badge displays **Hors ligne**
     with pending count `1`.

---

## 9. Reconnection and Synchronization

1. Restart the backend container:
   ```powershell
   docker compose start backend
   ```
2. Wait for `/actuator/health/readiness` to return `200 OK`.
3. Trigger synchronization in the Flutter **Synchronisation** view (or wait for the periodic sync
   loop).
4. Observe:
   - `BatchSyncService` sends `POST /api/v1/sync/transactions` with the queued `uuid`.
   - Server returns `ACCEPTED`, marks the local queue item `SYNCED`, and updates server stock
     (`46`).
   - Manager **Rapports** now reflects the synchronized sale.

### Automated E2E alternative (live backend required)

The E2E tests exist on `main` and run against a live backend started with the `dev` profile:

- `app/test/e2e_sync_integration_test.dart` (`E2E-01` through `E2E-05`)
- `app/test/demo_seed_e2e_test.dart` (demo manager/cashier login and offline catalogue)

```powershell
cd app
$env:SYNCPOS_E2E_URL="http://localhost:8080"
flutter test -t e2e test/e2e_sync_integration_test.dart test/demo_seed_e2e_test.dart
```

- Set `SYNCPOS_E2E_URL=http://localhost:8080` when the backend runs on port `8080`; the tests'
  default fallback is `http://localhost:8085`.
- CI (`.github/workflows/e2e.yml`) starts the backend with `SPRING_PROFILES_ACTIVE=dev` and
  runs both E2E files.
- The E2E tests create products/transactions in the live database; reset the demo stack
  afterwards (Section 12) if you need a clean seeded state.

---

## 10. Duplicate Transaction Replay (Optional API Demo)

Replaying the exact same `uuid` (`client_tx_id` concept in `SyncTransactionRequest.uuid`)
demonstrates server-side idempotency:

1. Obtain a cashier bearer token into `$TOKEN` (never hardcode tokens):
   ```powershell
   $login = Invoke-RestMethod -Method Post -Uri "http://localhost:8080/api/v1/auth/login" `
     -ContentType "application/json" `
     -Body '{"username":"cashier","password":"<DEMO_PASSWORD>"}'
   $TOKEN = $login.access_token
   ```
2. Send a sale batch with a fixed `uuid`:
   ```powershell
   $txId = [guid]::NewGuid().ToString()
   $payload = @{
     device_id = "POS-DEMO-01"
     sync_timestamp = (Get-Date).ToUniversalTime().ToString("o")
     transactions = @(@{
       uuid = $txId
       client_created_at = (Get-Date).ToUniversalTime().ToString("o")
       reported_total_amount = 13.00
       global_discount_amount = 0.00
       payment_method = "CASH"
       line_items = @(@{
         product_id = 1
         quantity = 2
         unit_price = 6.50
         discount_amount = 0.00
       })
     })
   } | ConvertTo-Json -Depth 6

   Invoke-RestMethod -Method Post -Uri "http://localhost:8080/api/v1/sync/transactions" `
     -Headers @{ Authorization = "Bearer $TOKEN" } -ContentType "application/json" -Body $payload
   ```
   First response: item `status` is `"ACCEPTED"`.
3. Replay the **exact same** `$payload` a second time:
   Second response: item `status` is `"DUPLICATE"`, `summary.duplicate` is `1`, and product `1`
   stock is **not** decremented again.

---

## 11. Stock Conflict Demonstration (Optional API Demo)

Submit a new transaction `uuid` whose `quantity` exceeds remaining server stock (e.g.,
`quantity = 999` on product `1`):

- Expected response: HTTP `200 OK` batch envelope with item `status = "REJECTED"`,
  `error_code = "INSUFFICIENT_STOCK"`, `retryable = false`, and `summary.rejected = 1`.
- Product `1` stock on the server remains unchanged.
- In the Flutter UI, failed/rejected sales remain visible in the **Synchronisation** /
  **Échecs** screen for review or manual retry after stock is replenished.

---

## 12. Database and Local Application Reset

> **WARNING - DATA DELETION:** `docker compose down -v` permanently deletes the
> `syncpos-pgdata` PostgreSQL volume and all database records created since startup.

1. Reset backend and database to a clean seeded demo state:
   ```powershell
   docker compose down -v
   docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d --build
   ```
   To reset to a production-safe, unseeded database instead, run `docker compose up -d --build`
   without the dev override after `docker compose down -v`.
2. Reset Flutter local state (if running Chrome/web, clear site storage/IndexedDB for
   `http://localhost:8090`; if running desktop/mobile, uninstall or clear app data / local SQLite
   DB).

---

## 13. Troubleshooting

| Symptom | Likely Cause | Resolution |
| --- | --- | --- |
| Backend fails on startup with JWT secret error | `SYNCPOS_JWT_SECRET` missing or `< 32` chars | Set a 32+ char random value in `.env`. |
| `403` / CORS error from Flutter Web | Origin not in `SYNCPOS_CORS_ALLOWED_ORIGINS` | Run Chrome on port `8090` or add the origin to `.env` (no `*` wildcards; wildcard/empty origins are rejected at startup). |
| Refresh cookie not stored on `http://localhost` | `SYNCPOS_AUTH_COOKIE_SECURE=true` over plain HTTP | Set `SYNCPOS_AUTH_COOKIE_SECURE=false` in `.env` for local HTTP only. |
| Demo login fails (`manager`/`cashier` missing) | `dev` profile not active, so `classpath:db/seed` was not loaded | Start demo with `docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d --build` (or set `SPRING_PROFILES_ACTIVE=dev` for Maven runs). Plain `docker compose up -d --build` is production-safe and does not seed demo data. |
| Backend container stays `unhealthy` / readiness returns `503` | Database unavailable or application refusing traffic | Check `docker compose ps` and `docker compose logs postgres backend`; wait for `/actuator/health/readiness` to return `200 OK`. Compose's backend healthcheck probes readiness. |
| Correlating API errors in logs | Need request trace across client and server | Copy `X-Request-Id` from the HTTP response header and grep backend logs (`[%X{requestId:-none}]`). A missing/invalid client id is replaced by a generated UUID. |
| Live E2E tests fail to connect | Tests expect a live dev-seeded backend; default URL is `http://localhost:8085` | Start the backend with the dev override and run with `$env:SYNCPOS_E2E_URL="http://localhost:8080"` when it listens on `8080`. |
| QR scanner shows no camera preview | Camera unavailable/unsupported or permission denied | Grant camera permission on Android, or enter the barcode / `syncpos://product/<barcode>` code manually in the scanner screen. |
| Port `8080`, `8090`, or `5432` already in use | Existing local process or container | Stop conflicting service or override `SERVER_PORT` / `--web-port`. |
