# SyncPOS Local Demo Runbook

> **Scope & Branch Note:** This runbook is verified against the SyncPOS repository (`tahaaitbaissi/syncpos`). Where behavior depends on open, unmerged pull requests (**PR #6**, **PR #7**, **PR #8**), those differences are explicitly marked.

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

### On current `main`
```powershell
docker compose up -d --build
```
- Starts `syncpos-postgres` (`postgres:16-alpine`) and `syncpos-backend` (`8080:8080`).
- Flyway automatically applies `V1`â€“`V7` and `R__seed_demo_data.sql` from `classpath:db/migration`.

### If **PR #7** (idempotent dev seed isolation) is merged
Demo seed data moves to `classpath:db/seed` under the `dev` Spring profile (`docker-compose.dev.yml`), so `docker compose up -d` alone will **not** seed demo accounts. Start with the dev override:
```powershell
docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d --build
```

### Alternative: Run backend directly with Maven (local Postgres running)
```powershell
cd backend
.\mvnw.cmd spring-boot:run
```
*(If PR #7 is merged, set `$env:SPRING_PROFILES_ACTIVE="dev"` to load demo seed data.)*

---

## 4. Starting the Flutter Application

From `app/`:
```powershell
cd app
flutter pub get
flutter run -d chrome --web-port 8090 --dart-define=API_BASE_URL=http://localhost:8080
```
- `http://localhost:8090` is included in `SYNCPOS_CORS_ALLOWED_ORIGINS` by default.
- For an Android emulator targeting the host machine, pass `--dart-define=API_BASE_URL=http://10.0.2.2:8080`.
- Optional terminal identifier override: `--dart-define=SYNCPOS_DEVICE_ID=POS-LOCAL-01`.

---

## 5. Health & Readiness Verification

### On current `main`
```powershell
curl.exe -i http://localhost:8080/actuator/health
```
Expected: `200 OK` with `{"status":"UP","groups":["liveness","readiness"]}` (or `{"status":"UP"}` depending on Actuator exposure; `show-details: never` hides component details).

### With **PR #8** (Issue #3 hardening)
```powershell
curl.exe -i http://localhost:8080/actuator/health/liveness
curl.exe -i http://localhost:8080/actuator/health/readiness
```
Expected: `200 OK` with `{"status":"UP"}` and an `X-Request-Id` response header. The `docker-compose.yml` healthcheck in PR #8 also probes `/actuator/health/readiness`.

---

## 6. Demo Data & Demo Accounts

Verified from `backend/src/main/resources/db/migration/R__seed_demo_data.sql`:

- **Users** (local-only demo password is documented in the `R__seed_demo_data.sql` header comment; supply it interactively as `$DEMO_PASSWORD` during local demos):
  - `manager` â€” *Nadia El Fassi* (`ROLE_MANAGER`)
  - `cashier` â€” *Karim Bennani* (`ROLE_CASHIER`)
- **Categories**:
  - `1`: `Boissons` (*Boissons fraÃ®ches et eaux*)
  - `2`: `Ã‰picerie` (*Produits d'Ã©picerie*)
- **Products**:
  - `1`: `Eau minÃ©rale 1.5L` (`4006381333931`, price `6.50`, stock `48`)
  - `2`: `Jus d'orange 1L` (`5901234123457`, price `12.00`, stock `24`)
  - `3`: `Huile d'olive 1L` (`9780201379624`, price `85.00`, stock `12`)
  - `4`: `Sucre 1kg` (`8801234567893`, price `11.50`, stock `30`)

---

## 7. Complete Cashier / Manager Demonstration

1. **Manager Login & Catalogue/Reports**:
   - Sign in as `manager` in the Flutter app (or `POST /api/v1/auth/login`).
   - Open **Catalogue** and **Stock** to view the seeded categories/products and adjust stock (e.g., `POST /api/v1/products/1/stock-adjustments`).
   - Open **Rapports** (`GET /api/v1/reports/sales`, `GET /api/v1/reports/stock`) to inspect sales and stock totals.
   - Sign out (`POST /api/v1/auth/logout`).
2. **Cashier Login & Catalogue Cache**:
   - Sign in as `cashier`.
   - The app fetches the catalogue from `GET /api/v1/products` and caches it in local Drift SQLite (`CatalogueRepository`).

---

## 8. Offline Sale Demonstration

1. Stop only the backend container so the client is genuinely offline:
   ```powershell
   docker compose stop backend
   ```
2. In the Flutter cashier view:
   - Search or scan product `1` (`Eau minÃ©rale 1.5L`, barcode `4006381333931`) from the cached local SQLite catalogue.
   - Add quantity `2` to the cart and commit the sale.
3. Observe:
   - Local Drift SQLite (`LocalSaleDao`) atomically records the sale, line items, local stock decrement (`48` â†’ `46`), and a pending entry in `sync_queue`.
   - A receipt preview is generated immediately offline.
   - *(With PR #8)* `ServerReachability` reports `unreachable` and the sync status badge displays **Hors ligne** with pending count `1`.

---

## 9. Reconnection and Synchronization

1. Restart the backend container:
   ```powershell
   docker compose start backend
   ```
2. Wait for `/actuator/health/readiness` (or `/actuator/health`) to return `200 OK`.
3. Trigger synchronization in the Flutter **Synchronisation** view (or wait for the periodic sync loop).
4. Observe:
   - `BatchSyncService` sends `POST /api/v1/sync/transactions` with the queued `uuid`.
   - Server returns `ACCEPTED`, marks the local queue item `SYNCED`, and updates server stock (`46`).
   - Manager **Rapports** now reflects the synchronized sale.

### Automated E2E Alternative (depends on **PR #6**)
Once PR #6 is merged, the automated Flutter E2E suite runs offline-to-online sync against a live backend:
```powershell
cd app
flutter test -t e2e test/e2e_sync_integration_test.dart
```

---

## 10. Duplicate Transaction Replay (Optional API Demo)

Replaying the exact same `uuid` (`client_tx_id` concept in `SyncTransactionRequest.uuid`) demonstrates server-side idempotency:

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
   Second response: item `status` is `"DUPLICATE"`, `summary.duplicate` is `1`, and product `1` stock is **not** decremented again.

---

## 11. Stock Conflict Demonstration (Optional API Demo)

Submit a new transaction `uuid` whose `quantity` exceeds remaining server stock (e.g., `quantity = 999` on product `1`):
- Expected response: HTTP `200 OK` batch envelope with item `status = "REJECTED"`, `error_code = "INSUFFICIENT_STOCK"`, `retryable = false`, and `summary.rejected = 1`.
- Product `1` stock on the server remains unchanged.
- In the Flutter UI, failed/rejected sales remain visible in the **Synchronisation** / **Ã‰checs** screen for review or manual retry after stock is replenished.

---

## 12. Database and Local Application Reset

> **WARNING â€” DATA DELETION:** `docker compose down -v` permanently deletes the `syncpos-pgdata` PostgreSQL volume and all database records created since startup.

1. Reset backend and database to a clean seeded state:
   ```powershell
   docker compose down -v
   docker compose up -d --build
   ```
   *(If PR #7 is merged, include `-f docker-compose.dev.yml` to re-run the dev seed.)*
2. Reset Flutter local state (if running Chrome/web, clear site storage/IndexedDB for `http://localhost:8090`; if running desktop/mobile, uninstall or clear app data / local SQLite DB).

---

## 13. Troubleshooting

| Symptom | Likely Cause | Resolution |
| --- | --- | --- |
| Backend fails on startup with JWT secret error | `SYNCPOS_JWT_SECRET` missing or `< 32` chars | Set a 32+ char random value in `.env`. |
| `403` / CORS error from Flutter Web | Origin not in `SYNCPOS_CORS_ALLOWED_ORIGINS` | Run Chrome on port `8090` or add the origin to `.env` (no `*` wildcards). |
| Refresh cookie not stored on `http://localhost` | `SYNCPOS_AUTH_COOKIE_SECURE=true` over plain HTTP | Set `SYNCPOS_AUTH_COOKIE_SECURE=false` in `.env` for local HTTP only. |
| Demo login fails after PR #7 merges | `dev` profile not active (`db/seed` skipped) | Start with `docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d`. |
| Correlating API errors in logs (PR #8) | Need request trace across client and server | Copy `X-Request-Id` from the HTTP response header and grep backend logs (`[%X{requestId:-none}]`). |
| Port `8080`, `8090`, or `5432` already in use | Existing local process or container | Stop conflicting service or override `SERVER_PORT` / `--web-port`. |
