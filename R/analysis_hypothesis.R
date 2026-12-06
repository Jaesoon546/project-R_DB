# ==============================================================================
# [4단계] 가설검정 및 보정 오즈비 분석 — BRFSS · DiaBD(Mendeley) · Pima   [v2: 리뷰 반영]
# 저장소 루트에서:  Rscript R/analysis_hypothesis.R   (개인 CSV: READY_FROM=csv Rscript ...)
# 결과: results/tables/*_practical_*.csv, results/tables/h*.csv, results/figures/h*.png (Git 제외)
#
# v1 리뷰 코멘트 반영 내역
#   - 데이터 불러오기·폴더 생성을 파일 안에 넣어 단독 실행 가능 (v1은 기술통계 파일 실행 후에만 동작)
#   - [보완 1] 윌콕슨 효과크기 r에 동점(tie) 보정, 방향이 있는 순위이연 상관(r_rb) 추가
#   - [보완 2] 오즈비를 의미 있는 단위로 환산 (BMI 5, 혈압 10 mmHg, 키 10cm 등). OR_단위 열 추가
#   - [보완 3] 모든 p값 열에 BH 보정을 통일하고 열 이름에 _BH 표시
#   - 그림: n·95% CI 오차막대, 혈당 단위 표기, DiaBD 대표 그림을 고혈압으로 교체(가족력은 차이 없음으로 표기)
#   - [추가 1~5] 분산분석·사후검정, 추세 검정, 상관분석, 상호작용 검정, 세 데이터 공통 결과표
# 해석 주의: 단면 관찰 자료라 모든 결과는 인과가 아닌 '연관성'이다.
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(ggplot2)
})
source("config/db_connect.R", encoding = "UTF-8")
source("R/stats_utils.R", encoding = "UTF-8")
theme_set(theme_minimal(base_size = 13))

brfss    <- read_ready("brfss_ready",    from = ready_source())
mendeley <- read_ready("mendeley_ready", from = ready_source())
pima     <- read_ready("pima_ready",     from = ready_source())
stopifnot(nrow(brfss) == 249049L, nrow(mendeley) == 5288L, nrow(pima) == 768L)

# 오즈비 단위표: glm 계수는 '1 증가당'이라 변수마다 의미 있는 눈금으로 나눠 넣는다 (p값은 변하지 않음)
# 순서형(gen_hlth·education·income·age_group)은 '한 단계'가 자연스러워 1로 둔다
or_units <- c(bmi = 5, weight = 5, height = 0.1,
              systolic_bp = 10, diastolic_bp = 10, pulse_rate = 10,
              glucose = 1, glucose_ogtt = 10, insulin_2h = 50,
              skin_thickness = 10, diabetes_pedigree = 0.5)
unit_of <- function(v) if (v %in% names(or_units)) or_units[[v]] else 1

# 로지스틱 회귀 OR 문자열과 p값 (formula에 쓸 열만 남기고 결측 행 제외)
or_from_glm <- function(df, v, control_vars = NULL, unit = 1) {
  cols <- unique(c("diabetes", v, control_vars))
  sub <- na.omit(df[, cols])
  sub[[v]] <- as.numeric(sub[[v]]) / unit
  fit <- glm(diabetes ~ ., data = sub, family = binomial)
  ct <- summary(fit)$coefficients
  est <- ct[v, "Estimate"]; se <- ct[v, "Std. Error"]
  list(str = sprintf("%.2f (%.2f~%.2f)", exp(est), exp(est - 1.96 * se), exp(est + 1.96 * se)),
       or = exp(est), p = ct[v, "Pr(>|z|)"])
}

# ==============================================================================
# [함수 1] 연속형·순서형 변수: 정규성·등분산 → t/윌콕슨, 효과크기, 연령·성별 보정 OR
# ==============================================================================
# 표본이 크면 Shapiro 검정은 작은 치우침도 '정규 아님'으로 잡으므로 대부분 윌콕슨이 선택된다.
# 수백 명 이상이면 t검정도 중심극한정리로 쓸 만해 두 검정을 함께 보고한다.
analyze_numeric_practical <- function(df, num_vars, dataset_name, control_vars = NULL) {
  set.seed(123)   # Shapiro 검정용 5,000개 추출 재현
  out <- bind_rows(lapply(num_vars, function(v) {
    ok <- !is.na(df$diabetes) & !is.na(df[[v]])
    g0 <- as.numeric(df[[v]][ok & df$diabetes == 0])
    g1 <- as.numeric(df[[v]][ok & df$diabetes == 1])
    p_norm0 <- shapiro.test(if (length(g0) > 5000) sample(g0, 5000) else g0)$p.value
    p_norm1 <- shapiro.test(if (length(g1) > 5000) sample(g1, 5000) else g1)$p.value
    is_normal <- p_norm0 > 0.05 && p_norm1 > 0.05
    p_var <- var.test(g1, g0)$p.value
    rec_test <- if (is_normal && p_var > 0.05) "Student t-test" else
      if (is_normal) "Welch t-test" else "Wilcoxon rank-sum (비모수)"

    w_res <- wilcox.test(g1, g0, exact = FALSE)
    t_res <- t.test(g1, g0, var.equal = p_var > 0.05)
    es <- rank_effect_sizes(g1, g0)                       # 동점 보정 r, 방향 있는 r_rb
    unit <- unit_of(v)
    adj <- if (!is.null(control_vars) && !(v %in% control_vars))
      or_from_glm(df, v, control_vars, unit) else list(str = "-", p = NA_real_)

    data.frame(
      데이터셋 = dataset_name, 변수 = v, n_당뇨없음 = length(g0), n_당뇨있음 = length(g1),
      정규성_p_당뇨없음 = fmt_p(p_norm0), 정규성_p_당뇨있음 = fmt_p(p_norm1), 등분산_p = fmt_p(p_var),
      수업기준_선택검정 = rec_test,
      당뇨없음_중앙값 = round(median(g0), 2), 당뇨있음_중앙값 = round(median(g1), 2),
      중앙값_차이 = round(median(g1) - median(g0), 2),
      당뇨없음_평균 = round(mean(g0), 2), 당뇨있음_평균 = round(mean(g1), 2),
      wilcox_p = w_res$p.value, ttest_p = t_res$p.value,
      효과크기_r = round(es[["r"]], 3), 효과크기_해석 = effect_label(es[["r"]]),
      방향_r_rb = round(es[["r_rb"]], 3),
      OR_단위 = unit, 연령성별_보정OR = adj$str, 보정_p = adj$p,
      stringsAsFactors = FALSE)
  }))
  # [보완 3] 같은 표의 p값은 모두 BH 보정으로 통일
  out$wilcox_p_BH <- p.adjust(out$wilcox_p, "BH")
  out$ttest_p_BH  <- p.adjust(out$ttest_p, "BH")
  out$보정_p_BH   <- p.adjust(out$보정_p, "BH")          # NA는 자동 제외
  out$wilcox_p_BH_표기 <- fmt_p(out$wilcox_p_BH)
  out$ttest_p_BH_표기  <- fmt_p(out$ttest_p_BH)
  out$보정_p_BH_표기   <- fmt_p(out$보정_p_BH)
  out
}

# ==============================================================================
# [함수 2] 이진 변수: 기대빈도로 카이제곱/피셔 자동 선택, 비율 차이, 단변량·보정 OR
# ==============================================================================
analyze_binary_practical <- function(df, bin_vars, dataset_name, control_vars = NULL) {
  out <- bind_rows(lapply(bin_vars, function(v) {
    tab <- table(df[[v]], df$diabetes)
    rate0 <- mean(df$diabetes[df[[v]] == 0], na.rm = TRUE) * 100
    rate1 <- mean(df$diabetes[df[[v]] == 1], na.rm = TRUE) * 100
    expected <- suppressWarnings(chisq.test(tab)$expected)
    use_fisher <- any(expected < 5)
    test_res <- if (use_fisher) fisher.test(tab) else chisq.test(tab)
    crude <- or_from_glm(df, v)
    adj <- if (!is.null(control_vars) && !(v %in% control_vars))
      or_from_glm(df, v, control_vars) else list(str = "-", p = NA_real_)
    data.frame(
      데이터셋 = dataset_name, 변수 = v,
      n_미해당0 = sum(df[[v]] == 0, na.rm = TRUE), n_해당1 = sum(df[[v]] == 1, na.rm = TRUE),
      미해당0_당뇨비율_pct = round(rate0, 2), 해당1_당뇨비율_pct = round(rate1, 2),
      비율차이_pp = round(rate1 - rate0, 2),
      최소기대빈도 = round(min(expected), 2),
      적용_검정 = ifelse(use_fisher, "fisher.test", "chisq.test"),
      단변량_p = test_res$p.value, cramers_v = round(cramers_v(tab), 3),
      단변량_OR = crude$str, 연령성별_보정OR = adj$str, 보정_p = adj$p,
      stringsAsFactors = FALSE)
  }))
  out$단변량_p_BH <- p.adjust(out$단변량_p, "BH")
  out$보정_p_BH   <- p.adjust(out$보정_p, "BH")
  out$단변량_p_BH_표기 <- fmt_p(out$단변량_p_BH)
  out$보정_p_BH_표기   <- fmt_p(out$보정_p_BH)
  out
}

# ==============================================================================
# [실행 및 저장]
# ==============================================================================
# 1. BRFSS (연령대·성별 보정)
num_vars_brfss <- c("bmi", "gen_hlth", "ment_hlth", "phys_hlth", "age_group", "education", "income")
bin_vars_brfss <- c("sex", "high_bp", "high_chol", "diff_walk", "heart_disease_or_attack",
                    "stroke", "smoker", "phys_activity", "fruits", "veggies", "hvy_alcohol_consump")
brfss_num_res <- analyze_numeric_practical(brfss, num_vars_brfss, "BRFSS", c("age_group", "sex"))
brfss_bin_res <- analyze_binary_practical(brfss, bin_vars_brfss, "BRFSS", c("age_group", "sex"))
save_table(brfss_num_res, "brfss_practical_numeric.csv")
save_table(brfss_bin_res, "brfss_practical_binary.csv")

# 2. DiaBD (생리적으로 불가능한 값 NA 처리 후 나이·성별 보정)
mendeley_clean <- mendeley |>
  mutate(height     = ifelse(height < 1.2, NA, height),
         weight     = ifelse(weight < 25, NA, weight),
         pulse_rate = ifelse(pulse_rate < 30, NA, pulse_rate))
num_vars_mendeley <- c("age", "pulse_rate", "systolic_bp", "diastolic_bp", "glucose", "height", "weight", "bmi")
bin_vars_mendeley <- c("sex", "hypertensive", "cardiovascular_disease", "stroke",
                       "family_diabetes", "family_hypertension")
mendeley_num_res <- analyze_numeric_practical(mendeley_clean, num_vars_mendeley, "Mendeley", c("age", "sex"))
mendeley_bin_res <- analyze_binary_practical(mendeley_clean, bin_vars_mendeley, "Mendeley", c("age", "sex"))
save_table(mendeley_num_res, "mendeley_practical_numeric.csv")
save_table(mendeley_bin_res, "mendeley_practical_binary.csv")

# 3. Pima (여성 단일 코호트라 나이만 보정)
num_vars_pima <- c("pregnancies", "glucose_ogtt", "diastolic_bp", "skin_thickness",
                   "insulin_2h", "bmi", "diabetes_pedigree", "age_years")
pima_num_res <- analyze_numeric_practical(pima, num_vars_pima, "Pima", c("age_years"))
save_table(pima_num_res, "pima_practical_numeric.csv")

# ==============================================================================
# [가설검정 시각화]
# ==============================================================================
# 이진 지표별 당뇨 비율 막대 + Wilson 95% CI + n. BRFSS는 대부분 p < 0.001이라 OR·비율 차이를 중심으로 본다
binary_bar <- function(df, v, labels, row, title) {
  s <- df |> filter(!is.na(.data[[v]])) |>
    mutate(집단 = factor(.data[[v]], levels = c(0, 1), labels = labels)) |>
    rate_table(집단)
  ggplot(s, aes(집단, 당뇨비율, fill = 집단)) +
    geom_col(width = 0.45) +
    geom_errorbar(aes(ymin = ci_low, ymax = ci_high), width = 0.12) +
    geom_text(aes(y = ci_high, label = sprintf("%.1f%%\n(n=%s)", 당뇨비율, format(n, big.mark = ","))),
              vjust = -0.3, fontface = "bold", size = 4) +
    scale_fill_manual(values = setNames(c(COL_NEG, COL_POS), labels)) +
    scale_y_continuous(expand = expansion(mult = c(0, 0.25))) +
    labs(title = title,
         subtitle = sprintf("%s p(BH) %s · 연령·성별 보정 OR = %s · 오차막대 = Wilson 95%% CI",
                            row$적용_검정, row$단변량_p_BH_표기, row$연령성별_보정OR),
         x = NULL, y = "당뇨 비율 (%)") +
    theme(legend.position = "none")
}
glucose_box <- function(df, v, y_lab, row, title, extra = NULL) {
  d <- df |> filter(!is.na(.data[[v]])) |>
    mutate(당뇨여부 = factor(diabetes, levels = c(0, 1), labels = c("정상 (0)", "당뇨 (1)")))
  ggplot(d, aes(당뇨여부, .data[[v]], fill = 당뇨여부)) +
    geom_boxplot(width = 0.45, alpha = 0.8, outlier.alpha = 0.4) +
    stat_summary(fun = mean, geom = "point", shape = 23, size = 3.5, fill = "white") +
    scale_fill_manual(values = c("정상 (0)" = COL_NEG, "당뇨 (1)" = COL_POS)) +
    labs(title = title,
         subtitle = paste0(sprintf("Wilcoxon p(BH) %s · 효과크기 r = %s(%s), r_rb = %s · 보정 OR %s (%s 증가당)",
                                   row$wilcox_p_BH_표기, row$효과크기_r, row$효과크기_해석, row$방향_r_rb,
                                   row$연령성별_보정OR, row$OR_단위), extra),
         caption = "가로선 = 중앙값, 흰 다이아몬드 = 평균", x = NULL, y = y_lab) +
    theme(legend.position = "none", plot.subtitle = element_text(size = 10))
}

p1 <- binary_bar(brfss, "high_bp", c("정상 혈압 (0)", "고혈압 (1)"),
                 brfss_bin_res[brfss_bin_res$변수 == "high_bp", ],
                 "[BRFSS] 고혈압이 있으면 당뇨 비율이 약 4배")
save_plot(p1, "h01_brfss_highbp.png", width = 8, height = 5.5)

mend_glu_smd <- smd(mendeley_clean$glucose, mendeley_clean$diabetes)
p2 <- glucose_box(mendeley_clean, "glucose", "무작위 혈당 (mmol/L)",
                  mendeley_num_res[mendeley_num_res$변수 == "glucose", ],
                  "[DiaBD] 당뇨군의 무작위 혈당이 높다",
                  sprintf("\nSMD = %.2f(큼). 당뇨군이 6.5%%로 적어 순위 기반 r은 작게 나옴 → 지표마다 관점이 다름", mend_glu_smd))
save_plot(p2, "h02_mendeley_glucose.png", width = 8.5, height = 5.5)

# v1의 '당뇨 가족력' 그림은 유의하지 않은 결과(n=169)라 대표 그림을 고혈압으로 교체
fam <- mendeley_bin_res[mendeley_bin_res$변수 == "family_diabetes", ]
p3 <- binary_bar(mendeley_clean, "hypertensive", c("고혈압 없음 (0)", "고혈압 (1)"),
                 mendeley_bin_res[mendeley_bin_res$변수 == "hypertensive", ],
                 "[DiaBD] 고혈압이 있으면 당뇨 비율이 크게 높다") +
  labs(caption = sprintf("참고: 당뇨 가족력은 차이 없음 (n=%d, p(BH) %s, 보정 OR %s) — 코드북 0/1 의미 재확인 필요",
                         fam$n_해당1, fam$단변량_p_BH_표기, fam$연령성별_보정OR))
save_plot(p3, "h03_mendeley_hypertension.png", width = 8, height = 5.5)

p4 <- glucose_box(pima, "glucose_ogtt", "2시간 혈당 (mg/dL 추정)",
                  pima_num_res[pima_num_res$변수 == "glucose_ogtt", ],
                  "[Pima] 혈당이 세 데이터에서 가장 강한 단일 지표")
save_plot(p4, "h04_pima_glucose.png", width = 8.5, height = 5.5)

# ==============================================================================
# [추가 분석]
# ==============================================================================
# [추가 1] 세 집단 이상 비교: 주관적 건강(1~5단계)에 따라 BMI가 다른가 (BRFSS)
a <- aov(bmi ~ factor(gen_hlth), data = brfss)
s <- summary(a)[[1]]
tk <- TukeyHSD(a)[[1]]
anova_res <- data.frame(
  검정 = c("ANOVA", "Bartlett 등분산", "Kruskal-Wallis"),
  통계량 = c(s[1, "F value"], bartlett.test(bmi ~ factor(gen_hlth), data = brfss)$statistic,
          kruskal.test(bmi ~ factor(gen_hlth), data = brfss)$statistic),
  p = c(s[1, "Pr(>F)"], bartlett.test(bmi ~ factor(gen_hlth), data = brfss)$p.value,
        kruskal.test(bmi ~ factor(gen_hlth), data = brfss)$p.value))
anova_res$eta_sq <- c(s[1, "Sum Sq"] / sum(s[, "Sum Sq"]), NA, NA)   # 집단 간 제곱합 / 전체 제곱합
save_table(anova_res, "h05_anova_bmi_genhlth.csv")
save_table(data.frame(비교 = rownames(tk), round(tk, 4), row.names = NULL), "h05_tukey_bmi_genhlth.csv")

# [추가 2] 추세 검정: 연령대가 높을수록 당뇨 비율이 꾸준히 증가하는가
tb <- brfss |> group_by(age_group) |> summarise(x = sum(diabetes), n = n())
trend <- prop.trend.test(tb$x, tb$n)

# [추가 3] 상관분석: 정보가 겹치는 변수(다중공선성 후보) 확인. 동점이 많아 exact = FALSE
cor_pairs <- list(c("pima", "glucose_ogtt", "insulin_2h"), c("pima", "bmi", "skin_thickness"),
                  c("mendeley_clean", "systolic_bp", "diastolic_bp"), c("brfss", "phys_hlth", "gen_hlth"))
cor_res <- bind_rows(lapply(cor_pairs, function(p) {
  d <- get(p[1]); ct <- cor.test(d[[p[2]]], d[[p[3]]], method = "spearman", exact = FALSE)
  data.frame(데이터 = p[1], 변수1 = p[2], 변수2 = p[3], rho = round(unname(ct$estimate), 3), p = ct$p.value)
}))
save_table(cor_res, "h06_spearman_pairs.csv")

# [추가 4] 상호작용: BMI의 효과가 나이에 따라 다른가 (우도비검정) + 연령대별 BMI 5당 OR
m1 <- glm(diabetes ~ bmi + age_group + sex, data = brfss, family = binomial)
m2 <- glm(diabetes ~ bmi * age_group + sex, data = brfss, family = binomial)
lrt <- anova(m1, m2, test = "Chisq")
age3 <- cut(brfss$age_group, c(0, 5, 9, 13), labels = c("18-44", "45-64", "65+"))
or_by_age <- bind_rows(lapply(levels(age3), function(g) {
  r <- or_from_glm(brfss[age3 == g, ], "bmi", "sex", unit = 5)
  data.frame(연령 = g, BMI5당_OR = r$str)
}))
save_table(or_by_age, "h07_bmi_or_by_age.csv")

# [추가 5] 세 데이터 공통 결과표 (단위 환산 OR로 데이터끼리 비교 가능)
common_tbl <- bind_rows(brfss_num_res, mendeley_num_res, pima_num_res) |>
  filter(변수 %in% c("bmi", "age_group", "age", "age_years", "systolic_bp", "diastolic_bp",
                    "glucose", "glucose_ogtt")) |>
  select(데이터셋, 변수, n_당뇨없음, n_당뇨있음, 중앙값_차이, 효과크기_r, 효과크기_해석, 방향_r_rb,
         wilcox_p_BH_표기, OR_단위, 연령성별_보정OR)
save_table(common_tbl, "common_summary_3datasets.csv")

# ==============================================================================
# [결과 요약] 발표용 한 문장 결론 (수치는 실행 결과에서 자동으로 채움)
# ==============================================================================
row_of <- function(res, v) res[res$변수 == v, ]
bp <- row_of(brfss_bin_res, "high_bp"); bmi_b <- row_of(brfss_num_res, "bmi")
stroke_m <- row_of(mendeley_bin_res, "stroke"); glu_p <- row_of(pima_num_res, "glucose_ogtt")
cat("\n[결론 문장]\n")
cat(sprintf("- 고혈압이 있으면 연령·성별을 보정해도 당뇨 오즈가 %s배 (BRFSS, n=%s)\n",
            bp$연령성별_보정OR, format(nrow(brfss), big.mark = ",")))
cat(sprintf("- 나이·성별이 같다면 BMI가 5 높을 때 당뇨 오즈 %s배 (BRFSS)\n", bmi_b$연령성별_보정OR))
cat(sprintf("- 혈당이 가장 강한 단일 지표 (Pima r = %s, 10 mg/dL당 OR %s)\n", glu_p$효과크기_r, glu_p$연령성별_보정OR))
cat(sprintf("- 당뇨 가족력은 표본이 작아(%d명) 차이 없음 (p(BH) %s)\n", fam$n_해당1, fam$단변량_p_BH_표기))
cat(sprintf("- 뇌졸중(DiaBD)은 다중검정 보정 후 p = %.3f → %.3f\n", stroke_m$단변량_p, stroke_m$단변량_p_BH))
cat(sprintf("- 주관적 건강 단계별 BMI: ANOVA F = %.0f, η² = %.3f, Tukey 10쌍 중 %d쌍 유의\n",
            anova_res$통계량[1], anova_res$eta_sq[1], sum(tk[, "p adj"] < 0.05)))
cat(sprintf("- 연령 추세 검정 χ² = %.1f (자유도 1), p %s\n", unname(trend$statistic), fmt_p(trend$p.value)))
cat(sprintf("- BMI×연령 상호작용 이탈도 감소 %.1f, p %s · 연령대별 BMI 5당 OR: %s\n",
            lrt$Deviance[2], fmt_p(lrt$`Pr(>Chi)`[2]), paste(or_by_age$연령, or_by_age$BMI5당_OR, collapse = " / ")))
cat("- 공통 주의: 단면 관찰 자료라 인과관계가 아닌 연관성\n")
print(common_tbl)
message("결과 저장: results/tables, results/figures")
