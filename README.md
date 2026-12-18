# SyncPOS

SyncPOS is an offline-first point-of-sale (POS) and stock-management system. The Flutter
cash-register app keeps selling with no network: sales are stored atomically in a local Drift
(SQLite) database under a client-generated UUID, queued locally, and synchronised in batches to
a Spring Boot / PostgreSQL backend when connectivity returns. The server processes each batch
item independently and idempotently, so a replayed sale is never recorded or decremented twice.

## Status and features

Implemented, end to end (see `docs/spec/` for the normative contract and `docs/demo-runbook.md`
for a guided demo):

- **Authentication and RBAC** — JWT access tokens with rotating refresh tokens, BCrypt password
  hashing, and `ROLE_CASHIER` / `ROLE_MANAGER` authorisation enforced on the API and in the UI.
- **Catalogue** — categories and products (create / update / soft-deactivate), cached locally in
  Drift for offline search by name or barcode, with delta refresh via `updated_since`.
- **Stock ledger** — append-only stock movements; manager stock adjustments with a reason;
  stock can never go below zero (DB check constraint + conditional server update).
- **Offline sale** — cart with line/global discounts, local stock guard, atomic local commit
  (sale + line items + stock decrement + pending sync-queue entry), and an offline receipt
  preview with a QR code (`syncpos://sale/<uuid>`).
- **Idempotent batch sync** — pending sales are sent in batches (default max 100) to
  `POST /api/v1/sync/transactions`; each item returns `ACCEPTED`, `DUPLICATE`, or `REJECTED`.
  The transaction UUID is the global idempotency key. Failed sales stay visible for manual retry.
- **Reports** — date-ranged sales and stock reports (`GET /api/v1/reports/sales`,
  `GET /api/v1/reports/stock`) with grouping by day / product / category / cashier.
- **Manager screens** — catalogue, stock, failed-sale review, reports, **sales history**,
  **smart replenishment** (suggested order quantities from sales pace and target coverage) and
  **health & continuity** (backend + local-queue diagnostics). See `MANAGER_FEATURES.md`.
- **QR labels and scanner** — product QR labels encoding `syncpos://product/<barcode>`, camera
  scanning of barcodes / product QR codes with manual-entry fallback.

## Architecture

```mermaid
flowchart LR
    subgraph Client["Flutter app (app/)"]
        UI["Cashier & manager UI<br/>(French user-facing strings)"]
        Drift[("Drift / SQLite<br/>catalogue cache + sync_queue")]
        UI --- Drift
    end
    subgraph Docker["Docker Compose"]
        BE["Spring Boot backend<br/>port 8080"]
        PG[("PostgreSQL 16<br/>Flyway migrations V1–V7")]
        BE -->|"JDBC :5432 (internal network)"| PG
    end
    Client <-->|"REST / JSON<br/>(JWT Bearer + refresh cookie)"| BE
```

## Repository layout

```
PROJET/
├── app/                    # Flutter client (feature-first: lib/features/<feature>/)
├── backend/                # Spring Boot API (api / security / service / repository / domain / config)
├── CDC/                    # Cahier des charges (LaTeX + PlantUML UML sources and images)
├── docs/
│   ├── spec/               # Normative implementation contract (00–07)
│   ├── adr/                # Architecture decision records
│   ├── design-system/      # UI tokens, components and rules
│   ├── agent/              # tasks.json backlog and PROGRESS.md handoff log
│   ├── demo-runbook.md     # Guided local demo
│   └── acceptance-checklist.md
├── scripts/                # verify.ps1 (one-command verification), check-design.ps1
├── testdata/               # Shared sale-total test vectors (Dart + Java)
├── docker-compose.yml      # postgres + backend (production-safe, no demo seed)
├── docker-compose.dev.yml  # Dev override: enables the `dev` profile (demo seed)
├── .env.example            # Environment template — copy to .env
├── AGENTS.md               # Binding agent / working rules
└── DESIGN.md               # Binding UI contract
```

## Prerequisites

| Tool | Version | Source of truth |
|---|---|---|
| JDK | **21** (Temurin in CI/Docker) | `backend/pom.xml` (`java.version`), `.github/workflows/backend.yml`, `backend/Dockerfile` |
| Flutter SDK | **3.47.7** (stable channel); Dart `^3.13.5` | `.github/workflows/flutter.yml`, `app/pubspec.yaml` |
| Docker Desktop | Docker Engine + Compose v2 | `docker-compose.yml` |
| Android SDK + emulator **or** Chrome | For the Flutter app target of your choice | `docs/demo-runbook.md` §4 |

No .NET/.NET tooling is required. The backend can also run without Docker via the Maven wrapper
(if PostgreSQL is reachable), but Docker Compose is the supported quickstart.

## Quickstart — backend (Docker Compose)

```powershell
Copy-Item .env.example .env
# Edit .env: set a real POSTGRES_PASSWORD and SYNCPOS_JWT_SECRET (>= 32 chars,
# e.g. the output of: openssl rand -base64 32). The app refuses the placeholder.
docker compose up -d --build
Invoke-WebRequest http://localhost:8080/actuator/health
```

- `docker-compose.yml` starts `syncpos-postgres` (`postgres:16-alpine`) and `syncpos-backend`.
- **Ports:** the backend is published on host port **8080** (`8080:8080`). PostgreSQL listens on
  `5432` **inside the Compose network only** — it is not published to the host; use
  `docker compose exec postgres psql …` if you need host-side SQL access.
- Health: `http://localhost:8080/actuator/health`
  (also `/actuator/health/liveness` and `/actuator/health/readiness`).
- Flyway applies migrations `V1`–`V7` from `backend/src/main/resources/db/migration/` on startup.
  **Plain `docker compose up` loads no demo data** — that is the production-safe default.

### Seeded demo stack

```powershell
docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d --build
```

`docker-compose.dev.yml` sets `SPRING_PROFILES_ACTIVE=dev`; `application-dev.yml` then adds
`classpath:db/seed` to the Flyway locations, applying the repeatable demo seed
(`backend/src/main/resources/db/seed/R__seed_demo_data.sql`). Use this for the demo accounts
below and for the live end-to-end tests. Stop with `docker compose down`
(add `-v` to also delete the `syncpos-pgdata` volume and reset the database).

Alternative without Docker (local PostgreSQL required):

```powershell
cd backend
$env:SPRING_PROFILES_ACTIVE = "dev"   # omit for no demo seed
.\mvnw.cmd spring-boot:run            # Unix: ./mvnw spring-boot:run
```

## Quickstart — Flutter app

```powershell
cd app
flutter pub get
# Web (Chrome), backend on localhost:8080:
flutter run -d chrome --web-port 8090 --dart-define=API_BASE_URL=http://localhost:8080
# Android emulator (host machine reachable as 10.0.2.2):
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

`API_BASE_URL` is read at build time (`String.fromEnvironment`, default
`http://localhost:8080` — see `app/lib/core/config/app_config.dart`). Optional:
`--dart-define=SYNCPOS_DEVICE_ID=POS-LOCAL-01`. The web port `8090` is in the default
`SYNCPOS_CORS_ALLOWED_ORIGINS` (`.env.example`); extend that variable if you run the web app
on another origin.

Release APK (Android emulator / device builds bake the URL in at build time):

```powershell
cd app
flutter build apk --release --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

## Demo / test accounts

Local development only — created by the demo seed under the `dev` profile; **never** present
in a production-safe `docker compose up` run:

| Username | Password | Role | Full name (seed) |
|---|---|---|---|
| `manager` | `Password123!` | `ROLE_MANAGER` | Nadia El Fassi |
| `cashier` | `Password123!` | `ROLE_CASHIER` | Karim Bennani |

## Demo data and barcode rules

Seed content (`R__seed_demo_data.sql`): 2 users (above), 2 categories (`Boissons`, `Épicerie`)
and 4 products — `Eau minérale 1.5L` (6.50, stock 48, barcode `4006381333931`),
`Jus d'orange 1L` (12.00, stock 24, `5901234123457`),
`Huile d'olive 1L` (85.00, stock 12, `9780201379624`), `Sucre 1kg` (11.50, stock 30, `8801234567893`).
The seed is repeatable and idempotent (`ON CONFLICT DO NOTHING`): restarting the backend does
not duplicate rows and does not overwrite legitimate price/stock edits made during the demo.

Barcode rules (enforced in `ProductRequest` / `BarcodeValidator` and DB constraint
`ck_products_barcode` in `V1__create_users_and_catalog.sql`):

- 8–13 digits, numeric only (`[0-9]{8,13}`);
- a 13-digit barcode must carry a valid **EAN-13 check digit**;
- barcodes are **unique** across products (`uq_products_barcode`).
  All four seed barcodes above are valid EAN-13 values.

## Main flows

**Offline sale → sync.** Cashier sells offline → Drift atomically stores the sale (client UUID
v4, line items, local stock decrement) and a `PENDING` sync-queue entry → on reconnect,
`BatchSyncService` posts the batch to `POST /api/v1/sync/transactions` → per item:

- `ACCEPTED` — recorded once, server stock decremented, local entry marked synced;
- `DUPLICATE` — same UUID replayed; stored result returned, stock **not** decremented again;
- `REJECTED` — e.g. `INSUFFICIENT_STOCK` (`retryable: false`); the sale stays visible in the
  sync/failures screen for review or manual retry after replenishment.

The server derives the cashier from the JWT and recomputes totals itself; any client-supplied
`cashier_id`/total is evidence only. Local sale success never depends on network availability.

**Duplicate replay / stock conflict demos and the full guided walkthrough:** see
`docs/demo-runbook.md` §8–§11.

## API documentation

Once the backend is running:

- Swagger UI: <http://localhost:8080/swagger-ui.html>
- OpenAPI JSON: <http://localhost:8080/v3/api-docs>

(Both are `permitAll` in `SecurityConfig`; the business API under `/api/v1/…` requires a JWT.
Contract: `docs/spec/04-api.md`.)

## Verification and tests

```powershell
# Everything (operating kit + backend + Flutter + Compose config):
powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1

# Backend only (Java 21):
cd backend
.\mvnw.cmd verify          # Windows; Unix: ./mvnw verify

# Flutter only:
cd app
flutter analyze
flutter test --exclude-tags e2e
```

Last documented counts (`docs/acceptance-checklist.md`, TASK-030 section, updated for the
OpenAPI docs test): backend **66 tests, 1 skipped** (opt-in performance test); Flutter non-E2E
**57 tests**. CI gates mirror
these commands (`.github/workflows/backend.yml`, `flutter.yml`); the live E2E suite
(`.github/workflows/e2e.yml`) additionally needs a `dev`-profile backend and
`SYNCPOS_E2E_URL=http://localhost:8080` (test default fallback: `http://localhost:8085`):

```powershell
cd app
$env:SYNCPOS_E2E_URL = "http://localhost:8080"
flutter test -t e2e test/e2e_sync_integration_test.dart test/demo_seed_e2e_test.dart
```

## Key documents

- [`CDC/cahier_des_charges_syncpos.pdf`](CDC/cahier_des_charges_syncpos.pdf) — cahier des charges
  (14 pp.; sources `CDC/cahier_des_charges_syncpos.tex`, UML in `CDC/uml/` + `CDC/images/`;
  rebuild via `CDC/compile.ps1`).
- [`docs/spec/`](docs/spec/) — overview, SFD, DCT, data model, API contract, offline-sync
  protocol, test strategy, UI guidelines (`00-overview.md` … `07-ui-guidelines.md`).
- [`docs/demo-runbook.md`](docs/demo-runbook.md) — guided demo (offline sale, reconnect,
  duplicate replay, stock conflict, reset).
- [`docs/acceptance-checklist.md`](docs/acceptance-checklist.md) — QA-SYNC-01 … QA-SYNC-11.
- [`AGENTS.md`](AGENTS.md) — binding working/architecture rules; [`DESIGN.md`](DESIGN.md) — UI contract.

## App screens

Captured on the Android emulator (Medium Phone, API 37) against the seeded demo stack —
see `screenshots/` for the full-resolution originals:

| Cashier login | Offline register (local catalogue + stock) | Offline receipt with QR reference |
|---|---|---|
| ![](screenshots/02_login_mobile.jpg) | ![](screenshots/04_caisse_mobile.jpg) | ![](screenshots/07_recu.jpg) |

| Manager catalogue | Sync queue (pending / failed sales) |
|---|---|
| ![](screenshots/08_manager_catalogue.jpg) | ![](screenshots/10_sync.jpg) |

## Troubleshooting

| Symptom | Fix |
|---|---|
| Backend refuses to start (JWT secret) | Set `SYNCPOS_JWT_SECRET` to ≥ 32 random characters in `.env` (Compose requires it: `${SYNCPOS_JWT_SECRET:?…}`). |
| Demo login fails (`manager`/`cashier` not found) | The `dev` profile is off, so the seed was not loaded. Restart with `docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d --build`. Plain `docker compose up` intentionally seeds nothing. |
| App cannot reach the backend on Android emulator | Use `--dart-define=API_BASE_URL=http://10.0.2.2:8080` (`10.0.2.2` = host from the emulator), not `localhost`. |
| CORS / `403` from Flutter Web | Serve on port `8090` or add your origin to `SYNCPOS_CORS_ALLOWED_ORIGINS` in `.env` (wildcards/empty origins are rejected at startup). |
| Refresh cookie not stored over `http://localhost` | Set `SYNCPOS_AUTH_COOKIE_SECURE=false` in `.env` for local HTTP only (keep `true` behind HTTPS). |
| Ports `8080`/`8090` busy | Stop the conflicting process/container, or override `SERVER_PORT` / `--web-port`. (Host `5432` is not published by Compose.) |
| Backend `unhealthy` / readiness `503` | Check `docker compose ps` and `docker compose logs postgres backend`; wait for `/actuator/health/readiness` → `200`. |
| Correlate client/server logs | Copy the `X-Request-Id` response header and grep backend logs for it. |
| E2E tests cannot connect | Start the seeded dev stack and set `SYNCPOS_E2E_URL=http://localhost:8080`. |
| Scanner has no camera preview | Grant camera permission on Android, or use the manual barcode/QR entry fallback in the scanner screen. |
| Need a clean demo database | `docker compose down -v` (deletes `syncpos-pgdata`), then restart with the dev override. Note: restarting the backend alone re-applies the idempotent seed without wiping demo edits. |

## Authors

Project authors, as stated on the cahier des charges title page
(`CDC/cahier_des_charges_syncpos.tex`): Taha Ait Baissi, Mohamed Amine El Hezzam,
Khalil Boucetta. Repository: `tahaaitbaissi/syncpos` (GitHub).
