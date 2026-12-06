# Religion in Europe, 2036: the Netherlands

KSE Sociology homework (lecturer: Tymofii Brik), December 2026. Author: **Kateryna Kravchenko**.

**Question:** what will religion in the Netherlands look like in 2036? Who will believe, who will belong, and who will practise?

| File | What it is |
|---|---|
| [`MY_FORECAST.md`](MY_FORECAST.md) | My own forecast, written before seeing any data (first commit, never edited) |
| [`R/functions.R`](R/functions.R), [`R/analysis.R`](R/analysis.R) | The system: shares by cohort and wave, model, forecast, back-cast, charts |
| [`results/`](results/) | All tables (`.csv`) and charts (`.png`) produced by the code |
| [`SCENARIO.md`](SCENARIO.md) | One-page scenario for a general reader |
| [`AI_log.md`](AI_log.md) | AI-use log |

## Data

**EVS Trend File 1981–2017** (ZA7503, version 3.0.0, doi:[10.4232/1.14021](https://doi.org/10.4232/1.14021)), GESIS Data Archive, Cologne. Downloaded on 6 December 2026. This is the EVS half of the Integrated Values Surveys (IVS) file. The IVS is built by merging it with the WVS Trend File, and the two halves use the same variable codes. I used only the EVS half, because it alone gives the Netherlands five waves (1981, 1990, 1999, 2008, 2017).

**Country choice:** the Netherlands has 5 EVS waves and Czechia has 4 (1991–2017), so I chose the Netherlands. N = 7,173 adults with a valid year of birth.

The data file is **not** in this repository (GESIS terms of use; `data/` is in `.gitignore`).

## Definitions (codes checked against the official codebook, see AI_log.md)

| Dimension | Variable | Counted as "yes" |
|---|---|---|
| Believing | F050 "Believe in: God" | 1 = yes |
| Belonging | F024 "Belong to religious denomination" | 1 = yes |
| Practice | F028 "How often do you attend religious services" | 1–3 (more than weekly, weekly, monthly) |

Negative codes (don't know, no answer, not asked) are missing. Shares are weighted with S017. Birth cohorts are 10-year groups by X002 (year of birth). The 1910s and earlier are pooled into "before 1920".

## Method

1. **Descriptive system:** weighted share of believers, members and monthly attenders by survey wave and by birth cohort × wave.
2. **Model:** for each dimension, a weighted logistic regression `outcome ~ birth year + survey year`. Birth year captures **cohort replacement**. Survey year captures **period change**, meaning everyone drifting in the same direction.
3. **Forecast 2036:** the 2036 adult population keeps the age structure of the 2017 sample, moved 19 years forward (birth year = 2036 − age).
   - **Scenario A, cohort replacement only:** the period effect is frozen at 2017.
   - **Scenario B, trend continues:** the period effect is extrapolated to 2036.
   - Ranges are 95% intervals from 1,000 bootstrap resamples of respondents, drawn within each wave.
4. **Back-cast:** fit the model on 1981–2008 and "predict" 2017; also fit on 1981–1999 and predict 2008.

Run it with `Rscript R/analysis.R` from the repository root after putting `ZA7503_v3-0-0.dta` in `data/`. It needs the R packages haven, dplyr, tidyr and ggplot2 and takes about 2.5 minutes.

## Results

![Trends and forecast](results/fig1_trends_and_forecast.png)

**Forecast for 2036** (% of adults; `results/forecast_2036.csv`):

| | Observed 2017 | A: cohort replacement only | B: trend continues | **Overall range** |
|---|---|---|---|---|
| Believes in God | 43.7 | 36.0 (33.8–38.5) | 30.4 (27.6–33.5) | **28–39%** |
| Belongs to a denomination | 38.0 | 29.3 (27.2–31.6) | 27.1 (24.4–29.9) | **24–32%** |
| Attends at least monthly | 16.4 | 12.3 (10.9–13.7) | 9.6 (8.1–11.1) | **8–14%** |

![Cohort profiles](results/fig2_cohort_profiles.png)

**Cohort story** (`results/table_cohort_by_wave_percent.csv`, `results/model_coefficients.csv`):
- Every 10 years later in birth multiplies the odds of believing, belonging and practising by about **0.80**. This holds for all three dimensions.
- Net of cohort, each decade of calendar time multiplies the odds of believing by **0.87**, of practising by **0.86** and of belonging by **0.94**. Belonging is driven mainly by generational replacement. Belief and practice also decline within generations.
- In the cohort chart the 2017 line for belief sits below the earlier lines for almost every cohort. Between 2008 and 2017 belief fell among old and young alike.

![Back-cast](results/fig3_backcast.png)

**Back-cast** (`results/backcast.csv`; error = predicted − observed, in percentage points):

| Predicted wave | Believing A / B | Belonging A / B | Practice A / B |
|---|---|---|---|
| 2017 (trained on 1981–2008) | +8.6 / +8.0 | +3.2 / +2.7 | +3.3 / +2.1 |
| 2008 (trained on 1981–1999) | −2.9 / −4.8 | −8.8 / −13.4 | −2.1 / −4.5 |

For belonging and practice in 2017 the system gets within 2–3 points, with scenario B slightly closer. It **overestimated belief in 2017 by about 8 points**, because belief fell faster in 2008–2017 than in the earlier waves. For 2008 it underestimated belonging, because 2008 shows an unexpected bump in membership (45% in 1999, 49% in 2008, 38% in 2017). So the bootstrap ranges show sampling error only. **Real uncertainty is wider**, roughly ±5–10 points, because waves differ in ways the model cannot see.

**Mode check** (`results/mode_check_2017.csv`): the 2017 Dutch wave was mostly a web survey (1,718 web, 686 face-to-face). All earlier waves were interviewer-led. Web and face-to-face respondents gave similar answers in 2017: belief 44% vs 42%, belonging 38% vs 38%, practice 15% vs 19%. So the 2017 drop is not mainly an artefact of the new interview mode. Respondents were not randomly assigned to a mode, so this check is only indicative.

## My forecast vs. the data

What I wrote **before** seeing the data ([`MY_FORECAST.md`](MY_FORECAST.md)) and what the system shows:

| My forecast said | What the data show |
|---|---|
| Church membership may decline as younger generations question established rules | **Confirmed.** Belonging falls from 38% (2017) to about 24–32% (2036), and this is the dimension most clearly driven by younger generations replacing older ones. |
| Faith will become more personal and individual, less tied to institutions | **Partly.** Belief is higher than belonging and much higher than practice: in 2017, 44% believe but only 16% attend monthly. So many believers live their faith without the institution. But belief itself is falling too, to about 28–39% by 2036. The data show religion shrinking, not just changing form. |
| Spirituality will remain important for many, especially in crises | **Not supported for belief in God.** About two thirds of adults will not believe by 2036. The survey does not measure wider "spirituality", and the 2008 wave (during the financial crisis) showed only a small, temporary bump in membership. |
| Practice will become more flexible; technology and online services | **Cannot be tested** with these variables. Traditional practice (monthly attendance) keeps falling, to 8–14%. |
| Causes: globalization, science, changing values, digital technology | The data cannot test these causes directly. They show the mechanism: mostly **generational replacement**, plus a period decline in belief and practice. |

**Overall:** my forecast got the direction right, especially for belonging. It was too optimistic about belief and spirituality "remaining important for many": by 2036 believers will be a minority of about one in three.

## Limitations

- Cohort, age and period cannot be fully separated, because age = survey year − birth year. The "survey year" slope also includes any linear ageing effect.
- People born after 1999 are not in the data. Their religiosity is extrapolated from the linear cohort trend.
- The 2036 age structure copies 2017. The real Dutch population will be older, which would slightly raise all three shares.
- Only traditional measures. New, informal or online religiosity is not observed.
- WVS waves for the Netherlands are not included (see Data).

## Citation

EVS (2022): EVS Trend File 1981–2017. GESIS Data Archive, Cologne. ZA7503 Data file Version 3.0.0, doi:10.4232/1.14021.
