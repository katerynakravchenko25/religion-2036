# analysis.R -- run from the repository root:  Rscript R/analysis.R
# Needs data/ZA7503_v3-0-0.dta (EVS Trend File 1981-2017, GESIS; not in the repo).

source("R/functions.R")
suppressPackageStartupMessages(library(ggplot2))

DATA     <- "data/ZA7503_v3-0-0.dta"
COUNTRY  <- 528          # Netherlands (ISO 3166-1 numeric, codebook variable S003)
TARGET   <- 2036
B        <- 1000         # bootstrap replications
dir.create("results", showWarnings = FALSE)

d <- load_country(DATA, COUNTRY)
last_year <- max(d$year)
cat("Respondents used:", nrow(d), "| waves:", paste(sort(unique(d$year)), collapse = ", "), "\n")

# ---- 1. Shares by wave and by cohort x wave --------------------------------
by_wave   <- shares_by(d, year)
by_cohort <- shares_by(d, cohort, year)
write.csv(by_wave,   "results/shares_by_wave.csv",        row.names = FALSE)
write.csv(by_cohort, "results/shares_by_cohort_wave.csv", row.names = FALSE)

# readable wide table: % by cohort (rows) and wave (columns), cells with n < 30 blank
wide <- by_cohort %>%
  mutate(val = ifelse(n >= 30, sprintf("%.0f", 100 * share), "")) %>%
  select(dimension, cohort, year, val) %>%
  pivot_wider(names_from = year, values_from = val, values_fill = "") %>%
  arrange(dimension, cohort)
write.csv(wide, "results/table_cohort_by_wave_percent.csv", row.names = FALSE)

# ---- 2. Model fit on all waves ---------------------------------------------
fits <- lapply(setNames(names(DIMENSIONS), names(DIMENSIONS)), function(k) fit_dim(d, k))
coefs <- do.call(rbind, lapply(names(fits), function(k) {
  s <- summary(fits[[k]])$coefficients
  data.frame(dimension = k,
             term = c("intercept", "birth year (per 10 years)", "survey year (per 10 years)"),
             estimate_logit = round(s[, 1], 3), se = round(s[, 2], 3),
             odds_ratio = round(exp(s[, 1]), 3))
}))
write.csv(coefs, "results/model_coefficients.csv", row.names = FALSE)

# ---- 3. Forecast to 2036 with bootstrap ranges -----------------------------
years <- seq(last_year, TARGET)
path_fun <- function(dd) {
  ref <- dd[dd$year == last_year, ]
  out <- c()
  for (k in names(DIMENSIONS)) {
    f <- fit_dim(dd, k)
    for (t in years) {
      out[paste(k, "A", t, sep = "|")] <- predict_share(f, ref, t, period_year = last_year)
      out[paste(k, "B", t, sep = "|")] <- predict_share(f, ref, t, period_year = t)
    }
  }
  out
}
point <- path_fun(d)
boot  <- bootstrap(d, path_fun, B = B)
paths <- data.frame(key = names(point), estimate = point,
                    lo = apply(boot, 2, quantile, 0.025),
                    hi = apply(boot, 2, quantile, 0.975)) %>%
  separate(key, c("dimension", "scenario", "year"), sep = "\\|", convert = TRUE)
write.csv(paths, "results/forecast_paths.csv", row.names = FALSE)

fc <- paths %>% filter(year == TARGET) %>%
  left_join(by_wave %>% filter(year == last_year) %>%
              select(dimension, observed_last = share), by = "dimension") %>%
  mutate(across(c(estimate, lo, hi, observed_last), ~ round(100 * .x, 1)),
         scenario = recode(scenario, A = "A: cohort replacement only",
                                     B = "B: trend continues"))
write.csv(fc, "results/forecast_2036.csv", row.names = FALSE)

# ---- 4. Back-casts: fit on earlier waves, "predict" a later wave -----------
backcast <- function(train_until, test_year) {
  bc_fun <- function(dd) {
    train <- dd[dd$year <= train_until, ]
    test  <- dd[dd$year == test_year, ]
    out <- c()
    for (k in names(DIMENSIONS)) {
      f <- fit_dim(train, k)
      out[paste(k, "observed", sep = "|")] <- w_share(test[[k]], test$w)[["share"]]
      out[paste(k, "A", sep = "|")] <- predict_share(f, test, test_year, period_year = train_until)
      out[paste(k, "B", sep = "|")] <- predict_share(f, test, test_year, period_year = test_year)
    }
    out
  }
  dd <- d[d$year <= test_year, ]
  pt <- bc_fun(dd); bt <- bootstrap(dd, bc_fun, B = B)
  data.frame(key = names(pt), estimate = pt,
             lo = apply(bt, 2, quantile, 0.025), hi = apply(bt, 2, quantile, 0.975)) %>%
    separate(key, c("dimension", "series"), sep = "\\|") %>%
    mutate(trained_on = paste0(min(d$year), "-", train_until), predicted_wave = test_year)
}
bc <- bind_rows(backcast(2008, 2017), backcast(1999, 2008))
bc <- bc %>% group_by(dimension, predicted_wave) %>%
  mutate(error_pp = ifelse(series == "observed", NA,
                           round(100 * (estimate - estimate[series == "observed"]), 1))) %>%
  ungroup() %>% mutate(across(c(estimate, lo, hi), ~ round(100 * .x, 1)))
write.csv(bc, "results/backcast.csv", row.names = FALSE)

# ---- 4b. Mode check: the 2017 Dutch wave mixed face-to-face (CAPI) and web (CAWI)
# Earlier waves were all interviewer-administered. People tend to report less
# religiosity without an interviewer, so part of the 2017 drop may be a mode effect.
# (Respondents were not randomly assigned to mode, so this is indicative only.)
d17 <- d[d$year == last_year, ]
mode_check <- shares_by(d17, mode) %>%
  mutate(across(c(share, lo, hi), ~ round(100 * .x, 1)))
write.csv(mode_check, "results/mode_check_2017.csv", row.names = FALSE)

# ---- 5. Charts ---------------------------------------------------------------
lab <- function(x) DIMENSIONS[x]
dim_factor <- function(x) factor(x, levels = names(DIMENSIONS), labels = DIMENSIONS)
col_scen <- c(A = "#257de0", B = "#f47230")
scen_lab <- c(A = "A: cohort replacement only", B = "B: trend continues")
base_theme <- theme_minimal(base_size = 12) +
  theme(panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
        legend.position = "top", strip.text = element_text(face = "bold", hjust = 0),
        plot.title.position = "plot", plot.background = element_rect(fill = "white", colour = NA))

# Fig 1: observed waves + forecast ranges
obs <- by_wave %>% mutate(dimension = dim_factor(dimension))
pth <- paths %>% mutate(dimension = dim_factor(dimension))
g1 <- ggplot() +
  geom_ribbon(data = pth, aes(year, ymin = 100 * lo, ymax = 100 * hi, fill = scenario), alpha = 0.18) +
  geom_line(data = pth, aes(year, 100 * estimate, colour = scenario), linewidth = 0.9, linetype = "22") +
  geom_errorbar(data = obs, aes(year, ymin = 100 * lo, ymax = 100 * hi), width = 0, colour = "grey40") +
  geom_line(data = obs, aes(year, 100 * share), colour = "grey20", linewidth = 0.7) +
  geom_point(data = obs, aes(year, 100 * share), colour = "grey20", size = 2.4) +
  facet_wrap(~dimension, ncol = 3) +
  scale_colour_manual(values = col_scen, labels = scen_lab, name = NULL) +
  scale_fill_manual(values = col_scen, labels = scen_lab, name = NULL) +
  scale_x_continuous(breaks = c(1981, 1990, 1999, 2008, 2017, 2036)) +
  scale_y_continuous(limits = c(0, 100), labels = function(x) paste0(x, "%")) +
  labs(title = "Netherlands: religion 1981-2017 (EVS) and forecast to 2036",
       subtitle = "Black: observed weighted share per wave (95% CI). Dashed + band: model forecast with 95% bootstrap range.",
       x = NULL, y = NULL,
       caption = "Data: EVS Trend File 1981-2017 (ZA7503 v3.0.0), GESIS. Weighted with S017.") +
  base_theme + theme(axis.text.x = element_text(angle = 45, hjust = 1))
ggsave("results/fig1_trends_and_forecast.png", g1, width = 12, height = 4.8, dpi = 150)

# Fig 2: cohort profiles, one line per wave
wave_cols <- c("#9dc8f7", "#6aabf1", "#338ced", "#2370cd", "#0e3d7e")
coh <- by_cohort %>% filter(n >= 30) %>% mutate(dimension = dim_factor(dimension),
                                                year = factor(year))
g2 <- ggplot(coh, aes(cohort, 100 * share, colour = year, group = year)) +
  geom_line(linewidth = 0.8) + geom_point(size = 2) +
  facet_wrap(~dimension, ncol = 3) +
  scale_colour_manual(values = wave_cols, name = "Survey wave") +
  scale_y_continuous(limits = c(0, 100), labels = function(x) paste0(x, "%")) +
  labs(title = "Each younger birth cohort is less religious than the one before",
       subtitle = "Weighted share by 10-year birth cohort; one line per survey wave (cells with n < 30 omitted)",
       x = "Birth cohort", y = NULL,
       caption = "If lines for different waves lie on top of each other, change comes from cohort replacement; if later lines sit lower, people also change over their lives.") +
  base_theme + theme(axis.text.x = element_text(angle = 45, hjust = 1))
ggsave("results/fig2_cohort_profiles.png", g2, width = 12, height = 4.8, dpi = 150)

# Fig 3: back-cast
bcp <- bc %>% mutate(dimension = dim_factor(dimension),
                     series = factor(series, levels = c("observed", "A", "B"),
                                     labels = c("Observed", scen_lab)),
                     panel = paste0("Predict ", predicted_wave, " from ", trained_on))
g3 <- ggplot(bcp, aes(dimension, estimate, colour = series)) +
  geom_pointrange(aes(ymin = lo, ymax = hi), position = position_dodge(width = 0.55), size = 0.45) +
  facet_wrap(~panel) +
  scale_colour_manual(values = c("grey20", col_scen[["A"]], col_scen[["B"]]), name = NULL) +
  scale_y_continuous(limits = c(0, 100), labels = function(x) paste0(x, "%")) +
  scale_x_discrete(labels = function(x) gsub(" (a|at) ", "\n\\1 ", x)) +
  labs(title = "Back-cast: how well does the system 'predict' a wave it has not seen?",
       subtitle = "Model fitted only on earlier waves; bars are 95% bootstrap intervals",
       x = NULL, y = NULL) +
  base_theme
ggsave("results/fig3_backcast.png", g3, width = 12, height = 5, dpi = 150)

writeLines(capture.output(sessionInfo()), "results/sessionInfo.txt")
cat("\nForecast for", TARGET, "(%):\n"); print(fc, row.names = FALSE)
cat("\nBack-cast (%):\n"); print(as.data.frame(bc), row.names = FALSE)
