# ---------------------------------------------------------------------------
# Project-derived variables for the HARMONY Liver Transplant sub-project.
#
# Sourced by BOTH docs/analysis.qmd and Code/export_analysis_data.R so the
# published tables and the exported patient-level dataset can never drift.
#
# Everything here runs on the JOINED frame (master from the shared pipeline
# left_join'ed to the EFU site files on `id_key`).
#
# Requires: dplyr / tidyr / stringr (loaded by the caller).
# ---------------------------------------------------------------------------

## -- Study-ID normalization -------------------------------------------------
# EFU exports format Yale IDs as `YAL-003`; the master uses `Yale-3`.
norm_id <- function(x) {
  x      <- stringr::str_trim(x)
  prefix <- toupper(stringr::str_extract(x, "^[A-Za-z]+"))
  prefix <- dplyr::if_else(prefix == "YAL", "YALE", prefix)
  number <- as.integer(stringr::str_extract(x, "[0-9]+$"))
  paste0(prefix, "-", number)
}

## -- OPTN / UNOS region by site ---------------------------------------------
# Mapping from the 2026-12-06 request. MMC is absent from that table and was
# confirmed as region 9 by the study team on 2026-12-08. Mayo splits by
# study-ID range: 1-4 = Mayo Florida (region 3), 29-43 = Mayo Arizona
# (region 5); the data holds exactly those IDs.
unos_region <- c(BID = 1L, BSW = 4L, CCF = 10L, CPM = 5L, CSF = 5L,
                 INU = 10L, MCM = 7L, MGH = 1L, MMC = 9L, NWM = 7L,
                 OCH = 3L, PEN = 2L, UNM = 5L, YALE = 1L)

assign_unos <- function(id_key) {
  prefix <- stringr::str_extract(id_key, "^[A-Z]+")
  number <- as.integer(stringr::str_extract(id_key, "[0-9]+$"))
  dplyr::if_else(prefix == "MAYO",
                 dplyr::if_else(number <= 4L, 3L, 5L),
                 unname(unos_region[prefix]))
}

## -- MELD 3.0 ---------------------------------------------------------------
# Identical in form to the shared pipeline's day0_meld_3 / admit_meld_3 (same
# coefficients, same creatinine clamp to [1, 4], sodium NOT clamped), so
# discont_meld_3 is directly comparable with day0_meld_3 and the difference
# MELD3_dif_ontreatment is meaningful.
meld_3 <- function(bili, inr, scr, sodium, alb, sex_male) {
  scr_adj <- dplyr::case_when(scr < 1 ~ 1, scr >= 4 ~ 4, TRUE ~ scr)
  round(
    dplyr::if_else(sex_male == 0, 1.33, 0) +
      4.56 * log(bili) + 0.82 * (137 - sodium) -
      0.24 * (137 - sodium) * log(bili) + 9.09 * log(inr) +
      11.14 * log(scr_adj) + 1.85 * (3.5 - alb) -
      1.83 * (3.5 - alb) * log(scr_adj) + 6
  )
}

## -- Column groups ----------------------------------------------------------
lt_map_cols    <- paste0("map_terli_day0_time", 0:3)
lt_alb_g_cols  <- paste0("albumintotal_terli_day", 0:13)
lt_alb_yn_cols <- paste0("albumin_terli_day", 0:13)
lt_rrt_fu_cols <- c("efu_90_rrt", "efu_90lt_rrt", "efu_180_rrt",
                    "efu_180lt_rrt", "efu_1yr_rrt", "efu_1yrlt_rrt")
# There is no terli_rrtmod_day0 in REDCap -- the field starts at day 1. Day-0
# in-hospital RRT is picked up by the `rrt == 1` arm of rrt_any instead.
lt_rrtmod_cols <- paste0("terli_rrtmod_day", 1:13)

# Names of every variable this file creates (used for the export's provenance
# dictionary).
lt_project_vars <- c(
  "id_key", "map_day0_avg", "map_day0_n_readings",
  "total_albumin_incomplete", "albumin_days_recorded",
  "albumin_terli", "icu_los",
  "rrt_any", "rrt_any_followup", "rrt_any_modality", "rrt_any_inhosp",
  "time_to_rrt", "efu_removed",
  "RRT_timepoint", "rrt_prelt", "rrt_postlt",
  "lt_90", "lt_1yr", "wl_removal_90", "wl_removal_1yr", "UNOS",
  "discont_meld_3", "discont_meld_3_raw", "discont_meld_3_n_imputed",
  "discont_meld_3_n_screened",
  "MELD3_dif_ontreatment",
  "scr_terli_day0_cat", "baseline_scr_new_2_cat",
  "ana_t0", "ana_t_death", "ana_t_lt", "ana_t_cens", "ana_t_rrt",
  "ana_first_time", "ana_first_type",
  "ana_time_death_90", "ana_status_death_90",
  "ana_time_death_1yr", "ana_status_death_1yr",
  "ana_time_lt_1yr", "ana_status_lt_1yr",
  "ana_time_rrt_1yr", "ana_status_rrt_1yr",
  "efu_available", "in_analysis_cohort", "in_table1_cohort"
)

## ---------------------------------------------------------------------------
## add_project_vars(): all project-derived variables, on the joined frame
## ---------------------------------------------------------------------------
add_project_vars <- function(d) {

  num <- function(x) suppressWarnings(as.numeric(x))
  have <- function(cols) intersect(cols, names(d))

  map_cols    <- have(lt_map_cols)
  alb_g       <- have(lt_alb_g_cols)
  alb_yn      <- have(lt_alb_yn_cols)
  rrt_fu      <- have(lt_rrt_fu_cols)
  rrtmod      <- have(lt_rrtmod_cols)

  d <- d %>%
    dplyr::mutate(
      ## -- Day-0 MAP -------------------------------------------------------
      # A recorded 0 mmHg is a "not measured" placeholder, so blank it first.
      dplyr::across(dplyr::all_of(map_cols), ~ dplyr::na_if(num(.x), 0)),
      map_day0_avg = rowMeans(dplyr::across(dplyr::all_of(map_cols)), na.rm = TRUE),
      map_day0_avg = dplyr::if_else(is.nan(map_day0_avg), NA_real_, map_day0_avg),
      map_day0_n_readings = rowSums(!is.na(dplyr::across(dplyr::all_of(map_cols)))),

      ## -- Albumin given during therapy ------------------------------------
      # QC flag: albumin recorded as given on some day but grams never
      # entered, so the shared total_albumin of 0 g is missing, not a zero.
      total_albumin_incomplete = dplyr::if_else(
        rowSums(dplyr::across(dplyr::all_of(alb_yn), ~ num(.x) == 1), na.rm = TRUE) > 0 &
          rowSums(!is.na(dplyr::across(dplyr::all_of(alb_g)))) == 0, 1, 0),
      albumin_days_recorded = rowSums(!is.na(dplyr::across(dplyr::all_of(alb_g)))),
      albumin_terli = dplyr::if_else(total_albumin > 0, 1, 0),

      ## -- ICU length of stay ----------------------------------------------
      # One record discharges before admission; drop that value.
      icu_los = num(days_to_icu_dc) - num(days_to_icu_admit),
      icu_los = dplyr::if_else(icu_los < 0, NA_real_, icu_los),

      ## -- RRT at any time (2026-12-08 definition) -------------------------
      # Three arms: the post-discharge follow-up snapshots, the daily
      # terlipressin-period modality fields, and the index-hospitalization
      # `rrt` field. `rrt == 2` is "needed RRT but not a candidate" and does
      # NOT count, so the third arm equals the pipeline's rrt_2 == 1.
      rrt_any_followup = dplyr::if_else(rowSums(
        dplyr::across(dplyr::all_of(rrt_fu), ~ num(.x) == 1), na.rm = TRUE) > 0, 1, 0),
      rrt_any_modality = dplyr::if_else(rowSums(
        dplyr::across(dplyr::all_of(rrtmod), ~ num(.x) %in% c(1, 2)), na.rm = TRUE) > 0, 1, 0),
      rrt_any_inhosp   = dplyr::if_else(!is.na(num(rrt)) & num(rrt) == 1, 1, 0),
      rrt_any = dplyr::if_else(
        rrt_any_followup == 1 | rrt_any_modality == 1 | rrt_any_inhosp == 1, 1, 0),

      # Days from terlipressin initiation (not admission) to RRT start.
      time_to_rrt = num(efu_daysrrtstart) - num(days_to_terli_initiation_day0),

      ## -- Waitlist removal ------------------------------------------------
      efu_removed = dplyr::if_else(num(efu_listing) == 0 &
                                     num(efu_listingstatus) == 1, 1, 0, missing = 0),

      ## -- RRT relative to transplant --------------------------------------
      # Computable only where both EFU day counts exist (n = 23). Patients
      # transplanted during the index hospitalization who also received
      # in-hospital RRT have no EFU RRT start date and stay NA -- flagged by
      # the study team on 2026-12-08 as needing a separate coding pass.
      RRT_timepoint = dplyr::case_when(
        num(efu_dayslt) >  num(efu_daysrrtstart) ~ 1,
        num(efu_dayslt) <= num(efu_daysrrtstart) ~ 2,
        TRUE ~ NA_real_),
      rrt_prelt = dplyr::if_else(
        num(transplant_lt) == 1 &
          ((num(efu_dayslt) > num(days_to_rrt)) | rrt_any_modality == 1),
        1, 0, missing = 0),
      rrt_postlt = dplyr::if_else(
        num(efu_daysrrtstart) >= num(efu_dayslt), 1, 0, missing = 0),

      ## -- Transplant / waitlist removal within 90 d and 1 yr of discharge --
      # 0 when the event never happened, so the denominator is the whole
      # cohort (study team decision, 2026-12-07).
      lt_90  = dplyr::if_else(num(efu_dayslt) - num(days_to_discharge) <=  90, 1, 0, missing = 0),
      lt_1yr = dplyr::if_else(num(efu_dayslt) - num(days_to_discharge) <= 365, 1, 0, missing = 0),
      wl_removal_90  = dplyr::if_else(
        num(efu_dayswlremoval) - num(days_to_discharge) <=  90, 1, 0, missing = 0),
      wl_removal_1yr = dplyr::if_else(
        num(efu_dayswlremoval) - num(days_to_discharge) <= 365, 1, 0, missing = 0),

      ## -- OPTN region -----------------------------------------------------
      UNOS = assign_unos(id_key)
    )

  ## -- MELD 3.0 at discontinuation -----------------------------------------
  # Components are the daily labs at N = Discont_Day. Missing components are
  # median-imputed (study team decision, 2026-12-01); discont_meld_3_raw
  # keeps the unimputed value and discont_meld_3_n_imputed counts how many of
  # the five were filled in.
  d <- d %>%
    dplyr::rowwise() %>%
    dplyr::mutate(
      bili_discont = num(get(paste0("bili_terli_day", Discont_Day))),
      inr_discont  = num(get(paste0("inr_terli_day",  Discont_Day))),
      scr_discont  = num(get(paste0("scr_terli_day",  Discont_Day))),
      na_discont   = num(get(paste0("na_terli_day",   Discont_Day))),
      alb_discont  = num(get(paste0("alb_terli_day",  Discont_Day)))
    ) %>%
    dplyr::ungroup() %>%
    dplyr::mutate(
      # Same unit guard the pipeline applies to scr_terli_day0.
      scr_discont = dplyr::if_else(scr_discont > 100, scr_discont / 100, scr_discont),
      # Plausibility screen. The daily lab fields contain data-entry errors
      # that the day-0 fields do not (sodium 1414 mmol/L, INR 30.9); left in
      # place they produce MELD 3.0 values of -632. Limits are deliberately
      # wide -- they catch only impossible values, not extremes -- and a
      # screened value becomes NA and is median-imputed like any other
      # missing component. Counted in discont_meld_3_n_screened.
      discont_meld_3_n_screened = rowSums(cbind(
        !is.na(bili_discont) & (bili_discont < 0.1 | bili_discont > 100),
        !is.na(inr_discont)  & (inr_discont  < 0.5 | inr_discont  > 20),
        !is.na(scr_discont)  & (scr_discont  < 0.1 | scr_discont  > 30),
        !is.na(na_discont)   & (na_discont   < 100 | na_discont   > 180),
        !is.na(alb_discont)  & (alb_discont  < 0.5 | alb_discont  > 7))),
      bili_discont = dplyr::if_else(bili_discont < 0.1 | bili_discont > 100, NA_real_, bili_discont),
      inr_discont  = dplyr::if_else(inr_discont  < 0.5 | inr_discont  > 20,  NA_real_, inr_discont),
      scr_discont  = dplyr::if_else(scr_discont  < 0.1 | scr_discont  > 30,  NA_real_, scr_discont),
      na_discont   = dplyr::if_else(na_discont   < 100 | na_discont   > 180, NA_real_, na_discont),
      alb_discont  = dplyr::if_else(alb_discont  < 0.5 | alb_discont  > 7,   NA_real_, alb_discont),
      discont_meld_3_n_imputed = rowSums(is.na(dplyr::across(
        c(bili_discont, inr_discont, scr_discont, na_discont, alb_discont)))),
      discont_meld_3_raw = meld_3(bili_discont, inr_discont, scr_discont,
                                  na_discont, alb_discont, num(sex_male)),
      dplyr::across(c(bili_discont, inr_discont, scr_discont, na_discont, alb_discont),
                    ~ dplyr::if_else(is.na(.x), median(.x, na.rm = TRUE), .x)),
      discont_meld_3 = meld_3(bili_discont, inr_discont, scr_discont,
                              na_discont, alb_discont, num(sex_male)),
      MELD3_dif_ontreatment = num(day0_meld_3) - discont_meld_3
    ) %>%
    dplyr::select(-bili_discont, -inr_discont, -scr_discont, -na_discont, -alb_discont)

  ## -- Creatinine bands ----------------------------------------------------
  # Requested bands <3 / >=3 to <5 / >=5 on both the pre-admission baseline
  # and the day-0 (terlipressin start) creatinine, so authors can choose
  # (study team, 2026-12-08).
  band_scr <- function(x) cut(num(x), breaks = c(-Inf, 3, 5, Inf), right = FALSE,
                              labels = c("<3", ">=3 to <5", ">=5"))
  d <- d %>%
    dplyr::mutate(
      scr_terli_day0_cat     = band_scr(scr_terli_day0),
      baseline_scr_new_2_cat = band_scr(baseline_scr_new_2)
    )

  ## -- Competing-risk time scales ------------------------------------------
  # EFU day counts are days from INDEX ADMISSION; every analysis clock is
  # shifted to terlipressin initiation (day 0) to match the registry's
  # time_to_* variables, and floored at 0.
  #
  # One patient's RRT start precedes terlipressin by 64 days (RRT already
  # running at day 0) -> time 0, an immediate event.
  shift <- function(x, t0) pmax(num(x) - num(t0), 0)

  d <- d %>%
    dplyr::mutate(
      ana_t0      = num(days_to_terli_initiation_day0),
      # Dead patients: date of death, falling back to last encounter for the
      # 2 records with a death flag but no death day.
      ana_t_death = dplyr::if_else(
        !is.na(num(efu_status)) & num(efu_status) == 0,
        shift(dplyr::coalesce(num(efu_daysdod), num(efu_dayslastencounter)), ana_t0),
        NA_real_),
      ana_t_lt    = shift(efu_dayslt, ana_t0),
      ana_t_cens  = shift(dplyr::coalesce(num(efu_dayslastencounter), num(efu_daysdod)), ana_t0),
      # RRT at any time: in-hospital day count where present, otherwise the
      # EFU start day.
      ana_t_rrt   = shift(pmin(num(days_to_rrt), num(efu_daysrrtstart), na.rm = TRUE), ana_t0),

      # First event on the death / transplant axis. A transplant on the same
      # day as death is taken first (the transplant preceded the death).
      ana_first_type = dplyr::case_when(
        !is.na(ana_t_lt) & (is.na(ana_t_death) | ana_t_lt <= ana_t_death) ~ "LT",
        !is.na(ana_t_death)                                              ~ "death",
        TRUE                                                             ~ "censored"),
      ana_first_time = dplyr::case_when(
        ana_first_type == "LT"    ~ ana_t_lt,
        ana_first_type == "death" ~ ana_t_death,
        TRUE                      ~ ana_t_cens)
    )

  # status: 0 = censored, 1 = event of interest, 2 = competing event
  horizon <- function(time, status, h) {
    list(time   = pmin(time, h),
         status = dplyr::if_else(!is.na(time) & time > h, 0, status))
  }
  st_death <- dplyr::case_when(d$ana_first_type == "death" ~ 1,
                               d$ana_first_type == "LT"    ~ 2, TRUE ~ 0)
  st_lt    <- dplyr::case_when(d$ana_first_type == "LT"    ~ 1,
                               d$ana_first_type == "death" ~ 2, TRUE ~ 0)
  # RRT axis: death is the competing event (a transplant does not preclude
  # later RRT, so LT is not treated as competing here).
  rrt_first <- dplyr::case_when(
    !is.na(d$ana_t_rrt) & (is.na(d$ana_t_death) | d$ana_t_rrt <= d$ana_t_death) ~ 1,
    !is.na(d$ana_t_death)                                                      ~ 2,
    TRUE                                                                       ~ 0)
  t_rrt_first <- dplyr::case_when(rrt_first == 1 ~ d$ana_t_rrt,
                                  rrt_first == 2 ~ d$ana_t_death,
                                  TRUE           ~ d$ana_t_cens)

  h90  <- horizon(d$ana_first_time, st_death,  90)
  h365 <- horizon(d$ana_first_time, st_death, 365)
  l365 <- horizon(d$ana_first_time, st_lt,    365)
  r365 <- horizon(t_rrt_first,      rrt_first, 365)

  d %>% dplyr::mutate(
    ana_time_death_90    = h90$time,  ana_status_death_90   = h90$status,
    ana_time_death_1yr   = h365$time, ana_status_death_1yr  = h365$status,
    ana_time_lt_1yr      = l365$time, ana_status_lt_1yr     = l365$status,
    ana_time_rrt_1yr     = r365$time, ana_status_rrt_1yr    = r365$status
  )
}
