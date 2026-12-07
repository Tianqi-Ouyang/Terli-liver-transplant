# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

HARMONY Terlipressin **Liver Transplant** sub-project — 1-year extended follow-up (EFU) of transplant listing, liver transplantation, RRT, readmission and survival in HRS-AKI patients treated with terlipressin. Shared context (master dataset, shared pipeline, derived variables, coding conventions) lives in the parent `CLAUDE.md` one level up and applies here.

## Data Sources

| Source | Path | Notes |
|:--|:--|:--|
| Master dataset | `/Users/to909/Desktop/Terlipressin projects/Terlipressin/data/final_master_01282026.xlsx` (via shared pipeline) | n = 243, locked |
| EFU site files | `/Users/to909/Partners HealthCare Dropbox/Tianqi Ouyang/Extended Data Collection/Finalized Files/09SEP2026/*_09092026.csv` | 13 sites, 222 rows, 42 columns; no dates (only `efu_days*` counts from index admission) |
| EFU site file — CSF | `data/CSF_11292026.csv` (project folder, gitignored) | Submitted 2026-11-29, same 42-column schema, 22 rows. Kept in `data/` at the user's request; both import paths read it alongside the Dropbox folder |
| EFU data dictionary | `EFU_DataDictionary.csv` (repo root) | REDCap export; rendered on the *EFU Variables* page |

**Never commit patient-level data.** The EFU CSVs and the master xlsx are loaded by absolute path at render time; `.gitignore` blocks `data/` and `*.xlsx`. The GitHub repo is public.

## Cohort & Join

- EFU rows are joined to `master` on a **normalized study ID** (`id_key`: upper-case prefix + integer; `YAL` → `YALE`) because the EFU export formats Yale IDs as `YAL-00N` while the master uses `Yale-N`.
- **Analytic cohort = 242.** 244 EFU rows across 14 files → 243 match a master patient (one CCF row does not) → 242 have a recorded `efu_listingstatus`, which Tables 1–4 require. Since CSF arrived, **all 243 master patients have EFU data**. Listed cohort = 95, transplanted = 73. Only Supplementary Table S1 uses all 243. (`MCX` = Mayo + MCM.)
- `listed_transplant` (index hospitalization, shared pipeline) and `efu_listingstatus` (any time ≤ 1 yr, EFU) are different stratifiers — see the cross-tab in `docs/analysis.qmd`.

## Analysis Scope (`docs/analysis.qmd`)

| # | Output | Cohort | Stratifier | Rows |
|:--|:--|:--|:--|:--|
| 1 | Demographics | EFU patients | `efu_listingstatus` | 47 rows incl. comorbidity history, `map_day0_avg`, `total_albumin`, `HRS_criteria_3`, `rrt_any`, `time_to_rrt` |
| 2 | EFU summary | EFU patients | `efu_listingstatus` | all 38 EFU fields |
| 3 | HRS reversal | `efu_listingstatus == 1` | none (unstratified) | route, `albumin_terli`, `total_albumin`, HRS response/reversal |
| 4a | Response factors | `efu_listingstatus == 1` (n = 95) | `hrs_responders_cat_2` | 58 rows: severity, RRT, EFU outcomes, ICU/discharge, AEs |
| 4b | Response factors | `efu_lt == 1` (n = 73) | `hrs_responders_cat_2` | same minus the constant `efu_lt` |
| S1 | EFU summary | EFU patients | `listed_transplant` | superseded by Table 2; kept from the earlier request |

Table 3 uses a local `create_table_one_overall()` (tableone with no `strata`) since the shared helper requires a stratifier.

## Project-Derived Variables (2026-11-16 request)

| Variable | Definition |
|:--|:--|
| `albumin_terli` | 1 if `total_albumin > 0`, else 0 (62 / 181) |
| `rrt_any` | 1 if any of `efu_90_rrt`, `efu_90lt_rrt`, `efu_180_rrt`, `efu_180lt_rrt`, `efu_1yr_rrt`, `efu_1yrlt_rrt` = 1, else 0 (227 / 16). **Not the same as `rrt_2`** (any RRT incl. in-hospital, 168/75) — they agree for only 166/243 |
| `time_to_rrt` | `efu_daysrrtstart − days_to_terli_initiation_day0` (days from terlipressin start; 42 patients, median 14) |
| `efu_removed` | 1 if `efu_listing == 0` and `efu_listingstatus == 1` (waitlist removal; 17 patients). Created but not currently in any table |
| `icu_los` | `days_to_icu_dc − days_to_icu_admit` (122 patients; one negative value set to `NA`) |
| `map_day0_avg` | mean of `map_terli_day0_time0..3` after `0 → NA` |

Tables use the shared pipeline's `create_table_one()` — since 2026-09-15 it is tableone-only (`CreateTableOne()` → CSV in `docs/tables/`, returns `knitr::kable()` of the same matrix; pass `caption =`). Bug S1 (table1 Overall-column p-values) is fixed upstream; see `notes/BUGS.md` (local only).

## Data Caveats (details and cross-project status in `notes/BUGS.md` — local, gitignored)

- `map_terli_day0_time0..3` contain `0` placeholders; `map_day0_avg` recodes `0` → `NA` before averaging.
- The day-1 MAP field exported as `map_terli_time1_day1` is renamed to `map_terli_day1_time1` by the shared pipeline (fixed 2026-10-06); day 1 is not used here, but note `map_terli_day1_time2` holds an implausible 427 mmHg.
- `mean_map_day0` from the shared pipeline is fixed (S2) but still averages `0` placeholders (S3); this project uses `map_day0_avg` (`0 → NA` first).
- `albumintotal_terli_dayN` = grams of albumin **given** on day N (→ `total_albumin`); `alb_terli_dayN` = **serum** albumin. The legacy `.Rmd`s confused the two.
- One `efu_lttbili` value is a below-detection string; `parse_number()` keeps the limit value.
- Table 4 row-name mapping: `rrt_any` → `rrt_2`, `time_to_rrt` → `days_to_rrt`, `icu_los` → derived as `days_to_icu_dc − days_to_icu_admit` (1 negative value set to NA), `discont_reason_terli_dayN` → `discont_reason_terli`, avg day-0 MAP → `map_day0_avg`.
- `baseline_scr_new_2` is a **pre-admission baseline** creatinine (median 1.11, max 3.66), so the requested <3 / ≥3–<5 / ≥5 bands give 208 / 8 / **0** — the top band is empty. `scr_terli_day0` (146/87/10) or `peakhospit_scr` (92/111/38) fit those thresholds; confirm which was intended.
- `total_albumin` counts a patient as 0 g when the grams field was never filled; `total_albumin_incomplete` (export script) flags the 1 patient where albumin was recorded as given but no grams entered.
- The master xlsx stores `child_pugh_score` and `dosechange_day` values that disagree with what the shared pipeline recomputes (153 and 47 patients). The pipeline values are the ones used everywhere here — worth resolving upstream.

## Repository Layout

| Path | Description |
|:---|:---|
| `docs/analysis.qmd` | Canonical analysis — sources the shared pipeline |
| `docs/index.qmd` | Project summary page |
| `docs/efu_variables.qmd` | EFU data dictionary page |
| `docs/updates.qmd` | Update tracker — data drops, request-by-request change log, implementation status, open decisions. **Keep current whenever a new request doc arrives or work lands.** |
| `notes/BUGS.md` | Bug tracker (S = shared pipeline, L = legacy scripts, D = EFU data) — **local only, gitignored; never add it to the website or the repo** (user preference) |
| `docs/_quarto.yml` | Site config |
| `docs/{redcap,derived}_variables.qmd` | Symlinks to the main project's variable dictionaries |
| `docs/tables/` | CSV table outputs |
| `Code/export_analysis_data.R` | Rebuilds the full analysis dataset (master + EFU + derived) and writes `data/LT_EFU_analysis_data_<MMDDYYYY>.xlsx` + `.rds`. Run with `Rscript "Code/export_analysis_data.R"` from the project root |
| `data/` | **Patient-level exports — gitignored, never commit or publish** |
| `Code/*.Rmd` | Legacy analyst scripts (Sep–Nov 2025) — superseded; their bugs are listed in `notes/BUGS.md` |
| `Requests/*.docx` | Original analysis request documents |
| `Results/` | Legacy outputs |

## Rendering & Git

```bash
# Render the Quarto site (outputs to docs/_site/)
quarto render docs/

# Publish to GitHub Pages (builds into the gh-pages branch)
quarto publish gh-pages docs/ --no-prompt --no-browser
```

The GitHub remote is <https://github.com/Tianqi-Ouyang/Terli-liver-transplant.git>; the site is served from the `gh-pages` branch.
