# Running a Local ColoradoRLA Demo Audit

This guide walks through building, starting, and running a complete test audit
on a single machine. All components (server, client, database) communicate via
loopback. No network access to other machines is required.

The test data represents Arapahoe County (county 3) from a 2016 general
election.

---

## Prerequisites

Install the following on Ubuntu 24.04:

```
sudo apt update
sudo apt install -y openjdk-17-jdk maven nodejs npm postgresql
```

Verify versions:
```
java -version    # should show 17.x
mvn -version
node -v
npm -v
```

---

## One-time PostgreSQL setup

Create the database user and database. You only need to do this once on a
fresh machine.

```
sudo -u postgres psql -c "CREATE USER corlaadmin WITH PASSWORD 'corlasecret';"
sudo -u postgres psql -c "CREATE DATABASE corla OWNER corlaadmin;"
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE corla TO corlaadmin;"
```

---

## One-time build

These steps compile the server JAR and install client dependencies. Only
needed once after cloning, or after code changes.

### Build the server

```
cd server/eclipse-project
mvn package -DskipTests
```

This produces `server/eclipse-project/target/corla-server-2.4.7-SNAPSHOT.jar`.
The build takes a few minutes.

### Install client dependencies

```
cd client
npm install
```

---

## Starting the system

Do these steps each time you want to run a fresh audit. They reset the
database to a clean state.

### 1. Stop any running server

```
ps aux | grep corla-server | grep -v grep | awk '{print $2}' | xargs kill -9 2>/dev/null; echo done
```

### 2. Reset the database

```
sudo -u postgres psql -c "DROP DATABASE IF EXISTS corla;"
sudo -u postgres psql -c "CREATE DATABASE corla OWNER corlaadmin;"
```

### 3. Start the server

```
cd server/eclipse-project
java -jar target/corla-server-2.4.7-SNAPSHOT.jar > /tmp/corla-server.log 2>&1 &
echo "Server PID: $!"
```

Wait about 20 seconds for it to finish initializing. You can confirm it is
ready with:
```
grep -c "Started @" /tmp/corla-server.log
```
That should print `1`.

### 4. Load test credentials

```
PGPASSWORD=corlasecret psql -U corlaadmin -h localhost -d corla \
  -f test/corla-test-credentials.psql
```

You should see `INSERT 0 8` (state admins) and `INSERT 0 64` (county admins).

### 5. Start the client

```
cd client
npm start > /tmp/corla-client.log 2>&1 &
echo "Client PID: $!"
```

Wait about 15 seconds, then open `http://localhost:3000` in a browser.

---

## Running a demo audit

You will need two separate browser sessions: one logged in as the state
administrator, one as the county administrator. The server uses cookies to
track sessions, so two tabs or windows in the same browser will share the
same session. Use two different browsers (e.g. Firefox and Chrome), or use
one browser plus one private/incognito window.

### Credentials

All passwords are the same as the username (e.g. `stateadmin1` /
`stateadmin1`).

**Grid challenge (second factor):** After entering your username and password,
the system shows a grid challenge. In test mode the server accepts any
response — just type `aaa` in each field and submit.

- State admin: `stateadmin1` / `stateadmin1`
- County admin (Arapahoe, county 3): `countyadmin3` / `countyadmin3`

### Test data files

All test data files are in `test/e-1-20170310104116/`:

| File | Used by |
|------|---------|
| `arapahoe-CVR_Export.csv` | County admin — CVR upload |
| `arapahoe-manifest.csv` | County admin — manifest upload |
| `CVR-hash.txt` | County admin — hash verification for CVR |
| `manifest-hash.txt` | County admin — hash verification for manifest |
| `canonicalContestsAndChoices.csv` | State admin — canonical contest/choice names |

### Step 1 — State admin: Define the audit

Log in as `stateadmin1`. Click the hamburger menu icon (☰) next to
"Colorado RLA" in the upper left corner, then click **Define Audit**.

Fill in the form:
- **Election date:** a date in the past, e.g. `2024-11-05`
- **Public meeting date:** today or a future date
- **Risk limit:** your choice, e.g. `0.05` (5%)
- **Canonical contest names file:** upload
  `test/e-1-20170310104116/canonicalContestsAndChoices.csv`

Click **Save and Next** — only once, even if nothing seems to happen
immediately.

> **Note on dates:** The election date must be earlier than the public meeting
> date. Getting them backwards causes the form to reject the submission.

> **Note on the canonical file:** This file provides the official contest and
> candidate names. It must not include `(Vote For=1)` suffixes — those are
> stripped by the server when importing CVRs. The file must also include the
> `ContestChoices` column (the UI hint saying only county/contest names are
> needed is outdated).

### Step 2 — County admin: Upload CVR and manifest

In the second browser, log in as `countyadmin3`. You will see the Arapahoe
County dashboard.

Upload the ballot manifest:
- Click **Upload Ballot Manifest**
- Select `arapahoe-manifest.csv`
- Enter the SHA-256 hash:
  `42d409d3394243046cf92e3ce569b7078cba0815d626602d15d0da3e5e844a94`
- Submit

Upload the CVR export:
- Click **Upload CVR Export**
- Select `arapahoe-CVR_Export.csv`
- Enter the SHA-256 hash:
  `4e3844b0dabfcea64a499d65bc1cdc00d139cd5cdcaf502f20dd2beaa3d518d2`
- Submit

Both uploads take a moment to process. Wait until both show as complete.

### Step 3 — State admin: Standardize contest and choice names

Switch back to the state admin browser. The **Standardize Contest Names**
page should populate automatically within a few seconds of the county
uploading their CVR (the page polls the server).

If all contest names in the CVR match the canonical file exactly, the page
will auto-advance. If any names differ, you will see a mapping interface.
Accept the suggested mappings and click **Save and Next** (once).

The **Standardize Choice Names** page works the same way.

### Step 4 — State admin: Estimate sample sizes

Click **Estimate**. The browser will show a file save dialog for
`sample_sizes.csv`. You can save it or cancel — either way the page will
show "Estimated Sample Sizes CSV Downloaded" and the **Next** button will
be available. Click **Next**.

### Step 5 — State admin: Select contests

A list of contests appears, each with an "Audit?" checkbox and a "Reason"
dropdown (County Contest or State Contest). Select at least one state-wide
contest (e.g. a Constitutional Amendment or Presidential Electors) and at
least one county contest (e.g. County Commissioner). Set the correct Reason
for each.

Click **Save and Next**.

> **Why can I select state-wide contests with only one county's data?**
> The system does not require all counties to upload before proceeding. It
> computes sample sizes and margins from whatever data has been uploaded so
> far. In a real audit, the Secretary of State would wait for all 64 counties
> to upload before this step, so that margins reflect the full statewide
> picture. For this single-county demo, sample sizes for state-wide contests
> will be based on Arapahoe's data only and will not be meaningful — but the
> workflow proceeds normally, which is what we want for testing.

### Step 6 — State admin: Enter random seed

Enter a random seed of at least 20 digits, e.g. `12345678901234567890`.

Click **Save and Next**.

### Step 7 — State admin: Review and launch

Review the audit definition summary and click **Launch Audit**.

### Step 8 — County admin: Set up audit boards

Switch to the county admin browser. Arapahoe County status should show
**Waiting for Round Start**.

Enter the number of audit boards and click the button to confirm.

**The ballot list is immediately available for download** — click
**Ballots to Audit (CSV)** to get the full list broken down by audit board.
This list is available before the audit boards sign in.

### Step 9 — County admin: Sign in audit boards and audit ballots

Buttons appear for each audit board (e.g. **Audit Board 1**, **Audit Board
2**). Click one, enter the board members' names, and submit. No separate
login is needed — the audit board works within the existing `countyadmin3`
session.

To run multiple audit boards simultaneously, open one browser session per
board, all logged in as `countyadmin3` (use incognito/private windows or
different browsers). Each session signs into a different board number. The
server tracks boards by index, not by browser session, so multiple
concurrent `countyadmin3` sessions work correctly.

Each board is then presented with ballots to audit one at a time. For each
ballot:
- The screen shows the ballot's location (box, tabulator, batch, ballot
  number) and asks "Are you looking at the right ballot?"
- A red **Ballot not found - move to next ballot** button is always shown.
  This is a safety valve for real audits where a physical ballot cannot be
  located. In the demo, ignore it.
- Record the votes for each contest shown. Note that not every ballot will
  show every audited contest — only contests that appear on that specific
  ballot are displayed.
- Submit the recorded votes and proceed to the next ballot.

---

## Loading data for multiple counties without the browser

For testing ballot sampling logic across all counties, uploading CVRs and
manifests one county at a time through the browser is impractical. The
upload API is simple enough to drive with a script.

For each county, two POST requests are needed (shown here as curl):

```bash
COUNTY=3   # county number, determines which countyadmin account to use
CVR_FILE=arapahoe-CVR_Export.csv
CVR_HASH=4e3844b0dabfcea64a499d65bc1cdc00d139cd5cdcaf502f20dd2beaa3d518d2
MANIFEST_FILE=arapahoe-manifest.csv
MANIFEST_HASH=42d409d3394243046cf92e3ce569b7078cba0815d626602d15d0da3e5e844a94
COOKIES=/tmp/cookies-county-${COUNTY}.txt

# Step 1: log in as the county admin
curl -c $COOKIES -b $COOKIES -s \
  -d "username=countyadmin${COUNTY}&password=countyadmin${COUNTY}" \
  http://localhost:8888/auth-admin

# Step 2: second factor (accepted unconditionally in test mode)
curl -c $COOKIES -b $COOKIES -s \
  -d "second_factor=aaa" \
  http://localhost:8888/auth-second-factor

# Step 3: upload the manifest file
RESPONSE=$(curl -c $COOKIES -b $COOKIES -s \
  -F "file=@${MANIFEST_FILE};type=text/csv" \
  -F "hash=${MANIFEST_HASH}" \
  http://localhost:8888/upload-file)

# Step 4: trigger the import
curl -c $COOKIES -b $COOKIES -s \
  -H "Content-Type: application/json" \
  -d "$RESPONSE" \
  http://localhost:8888/import-ballot-manifest

# Repeat steps 3-4 for the CVR, using /import-cvr-export instead
RESPONSE=$(curl -c $COOKIES -b $COOKIES -s \
  -F "file=@${CVR_FILE};type=text/csv" \
  -F "hash=${CVR_HASH}" \
  http://localhost:8888/upload-file)

curl -c $COOKIES -b $COOKIES -s \
  -H "Content-Type: application/json" \
  -d "$RESPONSE" \
  http://localhost:8888/import-cvr-export
```

Each county uses its own cookie jar (`-c`/`-b`) to maintain a separate
session. County N logs in as `countyadmin{N}` with password `countyadmin{N}`.

The existing Java integration tests in
`server/eclipse-project/src/test/java/au/org/democracydevelopers/corla/workflows/`
use the same pattern via REST Assured. See `Workflow.java` for the full
reference implementation. Those tests run against a TestContainers database
rather than the live server, but the HTTP API is identical.

---

## Stopping the system

```
ps aux | grep corla-server | grep -v grep | awk '{print $2}' | xargs kill -9 2>/dev/null
ps aux | grep "npm\|webpack" | grep -v grep | awk '{print $2}' | xargs kill 2>/dev/null
echo done
```

---

## Troubleshooting

**"Invalid credentials" at login:** The test credentials were not loaded. Run
step 4 (load test credentials) again.

**Standardize Contest Names page stays on "waiting":** Make sure the county
has finished uploading both the CVR and the manifest. The page polls
automatically — wait 5–10 seconds after both uploads complete.

**"already exists" error on contest standardization:** You clicked Save and
Next more than once on an earlier screen. Reset the database and start over
from step 1 of "Starting the system."

**Server log:** `/tmp/corla-server.log`
**Client log:** `/tmp/corla-client.log`
