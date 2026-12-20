[![Apache License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](https://opensource.org/licenses/Apache-2.0) ![dbt logo and version](https://img.shields.io/static/v1?logo=dbt&label=dbt-version&message=1.x&color=orange)

# Medicare ALR Connector

## 🔗 Docs
Check out our [docs](https://thetuvaproject.com/) to learn about the project and how you can use it.
<br/><br/>

## 🧰 What does this repo do?

The Medicare ALR Connector is a dbt package that maps raw Medicare Shared Savings Program Assignment List Report (ALR) data to the enrollment input required by the [Medicare CCLF Connector](https://github.com/tuva-health/medicare_cclf_connector). Together they map the input layer required to run Tuva Core. This connector expects your ALR data to be organized into the tables outlined in this [CMS data dictionary](https://www.cms.gov/media/559411), which is the most recent format CMS uses to distribute ALR files.

Install it as a package in your own dbt project, as [cms_mssp_connector](https://github.com/tuva-health/cms_mssp_connector) does. It brings in the Medicare CCLF Connector (pinned to release `v1.0.4`) and, through it, [Tuva Core](https://github.com/tuva-health/tuva-core) 1.0.0, whose dbt package name is still `the_tuva_project`.
<br/><br/>  

## 🩺 Attributed practice and provider

`provider_attribution` gives each beneficiary-month a practice (TIN) and a provider (NPI) from the ALR file that governs that month:

- **Practice:** the ACO participant TIN with the most primary care services in Table 1-2 (`B_EM_LINE_CNT_T`).
- **Provider:** under that TIN, the individual NPI with the most primary care services in Table 1-4 (`PCS_COUNT`). An NPI with more services under a different TIN is not used.
- **Ties:** a TIN tie on `B_EM_LINE_CNT_T` goes to the lowest `MASTER_ID`, and an NPI tie on `PCS_COUNT` to the lowest `NPI_USED`.
- **Same delivery:** Tables 1-2 and 1-4 are read only from the delivery that governs the month (see [Which file decides each month](#which-file-decides-each-month)), matched on the delivery: the file name without its `_1-<table>.csv` suffix. If a redelivery has no Table 1-2 or 1-4 rows for a beneficiary, their practice and provider are NULL for the months it governs, even when the original delivery had them.
- A beneficiary with no Table 1-2 or 1-4 rows has a NULL practice and provider. The ALR User's Guide, sections 1.2 and 1.4, says this happens for beneficiaries seen only at a CCN (FQHC, RHC, Method II CAH, ETA hospital) or assigned only through voluntary alignment.
- **Person:** `person_id` (and `member_id`, `patient_id`) is the beneficiary's current MBI, not the MBI the ALR lists. The ALR MBI is mapped through the CCLF9 crosswalk, medicare_cclf_connector's `int_beneficiary_xref_deduped`, with the same join medicare_cclf_connector uses for ALR enrollment: the crosswalk's current MBI where the ALR MBI is a previous one, else the ALR MBI. Attribution therefore sits under the same person as eligibility and joins Tuva's `member_month` after an MBI change. If the governing file lists both a previous and the current MBI for the same month, the row from the file ranked first by the governing-file order is kept, then the row already carrying the current MBI, so each person-month has one row (our choice; the ALR spec doesn't cover it).

These rules are our choice. CMS assigns a beneficiary to an ACO, not to a TIN or an NPI inside it, so the spec doesn't pick one. The tie-break is our choice too: CMS breaks ties on the most recent primary care service date (ALR User's Guide v18 §1.4; Assignment Methodology Specifications §2.3.3), and the ALR doesn't include that date. The lowest ID is arbitrary but gives the same answer on every run and every warehouse.

Before v1.0.0:
- Both columns were NULL for every beneficiary on DuckDB, because the TIN and NPI ranking dropped any row with a blank column such as `BENE_HIC_NUM` (TUVA-112). Snowflake was unaffected.
- Ties were broken by whatever order the warehouse returned the rows in, and a redelivered period could pick up the TIN and NPI of the delivery it replaced (TUVA-108).
- `person_id` was the MBI the ALR lists, with no crosswalk, so after an MBI change the months reported under the previous MBI never joined Tuva's `member_month` (TUVA-121).

Up to v1.1.1, a delivery was matched on ACO, performance year, report period and T-stamp. A settlement AALR and the initial assignment can share all four, so their Table 1-2, 1-4, 1-6 and 1-9 rows were pooled (TUVA-152).
<br/><br/>

## 🔌 Database Support

- DuckDB
- Snowflake

These are the warehouses CI builds on every pull request, and the ones the release gate (`CI -- All Warehouses`) builds on before every release (see [integration_tests/README.md](integration_tests/README.md)). Other warehouses may work but are not tested.
<br/><br/>  

## 📦 Supported versions

| | v1.3.0 |
|---|---|
| dbt Core | 1.10.5 or later (Tuva Core's `require-dbt-version` is `>=1.10.5,<3.0.0`). CI runs dbt-core 1.11.17 with dbt-duckdb 1.10.1 and dbt-snowflake 1.12.6 on Python 3.11, pinned in `uv.lock`. |
| Medicare CCLF Connector | `v1.0.4`, installed by this package's `packages.yml`. |
| Tuva Core | 1.0.0 (`tuva-health/tuva-core`, tag `v1.0.0`), installed through the Medicare CCLF Connector. Tuva Project 0.x is not supported. |

v1.0.0 is the first release. Before it, projects pinned an untagged commit, which installed Medicare CCLF Connector 603a258 and the Tuva Project v0.17.2.
<br/><br/>  

## ✅ Quickstart Guide

### Step 1: Install the package
Add the connector to your project's `packages.yml`, pinned to a release tag, and run `dbt deps`:

```yaml
packages:
  - git: "https://github.com/tuva-health/cms_alr_connector.git"
    revision: v1.3.0
```

It installs the Medicare CCLF Connector `v1.0.4` and Tuva Core `v1.0.0`. If your project
declares Tuva Core itself, use the same source, `git: "https://github.com/tuva-health/tuva-core.git"`
at `revision: "v1.0.0"`, not the dbt Hub's `tuva-health/the_tuva_project`: dbt installs a package
name from one source only.
<br/>

### Step 2: Data Preparation

#### Source data:
Load each ALR table into its own table, with every column landed as text. The connector reads six tables through `source('cms_ssp_reports', ...)`; their names are in `models/_sources.yml`:

| ALR table | Source table |
|---|---|
| 1-1 Assigned beneficiaries | `aalr1_assigned_beneficiaries` |
| 1-2 Beneficiary × participant TIN | `aalr2_assigned_beneficiaries_tin` |
| 1-4 Beneficiary × TIN × NPI | `aalr4_assigned_beneficiaries_tin_npi` |
| 1-5 Beneficiary turnover (quarterly only) | `aalr5_beneficiary_turnover` |
| 1-6 Assignable or voluntarily aligned | `aalr6_beneficiaries_assignable_or_voluntary` |
| 1-9 Underserved | `aalr9_beneficiaries_underserved` |

Each table has the CMS columns plus two columns your loader adds: `file_name` (see below) and `directory_name` (where the file came from; carried through, not parsed).

#### File format:
The ALR CSVs are comma-delimited with a header row whose field names are quoted. Strip the quotes from the column names when you load them. Land TINs, CCNs and NPIs (for example `va_tin`, `va_npi`, `master_id`, `npi_used`) as text: TINs and CCNs carry leading zeros that a numeric type drops, and the connector cannot restore them.

#### File name:
The field `file_name` is used throughout this connector to determine the performance year and report period of each row, which decide which file wins when several cover the same month. Set it to the per-table CSV's file name only, without the directory. The connector splits it on `.`:

| Report | `file_name` |
|---|---|
| Quarterly ALR | `P.A<ACO>.ACO.QALR.<PY>Q<n>.D<YY>9999.T<nnnnnnn>_1-<table>.csv`, e.g. `...QALR.2025Q3.D259999...` |
| Annual (benchmark) ALR | `P.A<ACO>.ACO.AALR.Y<yyyy>.D<YY>9999.T<nnnnnnn>_1-<table>.csv`, with `<yyyy>` before the performance year, e.g. `...AALR.Y2023.D259999...` |
| Initial assignment ALR (HASSGN bundle), through PY2026 | `P.A<ACO>.ACO.AALR.D<YY>9999.T<nnnnnnn>_1-<table>.csv`, with no period part |
| Initial assignment ALR (HASSGN bundle), from PY2027 | `HALR.A<ACO>.Y<yyyy>_1-<table>.csv`, with `<yyyy>` the performance year, e.g. `HALR.A<ACO>.Y2027_1-1.csv` |
| Settlement ALR (STLMT bundle) | `P.A<ACO>.ACO.AALR.Y<yyyy>.D<YY>9999.T<nnnnnnn>_1-<table>.csv`, with `<yyyy>` the performance year itself, e.g. `...AALR.Y2025.D259999...` |

The fourth part is the report type (`QALR` or `AALR`) and the fifth the report period (`<PY>Q<n>` or `Y<yyyy>`). The two digits after `D` in the sixth part give the performance year (`D25…` is PY 2025). A name with no period part is read as the initial assignment for PY 20YY, with period `Y20YY`.

From PY2027 the HASSGN bundle holds the table CSVs in a plain folder (`Y2027_ALR/`), where earlier years had a nested zip, and the CSV name is `HALR.A<ACO>.Y<yyyy>_1-<table>.csv`: no `P.`, `ACO`, `D` or `T` part. The connector reads a name whose first part is `HALR` as the initial assignment for performance year `<yyyy>`, with period `Y<yyyy>`. This rests on the one delivery in this shape seen so far, a PY2027 initial assignment. The name has no T-stamp, so a redelivery would carry the same `file_name` as the delivery it replaces: load only one delivery of such a file. If CMS ships a benchmark-year or settlement ALR under the same name shape, it would be read as an initial assignment, and the rule will need revisiting.

The staging models' `alr_file_type` classifies each file as `quarterly`, `initial`, `benchmark` or `settlement` from these parts, and `delivery_id` (the file name without `_1-<table>.csv`) identifies its delivery; the connector joins one ALR table to another on `delivery_id`. The performance year, period and `alr_file_type` are joined to the `mssp_file_parameters` seed, whose `priority` picks the file that wins: lower is preferred.

**Settlement ALRs never govern a month.** CMS's final settlement bundle for a performance year carries an AALR for that year, CMS's final list of the beneficiaries it reconciles the year on. It has the same performance year and period as the year's initial assignment, and CMS can ship both under one T-stamp (`D259999.T0000000`). The connector classifies it as `settlement`, and its `mssp_file_parameters` row (with no `priority`) maps its `EnrollFlag1`..`EnrollFlag12` onto January to December of the performance year. It is kept out of `aalr_history` and `aalr_governing_file` explicitly, so `enrollment`, `provider_attribution` and every model they feed keep the quarterly, initial and benchmark ALRs, the files a projection is built from (TUVA-113).

The settlement sits beside them in its own model, `aalr_settlement_population`: one row per beneficiary and settlement delivery, with the delivery's Table 1-1 row (EnrollFlags, CMS-HCC scores, HCC flags), its top TIN and NPI (Tables 1-2 and 1-4, picked as for attribution), and its Table 1-6 and 1-9 fields, including the person-years `bene_psnyrs` and `bene_psnyrs_lis_dual`. Every table is joined on the delivery. A STLMT bundle comes in an embargoed (`T0000000`) and an unembargoed (`T1111111`) copy. In the one real bundle seen so far, the settlement workbook shipped byte-identical in both, but the settlement AALR only in the embargoed copy. The model still handles a settlement AALR delivered more than once: it keeps every delivery, and `is_latest_delivery` marks the latest T-stamp's rows, the ones to use (the only delivery's, when there is one). Up to v1.1.1 a settlement AALR was read as the performance year's initial assignment (TUVA-152).

#### Benchmark files:
A benchmark AALR (`AALR.Y<yyyy>`, `<yyyy>` before the performance year) covers calendar year `<yyyy>`. The seed's benchmark rows are the three years before each performance year, which are the benchmark years only in the **first** performance year of an agreement period. Benchmark years are fixed for the whole agreement period:

- 42 CFR 425.652(a)(9): in the second and later performance years the benchmark is adjusted, still taking into account "the 3 most recent years prior to the start of the agreement period" (425.601(a)(9) has the same wording for agreements from July 2019 to 2023).
- CMS's Shared Savings and Losses, Assignment and Quality Performance Standard Methodology Specifications, §4.1.3: the annual adjustment is "based on the same 3 benchmark years". Appendix B, Table 9 gives an agreement starting in 2022: its PY2025 benchmark years are 2019 to 2021.
- ALR and ASR User's Guide, Appendix Table 6: the Preliminary and Adjusted Historical Benchmark package (BNMRK, March of the performance year) has an "ALR for each BY". The 2026 report schedule sends the adjusted package to ACOs in an agreement period that began before the performance year, when their participant list, assignment methodology or the regulations changed.

So an ACO past its agreement's first year gets benchmark AALRs for years the seed has no row for, for example `AALR.Y2021.D259999` for an agreement that started in 2024. The connector derives their parameters in `aalr_file_parameters`: calendar year `<yyyy>` and the seed's benchmark priority, the same as every benchmark row in the seed. Up to v1.1.1 such a file got 12 rows per beneficiary with a NULL `enroll_month` in `aalr_history`, which failed `aalr_history`'s uniqueness test and covered no month (TUVA-164).

#### Files with no parameters row:
Only benchmark parameters are derived. Quarterly and initial periods aren't calendar years. Any other file that matches no `mssp_file_parameters` row fails the `alr_file_without_file_parameters` test. That covers a quarterly or initial file for a performance year the seed doesn't cover yet, a settlement the seed has no row for, or a name `alr_file_type` can't classify. The failure lists each file's `delivery_id`, with the performance year, period and `alr_file_type` read from its name. The file reaches no model past staging, so its months are missing from `enrollment` until a release adds its seed row. To build anyway, downgrade the test in your project:

```yaml
data_tests:
  cms_aalr_connector:
    alr_file_without_file_parameters:
      +severity: warn
```

#### Which file decides each month:
Several ALRs cover the same months: the quarterly ALRs of a performance year overlap each other, the benchmark ALRs overlap the quarterlies, and the next performance year's reports overlap the current one. For each month the connector picks **one governing file** per ACO, and that file alone decides who is enrolled:

1. Take the **earliest performance year** with a file that covers the month. A closed performance year is final, so a later year's reports never rewrite it.
2. Within that year, take the **last file in the order initial < Q1 < Q2 < Q3 < Q4 < benchmark** (the `priority` column of `mssp_file_parameters`). The benchmark ALR is last only within its own performance year.
3. If the same period was delivered more than once, the **later T-stamp** wins.

Benchmark ALRs ship with a later performance year than the year they cover: in the first year of an agreement period, PY2025 delivers Y2022..Y2024 (see [Benchmark files](#benchmark-files) for later years). Once an earlier performance year's own files cover a calendar year (PY2024 Q4 covers 2024), a later year's benchmark never governs those months. A benchmark governs only months that no file from an earlier performance year covers. When the same benchmark year arrives with more than one performance year, the earliest performance year's copy governs.

The governing file supplies all of the month's ALR-sourced fields: enrollment status, risk scores and HCC flags, demographics, TIN/NPI attribution, and the Table 1-6 and 1-9 fields. CCLF's `data_sharing_flag` is separate: it comes from the CCLF8 demographics in `medicare_cclf_connector`, so the choice of ALR doesn't affect it.

A file covers the twelve months its `EnrollFlag1`..`EnrollFlag12` map onto, counted from the file's `period_start_date` in `mssp_file_parameters`. **A beneficiary the governing file does not list is not enrolled for that month**, even if an earlier or later file lists them. For example, a beneficiary dropped from 2025Q3 is not enrolled in any 2025Q3 month, and one removed in a redelivery is not enrolled in the months it governs.

To see the rule play out month by month, open [docs/alr-month-precedence.html](docs/alr-month-precedence.html), an interactive page with guided walkthroughs. GitHub shows the page's source rather than the page, so download the file (**Download raw file**) and open it in a browser.

A settlement ALR is never one of these files; see [File name](#file-name) above.

The CMS ALR documentation doesn't say how overlapping reports combine, so this rule is our choice. It replaces an earlier one that picked the earliest file per beneficiary, which kept such beneficiaries enrolled from a superseded file and, after an MBI change, could enroll the same person twice in a month. The governing file for each month is in the `aalr_governing_file` model.

`aalr_history_filtered` no longer has the Table 1-5 turnover reasons (`plur_r05` .. `nofnd_r06`). A beneficiary assigned in the governing file is never in that file's Table 1-5, so on those rows the reasons could only be empty. Before, a beneficiary who dropped out in one quarter and came back in the governing file carried the old reason on months where they are assigned. `aalr_history` still carries the performance year's latest reason on every row.

#### Enrollment flag:
`enrollment.enroll_flag` is the month's `EnrollFlag` from Table 1-1 (`EnrollFlag1`..`EnrollFlag12`, the
column for that month), read from the governing file: `1` ESRD, `2` Disabled, `3` Aged/Dual,
`4` Aged/Non-Dual. CMS's `0` (not eligible) never appears, because a month flagged `0` has no row.
It is an integer, and is on every row (added in v1.1.0; earlier releases filtered on it without
publishing it).

#### Risk scores:
CMS ships the CMS-HCC risk scores (`bene_rsk_r_scre_01` to `_12`, `esrd_score`, `dis_score`,
`agdu_score`, `agnd_score` and their `dem_*` counterparts) and the person-years fractions
(`bene_psnyrs_dual` in Table 1-1, `bene_psnyrs` and `bene_psnyrs_lis_dual` in Table 1-9) with up to
14 decimals. The connector keeps every one of those digits: the `cast_score` macro types these
columns as `numeric(38,14)`, on the staging models and all the way through to `enrollment` and
`aalr_history_filtered`. The Table 1-9 person-years are fractions of a year (for example 0.75 for 9
eligible months), not whole years. Counts and dollar amounts keep the `numeric(38,2)` of `cast_numeric`.
Land the score columns as text or as a numeric type with at least the decimals CMS publishes; a
source table that rounds them cannot be repaired here.

#### Birth and death dates:
CMS ships `BENE_BRTH_DT` and `BENE_DEATH_DT` in Tables 1-1, 1-2 and 1-4 to 1-6 as 10-character
`MM/DD/YYYY` text. The ALR data dictionary says "mm-dd-yyyy", but in a full set of real quarterly and
annual ALR deliveries (27 tables) every filled birth and death date had the shape `99/99/9999`: no
hyphenated or ISO values. The connector parses them with that format on every supported warehouse,
so `bene_birth_date` and `bene_death_date` in `enrollment` are populated on DuckDB as well as
Snowflake; before, a plain cast left them NULL on DuckDB. Land these columns as text
exactly as CMS sends them. A value in any other format, such as an ISO `YYYY-MM-DD` date, reads as
NULL (our choice: the format is fixed by CMS, and guessing would accept day/month swaps silently).
<br/><br/>

### Step 3: Configure your project
Set these vars in your project's `dbt_project.yml`:

```yaml
flags:
  require_ref_searches_node_package_before_root: true   # Tuva Core 1.0 requires it

vars:
  input_database: <database holding the raw ALR and CCLF tables>
  input_schema: <schema holding the raw ALR and CCLF tables>
  cms_alr_connector: true      # the CCLF connector takes enrollment from this connector
  claims_enabled: true
  provider_attribution_enabled: true
```

dbt reads `flags:` only from the root project, so the connector's own flag does not apply when it
is installed as a package; set it in the project that runs `dbt build`. Tuva Core 1.0 reads its
feature vars (`claims_enabled`, `provider_attribution_enabled`) as native YAML booleans: a quoted
`'true'` is rejected.

`provider_attribution` matches the Tuva Core 1.0 input layer contract: besides the attribution
columns it carries `file_name` (the governing ALR's Table 1-1 file) and `ingest_datetime` (that
file's period end, the same value `enrollment` publishes as `file_date`).

The connector always reads its tables through `source()` and ships no demo data. Releases before
v1.0.0 had a `demo_data_only` var that disabled the ALR sources, and the Medicare CCLF Connector
commit they pinned read it too. Neither reads it now, so remove it from your project; setting it
has no effect. [integration_tests/dbt_project.yml](integration_tests/dbt_project.yml) lists every
var the connector and its packages read.
<br/><br/> 

### Step 4: Run
Run the connectors and Tuva Core, for example with `dbt build` from your project's root folder.

Now you're ready to do claims data analytics!
<br/><br/>

## 🧪 Development

The `integration_tests` project installs this connector from the working tree, loads fixture seeds where `source()` expects the raw ALR and CCLF tables, and builds the connector against them. CI runs it on DuckDB and Snowflake. From the repo root, `scripts/dbt-local` runs dbt against it with the uv-locked toolchain; see [integration_tests/README.md](integration_tests/README.md).
<br/><br/>

## 🚀 Releasing

The `version:` in `dbt_project.yml` is the release version. Releases are tagged `v<version>`
(for example `v1.0.0`). There is no changelog: release notes are generated from the merged PRs,
grouped by their release label (see `.github/release.yml`). Every PR into `main` carries exactly
one of `breaking-change`, `enhancement`, `bug`, `docs` or `ignore-for-release`; the
`release label` check enforces it. The required checks and commit statuses are described in
[integration_tests/README.md](integration_tests/README.md#ci).

To cut a release:

1. Open a PR from a branch in this repository that bumps `version:` in `dbt_project.yml`.
   A version ending in `-rc` makes a prerelease.
2. Run **Actions → CI -- All Warehouses → Run workflow** from `main` with the PR number.
   It builds the PR's test merge on every supported warehouse and posts the
   `CI / All Warehouses` status on the PR. Merge only once it passes for the PR's current
   head; rerun it after any new push or a change to `main`.
3. Merge. `create-release.yml` tags the merge commit `v<version>` and creates a **draft**
   GitHub Release with generated notes.
4. Review the draft's notes, then publish it (tick "Set as the latest release" unless it is a
   prerelease).

If the workflow fails after the merge, rerun it with **Actions → Create Release → Run
workflow** from `main`; it reuses an existing tag only when the tag points to the current
`main` commit.

The first release, `v1.0.0`, follows the same steps: `main` had `version: '0.1.0'` and no tag,
so the release PR's bump to `1.0.0` triggers the workflow on merge. With no earlier release, the
generated notes cover every merged PR in the repository's history, so edit the draft before
publishing it.

Projects install a release by tag:

```yaml
packages:
  - git: https://github.com/tuva-health/cms_alr_connector.git
    revision: v1.3.0
```
<br/><br/>

## 🙋🏻‍♀️ How do I contribute?
Have an opinion on the mappings? Notice any bugs when installing and running the project?
If so, we highly encourage and welcome feedback!  While we work on a formal process in Github, we can be easily reached on our Slack community.
<br/><br/>

## 🤝 Join our community!
Join our growing community of healthcare data practitioners on [Slack](https://join.slack.com/t/thetuvaproject/shared_invite/zt-16iz61187-G522Mc2WGA2mHF57e0il0Q)!
