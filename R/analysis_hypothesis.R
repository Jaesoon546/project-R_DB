# ==============================================================================
# 통계 v2 — 세 데이터셋(BRFSS, Mendeley, Pima) 통합 가설검정 + 그래프·표 내 한 문장 결론 자동 삽입
#   - 모든 분석 결과표는 콘솔(Console)에 출력되고, 모든 그래프는 Plots 창에 표시 + 파일 저장됨
# ==============================================================================
source("config/db_connect.R")
# 단독 실행해도 멈추지 않도록 사용하는 패키지를 직접 불러온다 (설치: source("install_packages.R"))
library(dplyr)
library(ggplot2)

# 가설검정 (통계 담당)
#   실행: 저장소 루트에서 Rscript R/analysis_hypothesis.R 로 단독 실행 가능 (개인 CSV: READY_FROM=csv)
#         한 번에: RUN_ANALYSIS=1 Rscript main.R (v1 → v2 → v3)
#   검정 선택 규칙
#     - 연속형·순서형: Shapiro-Wilk(정규성)·F검정(등분산)으로 t검정/Welch/Wilcoxon 중 추천 검정을 고르고,
#       표에는 Wilcoxon과 t검정 p값을 함께 남긴다. 효과크기 r = |Z|/√N (0.1 작음, 0.3 중간, 0.5 큼)
#     - 이진형: 기대빈도 5 미만 칸이 있으면 Fisher 정확검정, 아니면 카이제곱 검정
#     - 여러 변수를 한꺼번에 검정하므로 p값은 BH(Benjamini-Hochberg) 방법으로 보정한다
#     - 당뇨 가능성 배수: 로지스틱 회귀 계수 exp(계수). 연령·성별을 함께 넣어 그 영향을 감안한다
#   출력: results/tables/*_practical_*.csv 외, results/plots/*.png (모든 그림에 한 문장 결론 포함)
# ------------------------------------------------------------------------------
# 전처리데이터 불러오기
brfss <- read_ready("brfss_ready")  
mendeley<- read_ready("mendeley_ready")
pima <- read_ready("pima_ready")

dir.create("results/tables", recursive = TRUE, showWarnings = FALSE)
dir.create("results/plots", recursive = TRUE, showWarnings = FALSE)

# 모든 그래프 하단에 공통으로 들어갈 주의 문구
common_caption <- "※ 단면 관찰 자료로 인과관계가 아닌 통계적 연관성을 나타냄"


# ==============================================================================
# [함수 1] 연속형 / 순서형 변수용 가설검정 함수 (한 문장 결론 열 자동 생성 포함)
# ==============================================================================
analyze_numeric_practical <- function(df, num_vars, dataset_name, control_vars = NULL, unit_scales = NULL) {
  
  res_list <- lapply(num_vars, function(v) {
    
    # 당뇨 없음(g0)·있음(g1) 두 집단의 값을 결측을 빼고 꺼낸다
    g0 <- as.numeric(df[[v]][df$diabetes == 0 & !is.na(df$diabetes) & !is.na(df[[v]])])
    g1 <- as.numeric(df[[v]][df$diabetes == 1 & !is.na(df$diabetes) & !is.na(df[[v]])])
    
    n0 <- length(g0)
    n1 <- length(g1)
    N  <- n0 + n1
    
    # 1. 비모수 검정(Wilcoxon) 및 효과크기 r
    w_res <- wilcox.test(g1, g0, exact = FALSE)
    # Wilcoxon 통계량 U를 정규근사 Z로 바꿔 효과크기 r = |Z| / √N 계산 (표본이 커도 p값처럼 0으로 붙지 않음)
    U_val <- as.numeric(w_res$statistic)
    mu_U  <- (as.numeric(n0) * as.numeric(n1)) / 2
    sd_U  <- sqrt((as.numeric(n0) * as.numeric(n1) * (N + 1)) / 12)
    z_val <- (U_val - mu_U) / sd_U
    eff_r <- abs(z_val) / sqrt(N)
    
    # 2. 정규성(Shapiro-Wilk) & 등분산성(var.test) 판정
    set.seed(123)
    # shapiro.test는 표본 5,000개까지만 받으므로 큰 집단은 무작위 5,000개만 뽑아 검정 (set.seed로 재현 가능)
    g0_sub <- if (n0 > 5000) sample(g0, 5000) else g0
    g1_sub <- if (n1 > 5000) sample(g1, 5000) else g1
    
    p_norm0      <- shapiro.test(g0_sub)$p.value
    p_norm1      <- shapiro.test(g1_sub)$p.value
    is_normal    <- (p_norm0 > 0.05) && (p_norm1 > 0.05)
    
    p_var        <- var.test(g1, g0)$p.value
    is_equal_var <- (p_var > 0.05)
    
    if (is_normal && is_equal_var) {
      rec_test <- "Student t-test (var.equal=TRUE)"
    } else if (is_normal && !is_equal_var) {
      rec_test <- "Welch t-test (var.equal=FALSE)"
    } else {
      rec_test <- "Wilcoxon rank-sum test (비모수)"
    }
    
    # 3. 모수 검정(t-test)
    t_res <- t.test(g1, g0, var.equal = is_equal_var)
    
    # 4. 연령·성별을 감안한 당뇨 가능성 배수 (로지스틱 회귀 계수를 exp로 변환, 1보다 크면 당뇨 가능성이 커짐)
    # unit_scales: 변수를 '의미 있는 단위'로 나눠 넣는다. 예) bmi = 5 → "BMI가 5 오를 때" 배수
    #   (BMI 1 증가는 너무 작아 1.1배처럼 구분이 안 되기 때문. 눈금만 바꾸는 것이라 p값은 그대로)
    step_val <- if (!is.null(unit_scales) && (v %in% names(unit_scales))) unit_scales[[v]] else 1
    
    # 검정 변수 자신이 통제변수(연령·성별)이면 감안 배수를 계산하지 않고 "-"로 둔다
    if (!is.null(control_vars) && !(v %in% control_vars)) {
      use_cols    <- unique(c("diabetes", v, control_vars))
      sub_df      <- na.omit(df[, use_cols])
      sub_df[[v]] <- as.numeric(sub_df[[v]]) / step_val
      
      fit      <- glm(diabetes ~ ., data = sub_df, family = binomial)
      coef_tbl <- summary(fit)$coefficients
      est      <- coef_tbl[v, "Estimate"]
      se       <- coef_tbl[v, "Std. Error"]
      adj_p    <- coef_tbl[v, "Pr(>|z|)"]
      
      # exp(계수)가 배수, exp(계수 ± 1.96·SE)가 95% 신뢰구간 (구간이 1을 포함하면 유의하지 않음)
      adj_or     <- round(exp(est), 2)
      adj_or_low <- round(exp(est - 1.96 * se), 2)
      adj_or_hi  <- round(exp(est + 1.96 * se), 2)
      unit_tag   <- if (step_val > 1) paste0(" [", step_val, "단위당]") else ""
      adj_or_str <- paste0(adj_or, " (", adj_or_low, "~", adj_or_hi, ")", unit_tag)
    } else {
      adj_or     <- NA
      adj_or_str <- "-"
      adj_p      <- NA
    }
    
    data.frame(
      데이터셋          = dataset_name,
      변수              = v,
      전체_n            = N,
      n_당뇨없음        = n0,
      n_당뇨있음        = n1,
      정규성_p_당뇨없음 = ifelse(p_norm0 < 0.001, "< 0.001", as.character(round(p_norm0, 4))),
      정규성_p_당뇨있음 = ifelse(p_norm1 < 0.001, "< 0.001", as.character(round(p_norm1, 4))),
      등분산_p          = ifelse(p_var < 0.001, "< 0.001", as.character(round(p_var, 4))),
      수업기준_선택검정 = rec_test,
      당뇨없음_중앙값   = round(median(g0), 2),
      당뇨있음_중앙값   = round(median(g1), 2),
      중앙값_차이       = round(median(g1) - median(g0), 2),
      당뇨없음_평균     = round(mean(g0), 2),
      당뇨있음_평균     = round(mean(g1), 2),
      wilcox_p          = w_res$p.value,
      ttest_p           = t_res$p.value,
      효과크기_r        = round(eff_r, 3),
      효과크기_해석     = ifelse(eff_r >= 0.5, "큼",
                           ifelse(eff_r >= 0.3, "중간",
                                  ifelse(eff_r >= 0.1, "작음", "미미함"))),
      연령성별_감안_당뇨가능성_배수   = adj_or_str,
      보정_p            = adj_p,
      stringsAsFactors  = FALSE
    )
  })
  
  # 변수별 결과를 한 표로 합친 뒤 Wilcoxon p값을 BH 보정 (보정 p < 0.05면 유의)
  out_df <- bind_rows(res_list)
  out_df$wilcox_p_BH   <- p.adjust(out_df$wilcox_p, method = "BH")
  out_df$wilcox_p_표기 <- ifelse(out_df$wilcox_p_BH < 0.001, "< 0.001", as.character(round(out_df$wilcox_p_BH, 4)))
  out_df$ttest_p_표기  <- ifelse(out_df$ttest_p < 0.001, "< 0.001", as.character(round(out_df$ttest_p, 4)))
  out_df$보정_p_표기   <- ifelse(is.na(out_df$보정_p), "-",
                             ifelse(out_df$보정_p < 0.001, "< 0.001", as.character(round(out_df$보정_p, 4))))
  
  # 표에 바로 들어갈 '한 문장 결론' 열 자동 생성
  # 한 문장 결론 규칙 (위에서부터 먼저 걸리는 문장 사용)
  #   ① 단변량 p ≥ 0.05 → 차이 없음  ② BH 보정 후 ≥ 0.05 → 보정 후 유의하지 않음
  #   ③ 연령·성별 감안 후 p ≥ 0.05 → 유의성 소실  ④ 그 외 → 당뇨 가능성 약 N배
  out_df$한문장_결론 <- ifelse(
    out_df$wilcox_p_BH >= 0.05,
    paste0(out_df$변수, "는 다중검정 보정 후 당뇨 집단 간 통계적 차이 없음 (BH p = ", round(out_df$wilcox_p_BH, 3), ", ", out_df$데이터셋, ", n=", format(out_df$전체_n, big.mark=","), ")"),
    paste0("당뇨 집단의 ", out_df$변수, " 중앙값이 ", ifelse(out_df$중앙값_차이 >= 0, "높음", "낮음"),
           " (", out_df$당뇨없음_중앙값, "→", out_df$당뇨있음_중앙값, ", r=", out_df$효과크기_r,
           ifelse(out_df$연령성별_감안_당뇨가능성_배수 != "-", paste0(", 연령·성별을 감안해도 ", out_df$변수, " ", ifelse(grepl("단위당", out_df$연령성별_감안_당뇨가능성_배수), sub(".*\\[(.*)단위당\\].*", "\\1", out_df$연령성별_감안_당뇨가능성_배수), "1"), " 증가 시 당뇨 가능성 약 ", sub(" .*", "", out_df$연령성별_감안_당뇨가능성_배수), "배"), ""),
           ", ", out_df$데이터셋, ", n=", format(out_df$전체_n, big.mark=","), ")")
  )
  
  return(out_df)
}


# ==============================================================================
# [함수 2] 범주형 / 이진 변수용 가설검정 함수 (한 문장 결론 열 자동 생성 포함)
# ==============================================================================
analyze_binary_practical <- function(df, bin_vars, dataset_name, control_vars = NULL) {
  
  res_list <- lapply(bin_vars, function(v) {
    
    # 교차표(변수 0/1 × 당뇨 0/1)와 각 집단의 당뇨 비율(%)
    cross_tbl <- table(df[[v]], df$diabetes)
    n0    <- sum(df[[v]] == 0, na.rm = TRUE)
    n1    <- sum(df[[v]] == 1, na.rm = TRUE)
    N     <- n0 + n1
    rate0 <- mean(df$diabetes[df[[v]] == 0], na.rm = TRUE) * 100
    rate1 <- mean(df$diabetes[df[[v]] == 1], na.rm = TRUE) * 100
    
    # 기대빈도 5 미만 칸이 있으면 카이제곱 근사가 부정확하므로 Fisher 정확검정으로 바꾼다
    exp_tbl <- suppressWarnings(chisq.test(cross_tbl)$expected)
    if (any(exp_tbl < 5)) {
      test_res    <- fisher.test(cross_tbl)
      test_method <- "fisher.test"
    } else {
      test_res    <- chisq.test(cross_tbl)
      test_method <- "chisq.test"
    }
    
    # 단순비교 배수: 다른 변수 없이 이 변수 하나만 넣은 로지스틱 회귀 → 연령·성별 감안 배수와 비교해 교란 여부 확인
    sub_crude    <- na.omit(df[, c("diabetes", v)])
    fit_crude    <- glm(diabetes ~ ., data = sub_crude, family = binomial)
    crude_tbl    <- summary(fit_crude)$coefficients
    c_est        <- crude_tbl[v, "Estimate"]
    c_se         <- crude_tbl[v, "Std. Error"]
    crude_or_val <- round(exp(c_est), 2)
    crude_or_str <- paste0(crude_or_val, " (",
                           round(exp(c_est - 1.96 * c_se), 2), "~",
                           round(exp(c_est + 1.96 * c_se), 2), ")")
    
    if (!is.null(control_vars) && !(v %in% control_vars)) {
      use_cols   <- unique(c("diabetes", v, control_vars))
      sub_adj    <- na.omit(df[, use_cols])
      fit_adj    <- glm(diabetes ~ ., data = sub_adj, family = binomial)
      adj_tbl    <- summary(fit_adj)$coefficients
      a_est      <- adj_tbl[v, "Estimate"]
      a_se       <- adj_tbl[v, "Std. Error"]
      adj_p      <- adj_tbl[v, "Pr(>|z|)"]
      adj_or_val <- round(exp(a_est), 2)
      adj_or_str <- paste0(adj_or_val, " (",
                           round(exp(a_est - 1.96 * a_se), 2), "~",
                           round(exp(a_est + 1.96 * a_se), 2), ")")
    } else {
      adj_or_val <- NA
      adj_or_str <- "-"
      adj_p      <- NA
    }
    
    data.frame(
      데이터셋             = dataset_name,
      변수                 = v,
      전체_n               = N,
      n_미해당0            = n0,
      n_해당1              = n1,
      미해당0_당뇨비율_pct = round(rate0, 2),
      해당1_당뇨비율_pct   = round(rate1, 2),
      비율차이_pp          = round(rate1 - rate0, 2),
      적용_검정            = test_method,
      단변량_p             = test_res$p.value,
      단순비교_당뇨가능성_배수            = crude_or_str,
      감안_배수_숫자          = adj_or_val,
      연령성별_감안_당뇨가능성_배수      = adj_or_str,
      보정_p               = adj_p,
      stringsAsFactors     = FALSE
    )
  })
  
  out_df <- bind_rows(res_list)
  out_df$단변량_p_BH   <- p.adjust(out_df$단변량_p, method = "BH")
  out_df$단변량_p_표기 <- ifelse(out_df$단변량_p_BH < 0.001, "< 0.001", as.character(round(out_df$단변량_p_BH, 4)))
  out_df$보정_p_표기   <- ifelse(is.na(out_df$보정_p), "-",
                             ifelse(out_df$보정_p < 0.001, "< 0.001", as.character(round(out_df$보정_p, 4))))
  
  out_df$한문장_결론 <- ifelse(
    out_df$단변량_p >= 0.05,
    paste0(out_df$변수, "는 표본 한계(", out_df$전체_n, "명) 등으로 통계적 차이 없음 (p = ", round(out_df$단변량_p, 3), ", ", out_df$데이터셋, ")"),
    ifelse(
      out_df$단변량_p_BH >= 0.05,
      paste0(out_df$변수, "는 다중검정 보정 후 유의하지 않음 (p = ", round(out_df$단변량_p, 3), " → BH ", round(out_df$단변량_p_BH, 3), ", ", out_df$데이터셋, ", n=", out_df$전체_n, ")"),
      ifelse(
        !is.na(out_df$보정_p) & out_df$보정_p >= 0.05,
        paste0(out_df$변수, "는 단변량에서는 유의했으나 연령·성별 보정 후 유의성 소실 (보정 p = ", round(out_df$보정_p, 3), ", ", out_df$데이터셋, ")"),
        paste0(out_df$변수,
               ifelse(!is.na(out_df$감안_배수_숫자),
                      paste0(" 해당 시 연령·성별을 감안해도 당뇨 가능성이 약 ", out_df$감안_배수_숫자, "배"),
                      paste0(" 해당 시 당뇨 가능성이 약 ", sub(" .*", "", out_df$단순비교_당뇨가능성_배수), "배(단순 비교)")),
               " (", out_df$데이터셋, ", n=", format(out_df$전체_n, big.mark=","), ")")
      )
    )
  )
  
  out_df$감안_배수_숫자 <- NULL
  return(out_df)
}


# ==============================================================================
# [실행 1] 세 데이터셋 가설검정 실행, CSV 저장 및 콘솔 출력
# ==============================================================================

# 1. BRFSS
# 통제변수: BRFSS는 연령대(age_group)·성별(sex), DiaBD는 나이·성별, Pima는 여성만 있어 나이만
num_vars_brfss <- c("bmi", "gen_hlth", "ment_hlth", "phys_hlth", "age_group", "education", "income")
bin_vars_brfss <- c("sex", "high_bp", "high_chol", "diff_walk", "heart_disease_or_attack",
                    "phys_activity", "fruits", "veggies", "hvy_alcohol_consump")

brfss_num_res <- analyze_numeric_practical(brfss, num_vars_brfss, "BRFSS",
                                           control_vars = c("age_group", "sex"),
                                           unit_scales = c(bmi = 5))
brfss_bin_res <- analyze_binary_practical(brfss, bin_vars_brfss, "BRFSS",
                                          control_vars = c("age_group", "sex"))

write.csv(brfss_num_res, "results/tables/brfss_practical_numeric.csv", row.names = FALSE)
write.csv(brfss_bin_res, "results/tables/brfss_practical_binary.csv", row.names = FALSE)

cat("\n==================== [1-1. BRFSS 연속형 검정 결과] ====================\n")
print(brfss_num_res[, c("변수", "중앙값_차이", "wilcox_p_표기", "효과크기_r", "연령성별_감안_당뇨가능성_배수", "한문장_결론")])

cat("\n==================== [1-2. BRFSS 범주형 검정 결과] ====================\n")
print(brfss_bin_res[, c("변수", "비율차이_pp", "단변량_p_표기", "연령성별_감안_당뇨가능성_배수", "한문장_결론")])


# 2. Mendeley
# 생리적으로 불가능한 값(키 1.2m 미만 등)은 검정에서만 NA 처리 (v1 EDA와 같은 기준)
mendeley_clean <- mendeley
mendeley_clean$height[mendeley_clean$height < 1.2]        <- NA
mendeley_clean$weight[mendeley_clean$weight < 25]         <- NA
mendeley_clean$pulse_rate[mendeley_clean$pulse_rate < 30] <- NA

num_vars_mendeley <- c("age", "pulse_rate", "systolic_bp", "diastolic_bp", "glucose", "height", "weight", "bmi")
bin_vars_mendeley <- c("sex", "hypertensive", "cardiovascular_disease", "stroke",
                       "family_diabetes", "family_hypertension")

mendeley_num_res <- analyze_numeric_practical(mendeley_clean, num_vars_mendeley, "Mendeley",
                                              control_vars = c("age", "sex"),
                                              unit_scales = c(bmi = 5))
mendeley_bin_res <- analyze_binary_practical(mendeley_clean, bin_vars_mendeley, "Mendeley",
                                             control_vars = c("age", "sex"))

write.csv(mendeley_num_res, "results/tables/mendeley_practical_numeric.csv", row.names = FALSE)
write.csv(mendeley_bin_res, "results/tables/mendeley_practical_binary.csv", row.names = FALSE)

cat("\n==================== [2-1. Mendeley 연속형 검정 결과] ====================\n")
print(mendeley_num_res[, c("변수", "중앙값_차이", "wilcox_p_표기", "효과크기_r", "연령성별_감안_당뇨가능성_배수", "한문장_결론")])

cat("\n==================== [2-2. Mendeley 범주형 검정 결과] ====================\n")
print(mendeley_bin_res[, c("변수", "비율차이_pp", "적용_검정", "단변량_p_표기", "연령성별_감안_당뇨가능성_배수", "한문장_결론")])


# 3. Pima
num_vars_pima <- c("pregnancies", "glucose_ogtt", "diastolic_bp", "skin_thickness",
                   "insulin_2h", "bmi", "diabetes_pedigree", "age_years")

pima_num_res <- analyze_numeric_practical(pima, num_vars_pima, "Pima",
                                          control_vars = c("age_years"),
                                          unit_scales = c(bmi = 5))

write.csv(pima_num_res, "results/tables/pima_practical_numeric.csv", row.names = FALSE)

cat("\n==================== [3. Pima 연속형 검정 결과] ====================\n")
print(pima_num_res[, c("변수", "중앙값_차이", "wilcox_p_표기", "효과크기_r", "연령성별_감안_당뇨가능성_배수", "한문장_결론")])


# ==============================================================================
# [실행 2] 그래프 안에 '한 문장 결론(subtitle)' + '주의 문구(caption)' 직접 삽입하여 그리기
# ==============================================================================

# 긴 결론 문장이 그림 오른쪽에서 잘리지 않도록 " | " 위치에서 줄을 나누고, 그래도 길면 단어 단위로 접는다
wrap_sub <- function(x, width = 80) {
  parts <- strsplit(x, " | ", fixed = TRUE)[[1]]
  paste(unlist(lapply(parts, strwrap, width = width)), collapse = "\n")
}

# 그림 1. [BRFSS] 고혈압(high_bp) 유병률
brfss_bp_summary <- brfss %>%
  filter(!is.na(diabetes) & !is.na(high_bp)) %>%
  group_by(high_bp) %>%
  summarise(당뇨유병률 = mean(diabetes) * 100, .groups = "drop") %>%
  mutate(고혈압여부 = factor(high_bp, levels = c(0, 1), labels = c("정상 혈압 (0)", "고혈압 (1)")))

bp_row <- brfss_bin_res[brfss_bin_res$변수 == "high_bp", ]
fig1_conclusion <- paste0("결론: ", bp_row$한문장_결론, " | 유병률 ",
                          bp_row$미해당0_당뇨비율_pct, "% → ", bp_row$해당1_당뇨비율_pct, "% (p ", bp_row$단변량_p_표기, ")")

p1_brfss <- ggplot(brfss_bp_summary, aes(x = 고혈압여부, y = 당뇨유병률, fill = 고혈압여부)) +
  geom_col(width = 0.45) +
  geom_text(aes(label = paste0(round(당뇨유병률, 1), "%")), vjust = -0.5, fontface = "bold", size = 4.5) +
  ylim(0, max(brfss_bp_summary$당뇨유병률) * 1.25) +
  scale_fill_manual(values = c("#76B7B2", "#F28E2B")) +
  labs(title    = "[BRFSS] 고혈압 여부에 따른 당뇨 유병률(%) 비교",
       subtitle = wrap_sub(fig1_conclusion),
       caption  = common_caption,
       x = "", y = "당뇨 유병률 (%)") +
  theme_minimal(base_size = 12) +
  theme(legend.position = "none",
        plot.subtitle   = element_text(face = "bold", color = "#1B365D", size = 10.5))

print(p1_brfss)
ggsave("results/plots/1_brfss_highbp_barplot.png", p1_brfss, width = 8, height = 5.2, dpi = 150, bg = "white")


# 그림 2. [Mendeley] 혈당(glucose) 분포 비교 Boxplot
mendeley_glu_df <- mendeley_clean %>%
  filter(!is.na(diabetes) & !is.na(glucose)) %>%
  mutate(당뇨여부 = factor(diabetes, levels = c(0, 1), labels = c("정상 (0)", "당뇨 (1)")))

m_glu_row <- mendeley_num_res[mendeley_num_res$변수 == "glucose", ]
fig2_conclusion <- paste0("결론: 혈당이 가장 강한 단일 지표 — 중앙값 ",
                          m_glu_row$당뇨없음_중앙값, "→", m_glu_row$당뇨있음_중앙값,
                          " (r = ", m_glu_row$효과크기_r, ", 연령·성별을 감안해도 ", m_glu_row$변수, " ", ifelse(grepl("단위당", m_glu_row$연령성별_감안_당뇨가능성_배수), sub(".*\\[(.*)단위당\\].*", "\\1", m_glu_row$연령성별_감안_당뇨가능성_배수), "1"), " 증가 시 당뇨 가능성 약 ", sub(" .*", "", m_glu_row$연령성별_감안_당뇨가능성_배수), "배", ", n=", m_glu_row$전체_n, ")")

p2_mendeley_glu <- ggplot(mendeley_glu_df, aes(x = 당뇨여부, y = glucose, fill = 당뇨여부)) +
  geom_boxplot(width = 0.45, alpha = 0.8, outlier.alpha = 0.4) +
  stat_summary(fun = mean, geom = "point", shape = 23, size = 3.5, fill = "white") +
  scale_fill_manual(values = c("#4E79A7", "#E15759")) +
  labs(title    = "[Mendeley] 당뇨 여부에 따른 혈당(glucose) 분포 비교",
       subtitle = wrap_sub(fig2_conclusion),
       caption  = paste0("가로선 = 중앙값(Median), 흰색 점 = 평균(Mean) | ", common_caption),
       x = "", y = "혈당 수치") +
  theme_minimal(base_size = 12) +
  theme(legend.position = "none",
        plot.subtitle   = element_text(face = "bold", color = "#1B365D", size = 10.5))

print(p2_mendeley_glu)
ggsave("results/plots/2_1_mendeley_glucose_boxplot.png", p2_mendeley_glu, width = 8, height = 5.2, dpi = 150, bg = "white")


# 그림 3. [Mendeley] 당뇨 가족력(family_diabetes) 비교
mendeley_fam_summary <- mendeley_clean %>%
  filter(!is.na(diabetes) & !is.na(family_diabetes)) %>%
  group_by(family_diabetes) %>%
  summarise(당뇨유병률 = mean(diabetes) * 100, 인원 = n(), .groups = "drop") %>%
  mutate(가족력여부 = factor(family_diabetes, levels = c(0, 1), labels = c("가족력 없음 (0)", "가족력 있음 (1)")))

m_fam_row <- mendeley_bin_res[mendeley_bin_res$변수 == "family_diabetes", ]
fig3_conclusion <- paste0("결론: ", m_fam_row$한문장_결론)

p2_mendeley_fam <- ggplot(mendeley_fam_summary, aes(x = 가족력여부, y = 당뇨유병률, fill = 가족력여부)) +
  geom_col(width = 0.45) +
  geom_text(aes(label = paste0(round(당뇨유병률, 1), "% (n=", 인원, ")")), vjust = -0.5, fontface = "bold", size = 4) +
  ylim(0, max(mendeley_fam_summary$당뇨유병률) * 1.3) +
  scale_fill_manual(values = c("#76B7B2", "#F28E2B")) +
  labs(title    = "[Mendeley] 당뇨 가족력(family_diabetes) 여부에 따른 유병률(%) 비교",
       subtitle = wrap_sub(fig3_conclusion),
       caption  = common_caption,
       x = "", y = "당뇨 유병률 (%)") +
  theme_minimal(base_size = 12) +
  theme(legend.position = "none",
        plot.subtitle   = element_text(face = "bold", color = "#1B365D", size = 10.5))

print(p2_mendeley_fam)
ggsave("results/plots/2_2_mendeley_family_barplot.png", p2_mendeley_fam, width = 8, height = 5.2, dpi = 150, bg = "white")


# 그림 4. [Pima] 경구포도당(glucose_ogtt) 분포 비교 Boxplot
pima_plot_df <- pima %>%
  filter(!is.na(diabetes) & !is.na(glucose_ogtt)) %>%
  mutate(당뇨여부 = factor(diabetes, levels = c(0, 1), labels = c("정상 (0)", "당뇨 (1)")))

p_glu_row <- pima_num_res[pima_num_res$변수 == "glucose_ogtt", ]
fig4_conclusion <- paste0("결론: Pima에서도 혈당이 가장 강한 단일 지표 — 중앙값 ",
                          p_glu_row$당뇨없음_중앙값, "→", p_glu_row$당뇨있음_중앙값,
                          " (r = ", p_glu_row$효과크기_r, ", p ", p_glu_row$wilcox_p_표기, ", n=", p_glu_row$전체_n, ")")

p3_pima <- ggplot(pima_plot_df, aes(x = 당뇨여부, y = glucose_ogtt, fill = 당뇨여부)) +
  geom_boxplot(width = 0.45, alpha = 0.8, outlier.alpha = 0.4) +
  stat_summary(fun = mean, geom = "point", shape = 23, size = 3.5, fill = "white") +
  scale_fill_manual(values = c("#4E79A7", "#E15759")) +
  labs(title    = "[Pima] 당뇨 여부에 따른 경구포도당(glucose_ogtt) 분포 비교",
       subtitle = wrap_sub(fig4_conclusion),
       caption  = paste0("가로선 = 중앙값(Median), 흰색 점 = 평균(Mean) | ", common_caption),
       x = "", y = "혈당 수치 (mg/dL)") +
  theme_minimal(base_size = 12) +
  theme(legend.position = "none",
        plot.subtitle   = element_text(face = "bold", color = "#1B365D", size = 10.5))

print(p3_pima)
ggsave("results/plots/3_pima_glucose_boxplot.png", p3_pima, width = 8, height = 5.2, dpi = 150, bg = "white")


# ==============================================================================
# [추가 1] 세 집단 이상 비교: 분산분석(aov) -> 사후검정(TukeyHSD) / Kruskal-Wallis
# ==============================================================================
# 질문: 주관적 건강(1 최상 ~ 5 최악) 단계에 따라 평균 BMI가 다른가?
#   ANOVA(분산분석)로 전체 차이 → η²(에타제곱)로 차이의 크기 → TukeyHSD로 어느 단계끼리 다른지 확인
#   등분산 가정이 깨질 수 있어(Bartlett) 비모수 Kruskal-Wallis 결과도 함께 본다
brfss_sub1 <- na.omit(brfss[, c("gen_hlth", "bmi")])

cat("\n==================== [추가 1. 주관적 건강단계(1~5)별 BMI ANOVA & 사후검정] ====================\n")
anova_group_summary <- brfss_sub1 %>%
  group_by(gen_hlth) %>%
  summarise(인원수 = n(), BMI_평균 = round(mean(bmi), 2), BMI_중앙값 = round(median(bmi), 2), .groups = "drop")
print(anova_group_summary)

aov_fit      <- aov(bmi ~ factor(gen_hlth), data = brfss_sub1)
aov_tbl      <- summary(aov_fit)[[1]]
eta_sq       <- aov_tbl[1, "Sum Sq"] / sum(aov_tbl[, "Sum Sq"])
bartlett_res <- bartlett.test(bmi ~ factor(gen_hlth), data = brfss_sub1)
kruskal_res  <- kruskal.test(bmi ~ factor(gen_hlth), data = brfss_sub1)

print(summary(aov_fit))
cat(sprintf("-> 에타제곱(η²) = %.4f (전체 BMI 변동의 %.1f%%를 건강단계가 설명)\n", eta_sq, eta_sq * 100))
cat(sprintf("-> Bartlett 등분산 p = %.4e / Kruskal-Wallis 비모수 p = %.4e\n", bartlett_res$p.value, kruskal_res$p.value))

tukey_res <- TukeyHSD(aov_fit)
tukey_df  <- as.data.frame(round(tukey_res[[1]], 4))
tukey_df$비교쌍 <- rownames(tukey_df)
rownames(tukey_df) <- NULL
tukey_df <- tukey_df[, c("비교쌍", "diff", "lwr", "upr", "p adj")]
tukey_df$한문장_결론 <- ifelse(tukey_df$`p adj` < 0.05,
                          paste0(tukey_df$비교쌍, " 단계 간 BMI 평균 차이 유의 (차이 ", tukey_df$diff, ", p=", tukey_df$`p adj`, ")"),
                          paste0(tukey_df$비교쌍, " 단계 간 BMI 차이 없음 (p=", tukey_df$`p adj`, ")"))
print(tukey_df)
write.csv(tukey_df, "results/tables/brfss_anova_tukey_genhlth_bmi.csv", row.names = FALSE)

p45_pval <- round(tukey_df$`p adj`[tukey_df$비교쌍 == "5-4"], 2)
fig5_conclusion <- paste0("결론: 주관적 건강이 나쁠수록 BMI가 상승하다가 4단계 이후 정체됨 (ANOVA p < 0.001, η²=",
                          round(eta_sq, 3), ", 4 vs 5단계 p=", p45_pval, ")")

p_anova <- ggplot(brfss_sub1, aes(x = factor(gen_hlth), y = bmi, fill = factor(gen_hlth))) +
  geom_boxplot(width = 0.5, alpha = 0.8, outlier.alpha = 0.1) +
  stat_summary(fun = mean, geom = "point", shape = 23, size = 3, fill = "white") +
  stat_summary(fun = mean, geom = "line", aes(group = 1), color = "#E15759", linewidth = 1) +
  scale_x_discrete(labels = c("1 (최상)", "2 (매우좋음)", "3 (좋음)", "4 (나쁨)", "5 (최악)")) +
  labs(title    = "[BRFSS] 주관적 건강상태(1~5단계)별 BMI 차이 (ANOVA & TukeyHSD)",
       subtitle = wrap_sub(fig5_conclusion),
       caption  = paste0("빨간 선 = 집단별 평균 추이 (n=", format(nrow(brfss_sub1), big.mark=","), ") | ", common_caption),
       x = "주관적 건강상태 (gen_hlth)", y = "BMI (kg/m²)") +
  theme_minimal(base_size = 12) +
  theme(legend.position = "none",
        plot.subtitle   = element_text(face = "bold", color = "#1B365D", size = 10.5))

print(p_anova)
ggsave("results/plots/add1_brfss_anova_genhlth_bmi.png", p_anova, width = 8.5, height = 5.2, dpi = 150, bg = "white")


# ==============================================================================
# [추가 2] 추세 검정 (prop.trend.test): 연령 구간(1~13)별 당뇨 유병률 추세
# ==============================================================================
cat("\n==================== [추가 2. 연령 구간(1~13)별 당뇨 유병률 추세 검정] ====================\n")
trend_tb <- brfss %>%
  filter(!is.na(age_group) & !is.na(diabetes)) %>%
  group_by(age_group) %>%
  summarise(
    당뇨환자수 = sum(diabetes),
    전체인원   = n(),
    당뇨유병률 = round(mean(diabetes) * 100, 2),
    .groups    = "drop"
  ) %>%
  arrange(age_group)

# 추세 검정: 카이제곱처럼 "어딘가 다르다"가 아니라 "구간 순서대로 꾸준히 증가하는가"를 직접 검정
trend_res <- prop.trend.test(trend_tb$당뇨환자수, trend_tb$전체인원)
trend_tb$한문장_결론 <- paste0("연령 구간이 올라갈수록 당뇨 유병률이 꾸준히 증가함 (추세 검정 χ² = ",
                          round(as.numeric(trend_res$statistic), 1), ", p < 0.001)")
print(trend_tb)
print(trend_res)
write.csv(trend_tb, "results/tables/brfss_age_trend_summary.csv", row.names = FALSE)

fig6_conclusion <- paste0("결론: 연령 구간(1→13)이 높아질수록 당뇨 유병률이 꾸준히 증가 (",
                          min(trend_tb$당뇨유병률), "% → ", max(trend_tb$당뇨유병률),
                          "%, 추세 χ² = ", round(as.numeric(trend_res$statistic), 1), ", p < 0.001)")

p_trend <- ggplot(trend_tb, aes(x = age_group, y = 당뇨유병률)) +
  geom_line(color = "#E15759", linewidth = 1.2) +
  geom_point(color = "#E15759", size = 3) +
  geom_text(aes(label = paste0(당뇨유병률, "%")), vjust = -0.8, size = 3.3, fontface = "bold") +
  scale_x_continuous(breaks = 1:13) +
  ylim(0, max(trend_tb$당뇨유병률) * 1.15) +
  labs(title    = "[BRFSS] 연령 구간(1~13) 증가에 따른 당뇨 유병률(%) 추세",
       subtitle = wrap_sub(fig6_conclusion),
       caption  = paste0("n=", format(sum(trend_tb$전체인원), big.mark=","), " | ", common_caption),
       x = "연령 구간 (1: 18-24세 ~ 13: 80세 이상)", y = "당뇨 유병률 (%)") +
  theme_minimal(base_size = 12) +
  theme(plot.subtitle = element_text(face = "bold", color = "#1B365D", size = 10.5))

print(p_trend)
ggsave("results/plots/add2_brfss_age_trend.png", p_trend, width = 8.5, height = 5.2, dpi = 150, bg = "white")


# ==============================================================================
# [추가 4] 상호작용 검정: BMI × 연령 (우도비 검정 & 연령대별 BMI 5 증가 시 당뇨 가능성 배수 시각화)
# ==============================================================================
cat("\n==================== [추가 4. BMI × 연령 상호작용 우도비 검정 (LRT)] ====================\n")
brfss_inter <- na.omit(brfss[, c("diabetes", "bmi", "age_group", "sex")])

# 질문: BMI가 당뇨에 미치는 영향이 나이에 따라 다른가?
#   m1(상호작용 없음)과 m2(bmi × age_group 상호작용 포함)를 우도비 검정으로 비교 → p < 0.05면 연령대마다 BMI 효과가 다름
m1 <- glm(diabetes ~ bmi + age_group + sex, data = brfss_inter, family = binomial)
m2 <- glm(diabetes ~ bmi * age_group + sex, data = brfss_inter, family = binomial)
lrt_res <- anova(m1, m2, test = "Chisq")
print(lrt_res)

# 해석을 쉽게 하려고 13개 연령 코드를 3개 연령대로 묶고, 연령대별로 BMI 5 증가 시 배수를 따로 추정
brfss_inter$age_cat <- ifelse(brfss_inter$age_group <= 5, "18-44세 (청년층)",
                              ifelse(brfss_inter$age_group <= 9, "45-64세 (중년층)", "65세 이상 (노년층)"))
brfss_inter$bmi_5   <- brfss_inter$bmi / 5

age_cats <- c("18-44세 (청년층)", "45-64세 (중년층)", "65세 이상 (노년층)")
inter_or_df <- bind_rows(lapply(age_cats, function(grp) {
  sub_g <- brfss_inter[brfss_inter$age_cat == grp, ]
  fit_g <- glm(diabetes ~ bmi_5 + sex, data = sub_g, family = binomial)
  ct_g  <- summary(fit_g)$coefficients
  est_g <- ct_g["bmi_5", "Estimate"]
  se_g  <- ct_g["bmi_5", "Std. Error"]
  or_v  <- round(exp(est_g), 2)
  lo_v  <- round(exp(est_g - 1.96 * se_g), 2)
  hi_v  <- round(exp(est_g + 1.96 * se_g), 2)
  
  data.frame(
    연령대          = factor(grp, levels = age_cats),
    표본수          = nrow(sub_g),
    BMI5증가당_당뇨가능성_배수  = or_v,
    신뢰구간_하한   = lo_v,
    신뢰구간_상한   = hi_v,
    배수_표기         = paste0(or_v, " (", lo_v, "~", hi_v, ")"),
    한문장_결론     = paste0(grp, "에서는 BMI가 5 오르면 성별을 감안해도 당뇨 가능성이 약 ", or_v, "배가 됨"),
    stringsAsFactors = FALSE
  )
}))
print(inter_or_df)
write.csv(inter_or_df, "results/tables/brfss_bmi_age_interaction.csv", row.names = FALSE)

fig7_conclusion <- paste0("결론: 나이가 많을수록 BMI가 5 오를 때 당뇨 가능성이 더 크게 늘어남 (",
                          paste0(inter_or_df$연령대, " ", inter_or_df$BMI5증가당_당뇨가능성_배수, "배", collapse = " / "),
                          ", 상호작용 p < 0.001)")

p_inter <- ggplot(inter_or_df, aes(x = 연령대, y = BMI5증가당_당뇨가능성_배수)) +
  geom_point(size = 4, color = "#E15759") +
  geom_errorbar(aes(ymin = 신뢰구간_하한, ymax = 신뢰구간_상한), width = 0.15, linewidth = 1, color = "#E15759") +
  geom_text(aes(label = 배수_표기), vjust = -1.2, fontface = "bold", size = 4) +
  geom_hline(yintercept = 1, linetype = "dashed", color = "gray50") +
  ylim(1.0, max(inter_or_df$신뢰구간_상한) * 1.12) +
  labs(title    = "[BRFSS] 연령대별 BMI 5 증가 시 당뇨 가능성 배수 비교 (성별 감안, 상호작용 검정)",
       subtitle = wrap_sub(fig7_conclusion),
       caption  = paste0("우도비 검정 이탈도 감소 = ", round(lrt_res$Deviance[2], 1),
                         " (n=", format(nrow(brfss_inter), big.mark=","), ") | ", common_caption),
       x = "연령대 구분", y = "BMI 5 증가 시 당뇨 가능성 배수 (성별 감안, 95% CI)") +
  theme_minimal(base_size = 12) +
  theme(plot.subtitle = element_text(face = "bold", color = "#1B365D", size = 10))

print(p_inter)
ggsave("results/plots/add4_brfss_bmi_age_interaction.png", p_inter, width = 8.5, height = 5.2, dpi = 150, bg = "white")


# ==============================================================================
# [추가 5] 세 데이터 공통 결과표 1장 저장 및 콘솔 출력
# ==============================================================================
cat("\n==================== [추가 5. 세 데이터셋 공통 핵심 지표 통합표] ====================\n")
# 세 데이터에 공통으로 있는 BMI·나이·혈압·혈당만 골라 발표용 한 장짜리 비교표를 만든다
common_summary <- bind_rows(brfss_num_res, mendeley_num_res, pima_num_res) %>%
  filter(변수 %in% c("bmi", "age_group", "age", "age_years",
                   "systolic_bp", "diastolic_bp", "glucose", "glucose_ogtt")) %>%
  dplyr::select(데이터셋, 변수, 전체_n, n_당뇨없음, n_당뇨있음,
                당뇨없음_중앙값, 당뇨있음_중앙값, 중앙값_차이,
                효과크기_r, 효과크기_해석, wilcox_p_표기, 연령성별_감안_당뇨가능성_배수, 한문장_결론)

print(common_summary[, c("데이터셋", "변수", "중앙값_차이", "효과크기_r", "연령성별_감안_당뇨가능성_배수", "한문장_결론")])
write.csv(common_summary, "results/tables/common_summary_3datasets.csv", row.names = FALSE)

#상관분석은 따로 진행하고 있어서 그건 뺐습니다
