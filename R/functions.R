# functions.R -- building blocks of the "religion 2036" system
# Believing / belonging / practice in one country, by birth cohort and survey wave,
# plus a cohort + period logistic model used for forecasting and back-casting.

suppressPackageStartupMessages({
  library(haven)
  library(dplyr)
  library(tidyr)
})

DIMENSIONS <- c(believing = "Believes in God",
                belonging = "Belongs to a religious denomination",
                practice  = "Attends religious services at least monthly")

# ---- 1. Load and recode --------------------------------------------------
# Variable codes checked against the official ZA7503 codebook (see AI_log.md):
#   S003 country (ISO numeric; Netherlands = 528), S002EVS wave, S020 survey year,
#   S017 weight, X002 year of birth,
#   F050 believe in God (0 no / 1 yes), F024 belong to denomination (0 no / 1 yes),
#   F028 attendance (1 >once a week, 2 once a week, 3 once a month, 4..8 less often).
#   mode = interview mode (1 CAPI, 3 web/CAWI, 6 face to face).
#   Negative values (-1 don't know ... -5 missing) are treated as missing.
load_country <- function(path, country_code) {
  d <- read_dta(path, col_select = c(S002EVS, S003, S017, S020, X002,
                                      F024, F028, F050, mode))
  d <- zap_labels(d)
  d %>%
    filter(S003 == country_code) %>%
    transmute(
      wave      = as.integer(S002EVS),
      year      = as.integer(S020),
      w         = as.numeric(S017),
      mode      = case_when(mode == 1 ~ "face-to-face (CAPI)", mode == 6 ~ "face-to-face",
                            mode == 3 ~ "web (CAWI)", TRUE ~ "other"),
      byear     = ifelse(X002 >= 1880 & X002 <= 2010, as.numeric(X002), NA),
      believing = case_when(F050 == 1 ~ 1, F050 == 0 ~ 0, TRUE ~ NA_real_),
      belonging = case_when(F024 == 1 ~ 1, F024 == 0 ~ 0, TRUE ~ NA_real_),
      practice  = case_when(F028 %in% 1:3 ~ 1, F028 %in% 4:8 ~ 0, TRUE ~ NA_real_)
    ) %>%
    filter(!is.na(byear), w > 0) %>%
    mutate(age = year - byear,
           cohort = cohort_label(byear))
}

# 10-year birth cohorts; the thin tails are pooled
cohort_label <- function(byear) {
  dec <- floor(byear / 10) * 10
  dec <- pmax(pmin(dec, 1990), 1910)
  factor(ifelse(dec == 1910, "before 1920", paste0(dec, "s")),
         levels = c("before 1920", paste0(seq(1920, 1990, 10), "s")))
}

# ---- 2. Descriptive system: weighted shares --------------------------------
w_share <- function(y, w) {
  ok <- !is.na(y)
  y <- y[ok]; w <- w[ok]
  p <- sum(w * y) / sum(w)
  n_eff <- sum(w)^2 / sum(w^2)                 # Kish effective sample size
  se <- sqrt(p * (1 - p) / n_eff)
  c(share = p, se = se, n = length(y))
}

shares_by <- function(d, ...) {
  d %>%
    pivot_longer(all_of(names(DIMENSIONS)), names_to = "dimension", values_to = "y") %>%
    group_by(dimension, ...) %>%
    summarise(res = list(w_share(y, w)), .groups = "drop") %>%
    unnest_wider(res) %>%
    mutate(lo = pmax(0, share - 1.96 * se), hi = pmin(1, share + 1.96 * se))
}

# ---- 3. Model: logit(p) = a + b * birth year + c * survey year -------------
# Because age = survey year - birth year, this model cannot separate age,
# period and cohort; the "period" slope absorbs any linear ageing effect.
fit_dim <- function(d, dim) {
  dd <- d[!is.na(d[[dim]]), ]
  dd$y <- dd[[dim]]
  glm(y ~ I((byear - 1950) / 10) + I((year - 2000) / 10),
      family = quasibinomial(), weights = w, data = dd)
}

# Predicted national share in `target_year`:
#   the population is the reference sample's age structure moved to target_year
#   (birth year = target_year - age), and the period term is set to `period_year`.
#   Scenario A (cohort replacement only): period_year = last observed survey year.
#   Scenario B (trend continues):         period_year = target_year.
predict_share <- function(fit, ref, target_year, period_year) {
  nd <- data.frame(byear = target_year - ref$age, year = period_year)
  p <- predict(fit, newdata = nd, type = "response")
  sum(ref$w * p) / sum(ref$w)
}

# Bootstrap: resample respondents within each wave, refit, re-predict.
# `fun(boot_data)` returns a named numeric vector; result is a matrix B x k.
bootstrap <- function(d, fun, B = 1000, seed = 2036) {
  set.seed(seed)
  idx_by_wave <- split(seq_len(nrow(d)), d$wave)
  template <- fun(d)
  t(vapply(seq_len(B), function(b) {
    idx <- unlist(lapply(idx_by_wave, function(i) i[sample.int(length(i), replace = TRUE)]))
    fun(d[idx, ])
  }, template))
}
