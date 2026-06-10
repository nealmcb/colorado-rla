# Colorado RLA — Test Instance

**URL:** *(ask the instance administrator)*

This guide covers running a shared test instance of the Colorado Risk-Limiting Audit
(CORLA) system, using Arapahoe County (county 3) test data from the 2016 general
election. Audit progress is preserved between sessions.

---

## Logging in

The system uses **two-factor authentication** with two separate browser sessions
(state administrator and county administrator). Use two different browsers, or one
browser plus a private/incognito window.

### Credentials

The password is set by the instance administrator via `setup-corla-sprite.sh`.
Ask them for the current password.

| Role | Username |
|------|----------|
| State administrator | `stateadmin1` |
| County administrator (Arapahoe, county 3) | `countyadmin3` |

There are also `stateadmin2`–`stateadmin8` and `countyadmin1`–`countyadmin64`,
all with the same password, if you need multiple simultaneous sessions.

### Second factor (grid challenge)

After entering your username and password, the system shows a grid challenge.
**In this test instance, the server accepts any response** — just type `aaa`
in each field and click submit.

---

## Test data files

Download these from GitHub before starting:

**Repository:** https://github.com/loriinboulder/colorado-rla/tree/main/test/e-1-20170310104116/

| File | Used by | Step |
|------|---------|------|
| `canonicalContestsAndChoices.csv` | State admin | Step 1 — Define Audit |
| `arapahoe-manifest.csv` | County admin | Step 2 — Upload manifest |
| `arapahoe-CVR_Export.csv` | County admin | Step 2 — Upload CVR |

**SHA-256 hashes** (enter these when prompted during upload):

- Manifest: `42d409d3394243046cf92e3ce569b7078cba0815d626602d15d0da3e5e844a94`
- CVR export: `22e4d52c28a5e62c6b903d013a480efc26cad1124ccfb5508ce784dfef5ed7cf`

---

## Running a test audit (step by step)

### Step 1 — State admin: Define the audit

Log in as `stateadmin1`. Click the **☰** menu (upper left, next to "Colorado RLA"),
then click **Define Audit**.

Fill in the form:
- **Election date:** any past date, e.g. `2024-11-05`
- **Public meeting date:** today or a future date (must be after election date)
- **Risk limit:** e.g. `0.05` (5%)
- **Canonical contest names file:** upload `canonicalContestsAndChoices.csv`

Click **Save and Next** — once only, even if nothing seems to happen immediately.

### Step 2 — County admin: Upload CVR and manifest

In the second browser, log in as `countyadmin3`. You'll see the Arapahoe County dashboard.

Upload the **ballot manifest** first:
- Click **Upload Ballot Manifest**
- Select `arapahoe-manifest.csv`
- Enter the hash above
- Submit

Then upload the **CVR export**:
- Click **Upload CVR Export**
- Select `arapahoe-CVR_Export.csv`
- Enter the hash above
- Submit

Both uploads take a moment. Wait until both show as complete.

### Step 3 — State admin: Standardize contest and choice names

Switch back to the state admin browser. The **Standardize Contest Names** page
will populate automatically within a few seconds.

If all names match the canonical file, it auto-advances. Otherwise, accept the
suggested mappings and click **Save and Next** (once).

The **Standardize Choice Names** page works the same way.

### Step 4 — State admin: Estimate sample sizes

Click **Estimate**. A file save dialog may appear for `sample_sizes.csv` — save
or cancel it, then click **Next**.

### Step 5 — State admin: Select contests

A list of contests appears. Check the **Audit?** box for at least one contest
and set the **Reason** (State Contest or County Contest) for each selected contest.
Click **Save and Next**.

### Step 6 — State admin: Enter random seed

Enter at least 20 digits, e.g. `12345678901234567890`. Click **Save and Next**.

### Step 7 — State admin: Launch

Review the summary and click **Launch Audit**.

### Step 8 — County admin: Set up audit boards

Switch to the county admin browser. Click to enter the number of audit boards
and confirm. The ballot list for download is immediately available.

### Step 9 — County admin: Audit ballots

Click an audit board button, enter board member names, and submit. The board is
then presented with ballots one at a time. For each ballot, record the votes
shown on the physical ballot and submit.

---

## If something goes wrong

- The server log is at `/tmp/corla-server.log` on the Sprite (for Neal to check)
- If the audit state gets corrupted, Neal can reset the database to start fresh
- "Invalid credentials" means the session expired — log out and back in
- "already exists" on standardization means Save and Next was clicked twice —
  Neal needs to reset and restart
