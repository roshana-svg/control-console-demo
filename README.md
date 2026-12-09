# Control Console

One platform that licenses, monitors and bills your apps (VESA, QA, Virtual supervisor).

- **Licensing.** Signed license keys per project. When the end date passes, the app shows an expired page and serves nothing else. Renewing unlocks it without a redeploy.
- **Alerts.** A daily scheduler emails the customer group at 45, 30, 15, 7 and 1 days before expiry, warns you at 80% and 100% of the paid balance used, and tells you when an app stops reporting.
- **Observability.** Heartbeats, usage (tokens, calls, cost) and logs tagged with source system, category and subcategory. Errors are grouped into issues.
- **Paid or unpaid.** Each project shows a Paid or Unpaid pill for its current license term. Click **Mark paid**, type the amount in the popup, done. Costs are added the same way. The platform adds Azure cost and AI usage cost and shows received, spent, remaining and margin.
- **Health outlook.** Trend checks on logs, usage and spend flag trouble early (error spikes, rising errors, new failure patterns, usage jumps, money running out) and email you, with a plain reason and what to check.
- **App and Azure logs together.** Every log is marked App or Azure, can be filtered by origin, and any request can be followed end to end with Show whole trace.
- **Renewal key.** After Renew the new license key is shown with a Copy button to paste into the app, though a connected app unlocks by itself.
- **Azure.** Optional feeds for Cost Management (cost per project tag) and Log Analytics (container logs).

```
app/        FastAPI platform: API, scheduler, dashboard (app/static)
sdk/        cc_sdk: the Python package the apps import
scripts/    keygen, seed_demo, sample_app
tests/      pytest suite (platform and SDK)
```

## Run it

**Windows, one click:** double-click `run.bat`. It creates a `.venv` virtual environment, installs the packages, creates `.env` with a random admin password (shown once in the window), starts the console and opens the browser. Python 3.10 or newer must be installed. It installs requirements.txt only; the Azure feeds need `pip install -r requirements-azure.txt` as well. Next time it starts in seconds.

**Any system, by hand:**

```bash
pip install -r requirements-dev.txt
cp .env.example .env            # edit, then: set -a; source .env; set +a   (or export the values)
APP_ENV=development ADMIN_PASSWORD=change-me uvicorn app.main:app --port 8000
python scripts/seed_demo.py   # optional: sample data in the database your .env points at (re-runnable)
```

Open http://127.0.0.1:8000 and sign in. In Docker:

```bash
cp .env.example .env            # set SECRET_KEY, ADMIN_PASSWORD, LICENSE_PRIVATE_KEY, SMTP_*
docker compose up -d --build
```

Run exactly one instance. It also runs the scheduler.

## Demo mode (for showing it off)

Windows: double-click `demo.bat` (or run `run.bat demo`). It starts the console with its own database in
`data-demo\` (your real data and signing key are never touched, and emails are switched off), loads 6 sample
projects with 30 days of history, and keeps the healthy apps reporting while it runs.

| Project | What it shows |
|---|---|
| DEMO VESA | healthy, paid, 200 days into the term |
| DEMO QA Audit | just renewed, payment still Unpaid |
| DEMO Virtual Supervisor | error spike, a critical new failure, Azure and app logs side by side, a traced request, license ends in 12 days |
| DEMO Curator KB | license expired, app locked and unreachable |
| DEMO SDP Notes Sync | errors rising hour by hour, money about to run out, license ends in 7 days |
| DEMO Support Bot | AI usage spike |

Demo login: **admin** / **demo1234** (only when it runs on this computer).

### A hosted, demo-only deployment (Azure, Docker, a server)

Set `DEMO_MODE=1` (plus the usual `SECRET_KEY`, `ADMIN_PASSWORD`, and a persistent data disk). Then:

- the 6 sample projects are loaded when the console starts, and refreshed every 24 hours so "12 days left" and
  "errors in the last hour" stay true; the healthy apps keep reporting and the error spike keeps going;
- no email is ever sent, even if SMTP is configured;
- **nothing needs a redeploy to add data.** Add customers, projects, payments, renewals and costs in the console itself,
  or point a real app at it with the SDK. They live in the database on the data disk and survive restarts and new
  deployments. Only rows named `DEMO ...` are replaced, so give your own entries any other name;
- to stop being a demo, clear `DEMO_MODE`; the sample rows stay until you deactivate them in Setup.

## First project

1. **Setup** page: add the customer (with the group email that should get expiry reminders), then the project. You get the project API key (shown once), the public key and the first license token.
2. Put these in the app's deployment, from your pipeline: `CC_BASE_URL`, `CC_PROJECT_KEY`, `CC_PUBLIC_KEY`, `CC_LICENSE_KEY`, `CC_APP`. The customer never handles them.
3. Wire the app in (three lines, see `scripts/sample_app.py`):

```python
from cc_sdk import Console, ConsoleLogHandler, LicenseGuardMiddleware
console = Console()                                   # reads the CC_* variables
logging.getLogger().addHandler(ConsoleLogHandler(console))
app.add_middleware(LicenseGuardMiddleware, console=console)
# in the app lifespan: console.start() on startup, console.close() on shutdown
```

Install the SDK in an app image with `pip install ./sdk`.

Tag a log by passing the taxonomy through logging's `extra`:

```python
log.error("Close failed for %s", tid, extra={"source_system": "sdp", "category": "ticket",
          "subcategory": "close", "trace_id": trace, "ticket_id": tid})
console.usage(model="gpt-4o", tokens_in=820, tokens_out=140, cost=0.004)
```

Apps in another language can call the HTTP API directly.

## How the lock works

- Licenses are signed with Ed25519. The **private key stays on the platform**. Apps carry only the public key, so they can verify a license but cannot create or edit one. Do not put a signing secret in app code or images: anyone who can pull the image could read it and forge licenses.
- The signed end date is the lock, so expiry works even if the platform is unreachable. A platform outage while the license is valid never stops an app.
- An expired app asks the platform for a renewal at most every 30 seconds while requests arrive, so renewal unlocks it within about a minute, no redeploy. `CC_LICENSE_CACHE=/path` keeps the newest token across restarts.
- A rolled-back system clock is caught as soon as the app next reaches the platform (it remembers the platform's date).
- `CC_ENFORCE=false` turns the lock off for local development.

## Log categories

Every event carries `source_system`, `category`, `subcategory` (lowercase snake_case, normalised on ingest), plus `severity`, `app`, `trace_id` and free `extra` fields. The Logs tab shows a tree of source system > category > subcategory with counts and error counts. `GET /api/admin/taxonomy` lists the starter taxonomy (sdp, microsoft, azure, app). Add your own values freely.

## Azure

Set the values in `.env`; each feed turns on when its first value is present.

| Feed | What it does | Needs |
|---|---|---|
| Cost Management | Daily cost per tag value into the ledger. Re-pulls replace, never double count | `AZURE_SUBSCRIPTION_ID`, Cost Management Reader on the subscription, resources tagged `project=<project slug>` (or the project's Azure tag value) |
| Log Analytics | Container logs every 15 minutes, mapped to projects and the taxonomy | `AZURE_LOG_WORKSPACE_ID`, Log Analytics Reader. The default query maps the AKS namespace to the project slug; set `AZURE_LOG_QUERY` for other layouts |

JSON log lines with `source_system`, `category`, `subcategory`, `severity` and `message` keys are classified as written. Plain lines land under app / runtime. Use either the Azure feed or the SDK log push for an app, not both, or logs repeat.

Apps in a customer tenant are not visible to your Azure Monitor. Those apps push with the SDK.

## Currencies

Each project has one currency. Usage cost arrives in USD by default. Set `FX_RATES` (for example `USD_INR=84`) so it is counted in an INR project. An amount in a currency with no rate is left out and shown as a warning on the project, never silently added. Totals across projects stay separate per currency.

## API

| Call | Auth | Purpose |
|---|---|---|
| `GET /v1/license/status` | `X-Project-Key` | Signed license, state, days left |
| `POST /v1/heartbeat` | `X-Project-Key` | Version, uptime, counters |
| `POST /v1/logs` | `X-Project-Key` | Batch of up to 1000 log events |
| `POST /v1/usage` | `X-Project-Key` | Batch of usage events |
| `GET /v1/public-key` | none | Verification key |
| `POST /api/auth/login`, `/api/admin/*` | admin bearer token | Dashboard API. Interactive docs at `/docs` |

## Operating notes

- Back up `LICENSE_PRIVATE_KEY` (or `DATA_DIR/license_private.key`) and the database. Losing the key invalidates every issued license.
- Rotating a project key from Settings cuts the old key off at once.
- The admin login is a single account from the environment. Put the console behind your VPN or SSO proxy for anything beyond that.
- Schema is created on start. Add Alembic before the first schema change in production.

## Tests

```bash
python -m pytest tests -q
```

26 tests cover licensing (signing, tampering, expiry, renewal), ingest and taxonomy, the ledger and currencies, alerts (dedupe, catch-up, retry), the SDK (offline lock, outage, rollback, guard middleware) and the Azure parsers with canned responses.

## Not verified here

- The Azure feeds were tested against canned API responses, not a live subscription. Run **Alerts > Pull Azure costs** once against a real subscription and check the unmatched-tags list it returns.
- SQLite is the tested database. PostgreSQL (`DATABASE_URL=postgresql+psycopg://...`) is supported in code but untested.
- SMTP sending was tested with a stand-in mailer, not a real mail server.
