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
| 1 | Demographics | EFU patients (242) | `efu_listingstatus` | 60 rows incl. comorbidity history, `map_day0_avg`, `total_albumin`, `HRS_criteria_3`, `rrt_any`, `time_to_rrt`, `discont_meld_3`, `MELD3_dif_ontreatment`, 8 AE flags, `noso_infection` |
| 2 | EFU summary | EFU patients (242) | `efu_listingstatus` | all 38 EFU fields + `MELD3_dif_ontreatment`, `day0_meld_3`, `discont_meld_3`, `any_ae` (43) |
| 3 | HRS reversal | `efu_listingstatus == 1` (95) | none (unstratified) | 7 rows: route, `albumin_terli`, `total_albumin`, HRS response/reversal, `UNOS` |
| 4a | Response factors | `efu_listingstatus == 1` (95) | `hrs_responders_cat_2` | 65 rows: severity, both banded creatinines, RRT, EFU outcomes, ICU/discharge, AEs, `rrt_prelt`/`rrt_postlt`/`lt_90`/`lt_1yr` |
| 4b | Response factors | `efu_lt == 1` (73) | `hrs_responders_cat_2` | 64 — same minus the constant `efu_lt` |
| 5 | Severity & respiratory failure | `any_ae == 1` (42) | `terli_ae_respfail` (19 / 23) | 14 rows: admission severity, albumin, ICU, HRS criteria |
| 6a | OPTN region characteristics | EFU patients (243) | rows are regions | MELD 3.0 on treatment, listing and transplant rates. **No tests** |
| 6b | Days to transplant by region | `efu_lt == 1` (73) | rows are regions | `efu_dayslt` median [IQR]. **No tests** |
| S1 | EFU summary | EFU patients (243) | `listed_transplant` | superseded by Table 2; kept from the earlier request |

Table 3 uses a local `create_table_one_overall()` (tableone with no `strata`) since the shared helper requires a stratifier. Tables 6a/6b are built directly with dplyr because the request asked for counts with no significance tests.

### Time-to-event analyses (Fine–Gray, `tidycmprsk::crr`)

All compare overall response vs no response, adjusted for age + MELD 3.0, each reported twice (`day0_meld_3`, missing for 57, and the complete `admit_meld_3`).

| # | Event | Competing | Cohort | Result (day-0 MELD) |
|:--|:--|:--|:--|:--|
| 1 | RRT at any time (cumulative incidence) | death | waitlisted (95) | 1-yr 66.7 % vs 36.5 %, Gray's p < 0.001 |
| 2 | Liver transplant | death | waitlisted (95) | sHR 1.16 (0.69–1.95), p = 0.57 |
| 3 | 90-day death | liver transplant | all EFU | sHR 0.67 (0.43–1.07), p = 0.093 |
| 4 | 1-year death | liver transplant | all EFU | sHR 0.79 (0.52–1.22), p = 0.29 |

Clocks are shifted to terlipressin initiation (day 0) and floored at 0. Analysis 3 uses the shared pipeline's `time_to_death_90days_cmp` so it stays comparable with the other HARMONY papers; analysis 4 is built from the EFU records, the only 1-year source. The two sources disagree for 15 patients at 90 days — see *Data QC* on the page.

## Project-Derived Variables

**All of them live in `Code/project_variables.R`**, in `add_project_vars()`, which `docs/analysis.qmd` and `Code/export_analysis_data.R` both source. Add or change a variable there, never in one of the two callers.

| Variable | Definition | Count |
|:--|:--|:--|
| `albumin_terli` | 1 if `total_albumin > 0` | 181 / 243 |
| `rrt_any` | RRT at **any** time (confirmed 2026-12-08): the 6 post-discharge follow-up flags **OR** any `terli_rrtmod_day1..13 ∈ {1,2}` **OR** `rrt == 1`. `rrt == 2` ("needed but not a candidate") does not count. Strict superset of `rrt_2` | 87 / 243 (arms: 21 / 27 / 75) |
| `time_to_rrt` | `efu_daysrrtstart − days_to_terli_initiation_day0` | 43 patients |
| `efu_removed` | `efu_listing == 0` and `efu_listingstatus == 1` | 17 |
| `icu_los` | `days_to_icu_dc − days_to_icu_admit` (one negative → `NA`) | 122 |
| `map_day0_avg` | mean of `map_terli_day0_time0..3` after `0 → NA` | 243 |
| `RRT_timepoint` | 1 if `efu_dayslt > efu_daysrrtstart`, 2 if `≤`, else `NA` | 23 (12 / 11) |
| `rrt_prelt` | `transplant_lt == 1` and (`efu_dayslt > days_to_rrt` or any `terli_rrtmod_dayN ∈ {1,2}`) | 18 |
| `rrt_postlt` | `efu_daysrrtstart ≥ efu_dayslt` | 11 |
| `lt_90` / `lt_1yr` | transplant within 90 / 365 d of discharge; 0 when it never happened | 61 / 73 |
| `wl_removal_90` / `_1yr` | waitlist removal within 90 / 365 d of discharge; 0 when it never happened | 28 / 34 |
| `UNOS` | OPTN region by site code. **MMC = 9** (confirmed 2026-12-08); Mayo split by ID range (1–4 → 3, 29–43 → 5) | 243 assigned; 1/2/3/4/5/7/9/10 = 52/13/13/15/44/39/4/63 |
| `discont_meld_3` | MELD 3.0 from the daily labs at `N = Discont_Day`, components median-imputed; formula identical to the pipeline's `day0_meld_3` so the difference is meaningful. `discont_meld_3_raw` = unimputed | 243 (raw: 178) |
| `MELD3_dif_ontreatment` | `day0_meld_3 − discont_meld_3` | 186 (limited by `day0_meld_3`) |
| `scr_terli_day0_cat`, `baseline_scr_new_2_cat` | the `<3 / ≥3–<5 / ≥5` bands; **both** are reported in Tables 4a and 4b (confirmed 2026-12-08) | day 0 fills all 3 bands; the baseline's `≥5` band is empty |
| `ana_*` | competing-risk times and statuses for the four analyses | — |

Tables use the shared pipeline's `create_table_one()` — since 2026-09-15 it is tableone-only (`CreateTableOne()` → CSV in `docs/tables/`, returns `knitr::kable()` of the same matrix; pass `caption =`). Bug S1 (table1 Overall-column p-values) is fixed upstream; see `notes/BUGS.md` (local only).

## Data Caveats (details and cross-project status in `notes/BUGS.md` — local, gitignored)

- `map_terli_day0_time0..3` contain `0` placeholders; `map_day0_avg` recodes `0` → `NA` before averaging.
- The day-1 MAP field exported as `map_terli_time1_day1` is renamed to `map_terli_day1_time1` by the shared pipeline (fixed 2026-10-06); day 1 is not used here, but note `map_terli_day1_time2` holds an implausible 427 mmHg.
- `mean_map_day0` from the shared pipeline is fixed (S2) but still averages `0` placeholders (S3); this project uses `map_day0_avg` (`0 → NA` first).
- `albumintotal_terli_dayN` = grams of albumin **given** on day N (→ `total_albumin`); `alb_terli_dayN` = **serum** albumin. The legacy `.Rmd`s confused the two.
- One `efu_lttbili` value is a below-detection string; `parse_number()` keeps the limit value.
- Table 4 row-name mapping: `rrt_any` → `rrt_2`, `time_to_rrt` → `days_to_rrt`, `icu_los` → derived as `days_to_icu_dc − days_to_icu_admit` (1 negative value set to NA), `discont_reason_terli_dayN` → `discont_reason_terli`, avg day-0 MAP → `map_day0_avg`.
- `baseline_scr_new_2` is a **pre-admission baseline** creatinine (median 1.11, max 3.66), so the requested <3 / ≥3–<5 / ≥5 bands leave the top band **empty**. Resolved 2026-12-08: report both it and `scr_terli_day0` and let authors choose.
- The **daily** lab fields hold entry errors the day-0 fields do not: a sodium of **1414 mmol/L** and an INR of **30.9** at `Discont_Day`. `add_project_vars()` screens impossible values to `NA` before computing `discont_meld_3` (wide limits: bili 0.1–100, INR 0.5–20, SCr 0.1–30, Na 100–180, albumin 0.5–7); left in place they produced a MELD 3.0 of −632. Worth correcting at source.
- **65 / 243 patients (27 %)** need at least one median-imputed MELD 3.0 component at `Discont_Day` (131 values); `inr_terli_dayN` is the weakest field. `discont_meld_3_raw` (178 complete) is the sensitivity version.
- The registry's own 90-day outcome and the same quantity rebuilt from the EFU records **disagree for 15 patients** (6 registry-censored but EFU-dead, 6 the reverse). IDs in `data/QC_90day_source_disagreement.csv` (gitignored). Analysis 3 uses the registry variables; analysis 4 has only the EFU source.
- `terli_rrtmod_day0` **does not exist** — the REDCap field starts at day 1. Day-0 in-hospital RRT is caught by the `rrt == 1` arm of `rrt_any`.
- `lt_1yr` is constant (100 %) in the Table 4b cohort — every transplant happened within a year of discharge — so its p-value is `NA`. The row is kept because the request asks for it.
- `total_albumin` counts a patient as 0 g when the grams field was never filled; `total_albumin_incomplete` (export script) flags the 1 patient where albumin was recorded as given but no grams entered.
- The master xlsx stores `child_pugh_score` and `dosechange_day` values that disagree with what the shared pipeline recomputes (153 and 47 patients). The pipeline values are the ones used everywhere here — worth resolving upstream.

## Repository Layout

| Path | Description |
|:---|:---|
| `docs/analysis.qmd` | Canonical analysis — sources the shared pipeline |
| `docs/index.qmd` | Project summary page |
| `docs/efu_variables.qmd` | EFU data dictionary page |
| `docs/updates.qmd` | Update tracker — data drops, request-by-request change log, implementation status, open decisions. **Keep current whenever a new request doc arrives or work lands.** Source-only since 2026-12-08: no navbar tab and excluded from the render list in `docs/_quarto.yml`, so it is not published. The dates live on the site in the *Analysis* page's scope table and table captions instead |
| `notes/BUGS.md` | Bug tracker (S = shared pipeline, L = legacy scripts, D = EFU data) — **local only, gitignored; never add it to the website or the repo** (user preference) |
| `docs/_quarto.yml` | Site config |
| `docs/{redcap,derived}_variables.qmd` | Symlinks to the main project's variable dictionaries |
| `docs/tables/` | CSV table outputs |
| `Code/project_variables.R` | **Single source of truth for every project-derived variable** (`add_project_vars()`, `norm_id()`, `assign_unos()`, `meld_3()`, `lt_project_vars`). Sourced by `docs/analysis.qmd` and the export script |
| `Code/export_analysis_data.R` | Rebuilds the full analysis dataset (master + EFU + derived) and writes `data/LT_EFU_analysis_data_<MMDDYYYY>.xlsx` + `.rds` (currently 243 × 1787, 46 project-derived columns). Run with `Rscript "Code/export_analysis_data.R"` from the project root |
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
