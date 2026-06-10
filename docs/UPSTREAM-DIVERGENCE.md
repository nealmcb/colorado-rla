# Upstream Divergence: CDOS Fork vs. democracyworks/ColoradoRLA

This document records what was lost and what diverged when Colorado's Department
of State (CDOS) took a snapshot copy of
[democracyworks/ColoradoRLA](https://github.com/democracyworks/ColoradoRLA)
in June 2018, and what the upstream repo subsequently changed that our repo
never received.

## Background

This repo is descended from a CDOS government snapshot committed as a single
squashed commit (`25eb7af`, "CDOS first commit", June 2018). Because it was a
copy rather than a git fork, the two repos share no common git history. Changes
made to the upstream after June 2018 had to be cherry-picked manually; in
practice, most were not.

## Changes made upstream after the CDOS fork that this repo does not have

### 1. Test-data directory reorganization (upstream June 2019, commit `491e3273`)

The upstream moved all test CSV files from `test/` into a new `test/test-data/`
subdirectory. This repo retains the original flat layout under `test/`.

Alongside that move, the upstream replaced the two centralized hash files
(`CVR-hash.txt`, `manifest-hash.txt`) with per-file `.sha256` sidecar files
placed next to each CSV. For example, `arapahoe-manifest.csv` now has a
companion `arapahoe-manifest.sha256`. This approach makes it harder to let a
hash file drift out of sync with the CSV it covers.

This repo has not adopted the sidecar convention. Its hash files
(`test/e-1-20170310104116/CVR-hash.txt`, etc.) serve the same purpose but must
be kept in sync manually.

### 2. Hash corrections (upstream June 2019, same commit `491e3273`)

The same commit that reorganized the test data also fixed two hashes in
`test/smoketest/main.py` that had been wrong since 2017:

| File | Original (wrong) hash | Upstream correction |
|------|----------------------|---------------------|
| `dominion-2017-CVR_Export_20170310104116.csv` | `4e3844b0...d518d2` | `8eae0540...def92` |
| `Denver2016Test/CVR_Export_20170804111144.csv` | `1def4aa4...95d02` | `99a848b6...a6e96` |

The original hashes did not match the files in any encoding — they appear to
have been computed on a different version of the files and were simply wrong
from the start. The upstream's corrected values are SHA-256 hashes of the CRLF
versions of those CSV files (i.e. as exported directly from the Windows-based
Dominion voting software).

**How this repo differs:** Our copies of those CSV files have LF line endings
(the carriage returns were lost at some point before or during the original CDOS
commit). We therefore use LF hashes, which differ from the upstream's CRLF
hashes:

| File | Our LF hash (correct for this repo) | Upstream CRLF hash |
|------|--------------------------------------|---------------------|
| `dominion-2017-CVR_Export_20170310104116.csv` | `22e4d52c...d7cf` | `8eae0540...def92` |
| `Denver2016Test/CVR_Export_20170804111144.csv` | `fb9edfa1...6e96` | `99a848b6...a6e96` |

The difference in file size is exactly one byte per line (169 lines → 169 bytes
for the dominion file; 14 lines → 14 bytes for the Denver file), confirming the
only difference is CRLF vs LF line endings.

The same CRLF-to-LF issue affected the `Primary/PrimaryDoubled/` files (see
below), where the hashes stored at the CDOS commit were CRLF hashes that no
longer matched the LF files on disk.

All affected hashes in this repo have been corrected to match the actual LF
files present: `CVR-hash.txt`, `TESTING.md`, `HOWTO.md`,
`test/smoketest/main.py`, and `test/Primary/PrimaryDoubled/hashes.txt`.

### 3. New test data added by upstream after the fork

The following files and directories were added to `democracyworks/ColoradoRLA`
after June 2018 and are absent from this repo:

- **`test/test-data/adams-{cvrexport,manifest,phantom}.csv` + `.sha256`** —
  Adams County CVR and manifest exports, added as a second real-county dataset
  for multi-county audit tests.
- **`test/test-data/alamosa-{cvrexport,manifest}.csv` + `.sha256`** — Alamosa
  County exports, similarly added for multi-county coverage.
- **`test/test-data/e-1/` additions** — `arapahoe-missing-two.csv`,
  `tie-proposition107-CVR_Export.csv`, and
  `uncontested-proposition107-CVR_Export.csv`, each with a `.sha256` sidecar,
  covering edge cases (missing ballots, exact ties, uncontested contests).
- **`test/test-data/multi/`** — scripts and data for multi-county audit
  scenarios using the Adams and Alamosa datasets.
- **`test/test-data/DenverCVREdited.csv`** and
  **`test/test-data/Denver_2018General_PublicLatManifest.csv`** — additional
  Denver data for more recent election testing.

### 4. New smoketest scripts added by upstream after the fork

- **`test/smoketest/genelect.py`** (upstream October 2018) — generates
  synthetic elections for parameterised testing; not present in this repo.
- **`test/smoketest/requirements.txt`** — dependency manifest for the
  smoketest Python environment; not present in this repo.

## Files in this repo that are not in the upstream

These were added in the CDOS fork or in subsequent work on this branch and have
no upstream counterpart:

- **`test/Primary/`** — Colorado 2018 Primary election test data, including
  the `PrimaryDoubled/` scenario. This appears to be CDOS-specific test data
  that was never contributed upstream.
- **`test/e-1-20170310104116/`** — CDOS-specific copy of the Arapahoe 2016
  General election CVR export, organized with its manifest and canonical contest
  name mapping (`canonicalContestsAndChoices.csv`). The upstream had an early
  version of this directory that it removed during the June 2019 reorganization.
- **`test/corla-*.psql`** — SQL scripts for inspecting the database during a
  running audit (credential tables, table-size summaries, etc.).
- **`test/zoo/`** — collection of intentionally malformed and edge-case CVR
  files used for parser stress testing.
- **`HOWTO.md`**, **`TESTING.md`**, **`setup-corla-sprite.sh`** — added for the
  Sprite-hosted demo; not relevant to the upstream.

## Practical implications

When pulling in future changes from `democracyworks/ColoradoRLA`, be aware:

1. **Hash files**: The upstream uses `.sha256` sidecars with CRLF hashes; this
   repo uses centralized hash files with LF hashes. Any upstream hash value
   will need to be recomputed against the local LF files before use.
2. **Directory layout**: Upstream paths start with `test/test-data/`; local
   paths start with `test/`. Script paths in `smoketest/main.py` use relative
   `../` references that assume the local layout.
3. **PrimaryDoubled hashes**: The `test/Primary/PrimaryDoubled/hashes.txt` file
   is local-only; it has no upstream equivalent to sync against.
