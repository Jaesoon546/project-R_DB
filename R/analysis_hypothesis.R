# ==============================================================================
# [4단계] 당뇨병 데이터셋(BRFSS, Mendeley, Pima) 가설검정 및 보정 오즈비 분석
# ==============================================================================
# ==============================================================================
# [함수 1] 연속형 / 순서형 변수 가설검정 함수
#   - 수행 내용: 정규성(Shapiro-Wilk)·등분산성(F-test) 검정, 비모수(Wilcoxon) 및
#                모수(t-test) 검정, 효과크기(r), 연령·성별 보정 오즈비(OR), BH 다중검정 보정
# ==============================================================================
analyze_numeric_practical <- function(df, num_vars, dataset_name, control_vars = NULL) {
  
  res_list <- lapply(num_vars, function(v) {
    
    # 1) 집단 분리 (당뇨 없음 0 vs 당뇨 있음 1)
    g0 <- as.numeric(df[[v]][df$diabetes == 0 & !is.na(df$diabetes) & !is.na(df[[v]])])
    g1 <- as.numeric(df[[v]][df$diabetes == 1 & !is.na(df$diabetes) & !is.na(df[[v]])])
    
    n0 <- length(g0)
    n1 <- length(g1)
    N  <- n0 + n1
    
    #   결과적으로 23개 수치 변수 모두(BRFSS 7 + DiaBD 8 + Pima 8) 'Wilcoxon'이 선택됐습니다. 이상한 것이 아니라 표본이 크면 생기는 정상적인 현상입니다.
    #   이유: Shapiro 검정은 n이 크면 아주 작은 치우침도 'p < 0.05(정규 아님)'로 잡아냅니다. BRFSS는 5,000개를 뽑아도 마찬가지입니다.
    #   보완 방향: 발표에서 "정규성 검정 결과 비모수 검정 선택"이라고만 하지 말고, 그림 하나로 근거를 보여 주면 설득력이 올라갑니다.
    #   예시: (Pima 혈당, 당뇨군)
    #     g1 <- pima$glucose_ogtt[pima$diabetes == 1 & !is.na(pima$glucose_ogtt)]
    #     qqnorm(g1, main = "Pima 당뇨군 혈당 Q-Q plot"); qqline(g1, col = "red")   # 점이 빨간 선을 벗어날수록 정규분포가 아님
    #   표본이 수백 명 이상이면 평균 비교(t-test)도 중심극한정리 덕분에 쓸 만합니다. 지금처럼 두 검정을 함께 보고하는 방식이 좋습니다.
    # 2) 정규성 검정(Shapiro-Wilk) 및 등분산성 검정(var.test)
    set.seed(123)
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
    
    # 3) 단변량 가설검정(Wilcoxon & t-test) 및 효과크기(r) 산출
    w_res <- wilcox.test(g1, g0, exact = FALSE)
    t_res <- t.test(g1, g0, var.equal = is_equal_var)
    
    # [보완 1] 효과크기 r 계산 두 가지
    #   (1) 동점(tie) 보정: gen_hlth(1~5), ment_hlth(0일이 대부분)처럼 같은 값이 많은 변수는 sd_U에 동점 보정을 넣어야 정확합니다.
    #       실제 차이: gen_hlth 0.282 → 0.294, ment_hlth 0.034 → 0.042 (해석 등급은 그대로라 큰 문제는 아님)
    #   (2) 방향: abs()로 부호가 사라져서 "당뇨군이 더 높은지 낮은지"를 r만 보고는 알 수 없습니다(education·income은 당뇨군이 더 낮음).
    #       부호가 있는 '순위이연 상관(rank-biserial)'을 같이 넣으면 방향과 크기를 한 번에 보여 줄 수 있습니다.
    #   고치는 곳 (실행 확인함):
    #     ① 바로 아래 sd_U <- ... 한 줄을 다음 두 줄로 바꾸기
    #          ties <- as.numeric(table(c(g0, g1)))                                          # 값별 개수
    #          sd_U <- sqrt(as.numeric(n0) * n1 / 12 * ((N + 1) - sum(ties^3 - ties) / (N * (N - 1))))   # 동점 보정
    #     ② eff_r 줄 아래에 한 줄 추가
    #          r_rb <- 2 * U_val / (as.numeric(n0) * n1) - 1                                 # +면 당뇨군이 높음, −면 낮음 (−1~1)
    #     ③ '5) 결과 요약' data.frame의 효과크기_r 아래에 한 줄 추가
    #          방향_r_rb = round(r_rb, 3),
    #   결과: BRFSS bmi 0.38, gen_hlth 0.47 (당뇨군이 더 높음) / education −0.19, income −0.27 (당뇨군이 더 낮음)
    U_val <- as.numeric(w_res$statistic)
    mu_U  <- (as.numeric(n0) * as.numeric(n1)) / 2
    sd_U  <- sqrt((as.numeric(n0) * as.numeric(n1) * (N + 1)) / 12)
    z_val <- (U_val - mu_U) / sd_U
    eff_r <- abs(z_val) / sqrt(N)
    
    
    # [보완 2] ★ 오즈비(OR)를 '알아듣기 쉬운 단위'로 바꾸기 (가장 중요)
    #
    #   ■ OR이 뭐였더라?
    #     OR = "이 값이 조금 커질 때 당뇨일 가능성(오즈)이 몇 배가 되는가"
    #       - OR = 1   → 상관없음
    #       - OR = 1.5 → 1.5배로 늘어남
    #       - OR = 0.7 → 0.7배로 줄어듦
    #
    #   ■ 지금 무엇이 문제인가?
    #     glm은 항상 '그 변수의 숫자가 1 커질 때'를 기준으로 OR을 계산합니다. 그런데 '1'의 크기가 변수마다 너무 다릅니다.
    #       - 키(m 단위)   : 1 커진다 = 키가 1m(100cm) 커진다 → OR 9.26  ... 현실에 없는 비교
    #       - 혈당(mg/dL)  : 1 커진다 = 혈당이 1 오른다      → OR 1.04  ... 너무 작은 변화라 1과 구분이 안 됨
    #       - BRFSS BMI    : 1 커진다 = BMI 1 증가           → "1.1 (1.1~1.1)" ... 소수 둘째 자리 반올림 때문에 구간까지 똑같아 보임
    #     비유: 몸무게 효과를 "1g 늘 때마다"로 말하면 너무 작고, "100kg 늘 때마다"로 말하면 말이 안 되는 것과 같습니다.
    #
    #   ■ 해결 방법: 변수를 '의미 있는 단위'로 나눈 뒤 glm에 넣기
    #     예) BMI를 5로 나눠서 넣으면 → 'BMI가 5 오를 때'의 OR이 나옵니다. 키를 0.1로 나누면 → '10cm 클 때'의 OR.
    #     계산 원리는 똑같고 '자'의 눈금만 바꾸는 것이라 p값은 변하지 않습니다.
    #
    #   ■ 코드 수정은 3곳만 하면 됩니다 (실제로 바꿔서 실행 확인함)
    #     ① 파일 맨 위([함수 1] 정의보다 위)에 '변수별 단위표'를 한 번 만듭니다.
    #          or_units <- c(bmi = 5, weight = 5, height = 0.1,                    # BMI 5, 체중 5kg, 키 10cm
    #                        systolic_bp = 10, diastolic_bp = 10, pulse_rate = 10, # 혈압·맥박 10씩
    #                        glucose = 1, glucose_ogtt = 10, insulin_2h = 50,     # DiaBD 혈당 1 mmol/L, Pima 혈당 10, 인슐린 50
    #                        skin_thickness = 10, diabetes_pedigree = 0.5)        # 표에 없는 변수는 자동으로 1(그대로)
    #     ② 이 함수의 lapply(num_vars, function(v) { 바로 아랫줄에 추가:
    #          unit <- if (v %in% names(or_units)) or_units[[v]] else 1           # 이 변수의 단위 찾기
    #     ③ 바로 아래 if 블록 안의 한 줄을 바꿉니다.
    #          바꾸기 전: sub_df[[v]] <- as.numeric(sub_df[[v]])
    #          바꾼 후  : sub_df[[v]] <- as.numeric(sub_df[[v]]) / unit           # 단위로 나누기
    #     (선택) 결과표에 어떤 단위인지 보이게 '5) 결과 요약' data.frame에 한 줄 추가:
    #          OR_단위 = unit,
    #
    #   ■ 바꾸기 전 → 바꾼 후 (연령·성별 보정 OR, 실제 실행 결과)
    #       BRFSS BMI           1.1 (1.1~1.1)      → BMI 5당      1.61 (1.59~1.62)
    #       DiaBD 키            9.26 (1.68~50.91)  → 10cm당       1.25 (1.05~1.48)
    #       DiaBD 수축기혈압    1.02 (1.02~1.03)   → 10 mmHg당    1.25 (1.19~1.32)
    #       Pima 혈당           1.04 (1.03~1.05)   → 10 mg/dL당   1.47 (1.37~1.57)
    #       Pima 인슐린         1.01 (1~1.01)      → 50 μU/mL당   1.28 (1.15~1.43)
    #       Pima 당뇨가족력점수 2.93 (1.84~4.66)   → 0.5점당      1.71 (1.36~2.16)
    #     발표 문장 예: "나이와 성별이 같다면, BMI가 5 높을 때 당뇨 오즈가 약 1.6배" (BRFSS)
    #
    #   ■ 알아 두면 좋은 점
    #     - gen_hlth·education·income처럼 1, 2, 3… 단계로 된 변수는 지금처럼 1(한 단계)이 자연스러워서 단위표에 넣지 않았습니다.
    #       표 아래에 "순서형 변수는 한 단계 올라갈 때의 OR"이라고 적어 주세요.
    #     - 단위를 정한 이유(예: BMI 5 = 비만 단계 한 칸 정도)를 발표 표 각주에 한 줄 남기면 질문에 대비할 수 있습니다.
    if (!is.null(control_vars) && !(v %in% control_vars)) {
      use_cols    <- unique(c("diabetes", v, control_vars))
      sub_df      <- na.omit(df[, use_cols])
      sub_df[[v]] <- as.numeric(sub_df[[v]])
      
      fit      <- glm(diabetes ~ ., data = sub_df, family = binomial)
      coef_tbl <- summary(fit)$coefficients
      est      <- coef_tbl[v, "Estimate"]
      se       <- coef_tbl[v, "Std. Error"]
      adj_p    <- coef_tbl[v, "Pr(>|z|)"]
      
      adj_or     <- round(exp(est), 2)
      adj_or_low <- round(exp(est - 1.96 * se), 2)
      adj_or_hi  <- round(exp(est + 1.96 * se), 2)
      adj_or_str <- paste0(adj_or, " (", adj_or_low, "~", adj_or_hi, ")")
    } else {
      adj_or_str <- "-"
      adj_p      <- NA
    }
    
    # 5) 변수별 결과 요약 행 반환
    data.frame(
      데이터셋          = dataset_name,
      변수              = v,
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
      연령성별_보정OR   = adj_or_str,
      보정_p            = adj_p,
      stringsAsFactors  = FALSE
    )
  })
  
  # [보완 3] p값 보정을 열마다 통일하세요.
  #   지금: wilcox_p → BH 보정 / ttest_p → 원래 p / 보정_p(OR) → 원래 p. 그런데 열 이름에는 BH 여부가 안 보입니다.
  #   이유: 발표 표에 서로 다른 기준의 p가 섞이면 "왜 이건 유의하고 저건 아니냐"는 질문에 답하기 어렵습니다.
  #   예시:
  #     out_df$ttest_p_BH <- p.adjust(out_df$ttest_p, method = "BH")
  #     out_df$보정_p_BH  <- p.adjust(out_df$보정_p,  method = "BH")     # NA는 자동으로 제외됨
  #     # 표기 열 이름도 wilcox_p_BH_표기처럼 'BH'를 넣으면 헷갈리지 않습니다.
  # 6) 결과 병합 및 다중검정 보정(BH)
  out_df <- bind_rows(res_list)
  
  out_df$wilcox_p_BH   <- p.adjust(out_df$wilcox_p, method = "BH")
  out_df$wilcox_p_표기 <- ifelse(out_df$wilcox_p_BH < 0.001, "< 0.001", as.character(round(out_df$wilcox_p_BH, 4)))
  out_df$ttest_p_표기  <- ifelse(out_df$ttest_p < 0.001, "< 0.001", as.character(round(out_df$ttest_p, 4)))
  out_df$보정_p_표기   <- ifelse(is.na(out_df$보정_p), "-",
                             ifelse(out_df$보정_p < 0.001, "< 0.001", as.character(round(out_df$보정_p, 4))))
  
  return(out_df)
}


# ==============================================================================
# [함수 2] 범주형 / 이진 변수 가설검정 함수
#   - 수행 내용: 교차표 기반 카이제곱/피셔 정확검정 자동 선택, 유병률 차이(pp),
#                단변량 오즈비(Crude OR), 연령·성별 보정 오즈비(Adjusted OR), BH 보정
# ==============================================================================
analyze_binary_practical <- function(df, bin_vars, dataset_name, control_vars = NULL) {
  
  res_list <- lapply(bin_vars, function(v) {
    
    # 1) 교차표 및 집단별 당뇨 유병률(%) 계산
    cross_tbl <- table(df[[v]], df$diabetes)
    
    n0    <- sum(df[[v]] == 0, na.rm = TRUE)
    n1    <- sum(df[[v]] == 1, na.rm = TRUE)
    rate0 <- mean(df$diabetes[df[[v]] == 0], na.rm = TRUE) * 100
    rate1 <- mean(df$diabetes[df[[v]] == 1], na.rm = TRUE) * 100
    
    # 2) 기대빈도 기준 검정법 선택 (5 미만 셀 존재 시 Fisher's exact test)
    exp_tbl <- suppressWarnings(chisq.test(cross_tbl)$expected)
    
    if (any(exp_tbl < 5)) {
      test_res    <- fisher.test(cross_tbl)
      test_method <- "fisher.test"
    } else {
      test_res    <- chisq.test(cross_tbl)
      test_method <- "chisq.test"
    }
    
    # 3) 단변량 오즈비(Crude OR) 산출
    sub_crude    <- na.omit(df[, c("diabetes", v)])
    fit_crude    <- glm(diabetes ~ ., data = sub_crude, family = binomial)
    crude_tbl    <- summary(fit_crude)$coefficients
    c_est        <- crude_tbl[v, "Estimate"]
    c_se         <- crude_tbl[v, "Std. Error"]
    crude_or_str <- paste0(round(exp(c_est), 2), " (",
                           round(exp(c_est - 1.96 * c_se), 2), "~",
                           round(exp(c_est + 1.96 * c_se), 2), ")")
    
    # 4) 연령·성별 보정 오즈비(Adjusted OR) 산출
    if (!is.null(control_vars) && !(v %in% control_vars)) {
      use_cols   <- unique(c("diabetes", v, control_vars))
      sub_adj    <- na.omit(df[, use_cols])
      fit_adj    <- glm(diabetes ~ ., data = sub_adj, family = binomial)
      adj_tbl    <- summary(fit_adj)$coefficients
      a_est      <- adj_tbl[v, "Estimate"]
      a_se       <- adj_tbl[v, "Std. Error"]
      adj_p      <- adj_tbl[v, "Pr(>|z|)"]
      adj_or_str <- paste0(round(exp(a_est), 2), " (",
                           round(exp(a_est - 1.96 * a_se), 2), "~",
                           round(exp(a_est + 1.96 * a_se), 2), ")")
    } else {
      adj_or_str <- "-"
      adj_p      <- NA
    }
    
    # 5) 변수별 결과 요약 행 반환
    data.frame(
      데이터셋             = dataset_name,
      변수                 = v,
      n_미해당0            = n0,
      n_해당1              = n1,
      미해당0_당뇨비율_pct = round(rate0, 2),
      해당1_당뇨비율_pct   = round(rate1, 2),
      비율차이_pp          = round(rate1 - rate0, 2),
      적용_검정            = test_method,
      단변량_p             = test_res$p.value,
      단변량_OR            = crude_or_str,
      연령성별_보정OR      = adj_or_str,
      보정_p               = adj_p,
      stringsAsFactors     = FALSE
    )
  })
  
  # 6) 결과 병합 및 다중검정 보정(BH)
  out_df <- bind_rows(res_list)
  
  out_df$단변량_p_BH   <- p.adjust(out_df$단변량_p, method = "BH")
  out_df$단변량_p_표기 <- ifelse(out_df$단변량_p_BH < 0.001, "< 0.001", as.character(round(out_df$단변량_p_BH, 4)))
  out_df$보정_p_표기   <- ifelse(is.na(out_df$보정_p), "-",
                             ifelse(out_df$보정_p < 0.001, "< 0.001", as.character(round(out_df$보정_p, 4))))
  
  return(out_df)
}


# ==============================================================================
# [실행 및 저장] 데이터셋별 검정 수행 및 CSV 내보내기
# ==============================================================================


# 1. BRFSS (연령대 age_group, 성별 sex 통제)
num_vars_brfss <- c("bmi", "gen_hlth", "ment_hlth", "phys_hlth", "age_group", "education", "income")
bin_vars_brfss <- c("sex", "high_bp", "high_chol", "diff_walk", "heart_disease_or_attack",
                    "phys_activity", "fruits", "veggies", "hvy_alcohol_consump")

brfss_num_res <- analyze_numeric_practical(brfss, num_vars_brfss, "BRFSS", control_vars = c("age_group", "sex"))
brfss_bin_res <- analyze_binary_practical(brfss, bin_vars_brfss, "BRFSS", control_vars = c("age_group", "sex"))

write.csv(brfss_num_res, "results/tables/brfss_practical_numeric.csv", row.names = FALSE)
write.csv(brfss_bin_res, "results/tables/brfss_practical_binary.csv", row.names = FALSE)


# 2. Mendeley (비현실적 극단값 임시 NA 처리 후 age, sex 통제)
mendeley_clean <- mendeley
mendeley_clean$height[mendeley_clean$height < 1.2]        <- NA
mendeley_clean$weight[mendeley_clean$weight < 25]         <- NA
mendeley_clean$pulse_rate[mendeley_clean$pulse_rate < 30] <- NA

num_vars_mendeley <- c("age", "pulse_rate", "systolic_bp", "diastolic_bp", "glucose", "height", "weight", "bmi")
bin_vars_mendeley <- c("sex", "hypertensive", "cardiovascular_disease", "stroke",
                       "family_diabetes", "family_hypertension")

mendeley_num_res <- analyze_numeric_practical(mendeley_clean, num_vars_mendeley, "Mendeley", control_vars = c("age", "sex"))
mendeley_bin_res <- analyze_binary_practical(mendeley_clean, bin_vars_mendeley, "Mendeley", control_vars = c("age", "sex"))

write.csv(mendeley_num_res, "results/tables/mendeley_practical_numeric.csv", row.names = FALSE)
write.csv(mendeley_bin_res, "results/tables/mendeley_practical_binary.csv", row.names = FALSE)


# 3. Pima (여성 단일 코호트이므로 연령 age_years만 통제)
num_vars_pima <- c("pregnancies", "glucose_ogtt", "diastolic_bp", "skin_thickness",
                   "insulin_2h", "bmi", "diabetes_pedigree", "age_years")

pima_num_res <- analyze_numeric_practical(pima, num_vars_pima, "Pima", control_vars = c("age_years"))

write.csv(pima_num_res, "results/tables/pima_practical_numeric.csv", row.names = FALSE)


# ==============================================================================
# [결과 요약 출력] 핵심 지표 콘솔 확인
# ==============================================================================
print(brfss_bin_res[, c("변수", "비율차이_pp", "단변량_p_표기", "단변량_OR", "연령성별_보정OR", "보정_p_표기")])
print(mendeley_bin_res[, c("변수", "비율차이_pp", "적용_검정", "단변량_p_표기", "단변량_OR", "연령성별_보정OR", "보정_p_표기")])
print(pima_num_res[, c("변수", "중앙값_차이", "wilcox_p_표기", "효과크기_r", "효과크기_해석", "연령성별_보정OR")])

# ==============================================================================
# [가설검정 시각화] BRFSS -> Mendeley -> Pima 순서로 핵심 가설검정 결과 시각화
# ==============================================================================
# ------------------------------------------------------------------------------
# 1. [BRFSS] 고혈압(high_bp) 여부에 따른 당뇨 유병률(%) 막대그래프
# ------------------------------------------------------------------------------
# [보완] 막대그래프에 n과 95% 신뢰구간 오차막대를 추가하면 '표본이 충분히 크다'는 것까지 보여 줄 수 있습니다.
#   BRFSS는 거의 모든 검정이 p < 0.001이라 p값보다 OR·비율차이를 중심으로 설명하는 것이 좋습니다(지금 라벨에 OR을 넣은 점 좋습니다).
#   예시: summarise 부분을 아래처럼 바꾸고 geom_errorbar 추가
#     summarise(n = n(), x = sum(diabetes), 당뇨유병률 = x / n * 100, .groups = "drop") %>%
#     mutate(se = sqrt(당뇨유병률 * (100 - 당뇨유병률) / n), low = 당뇨유병률 - 1.96 * se, high = 당뇨유병률 + 1.96 * se)
#     # ggplot에: geom_errorbar(aes(ymin = low, ymax = high), width = 0.12)
#     # n이 큰 BRFSS는 이 간단한 구간으로 충분합니다(작은 집단은 기술통계 파일의 Wilson 방식).
brfss_bp_summary <- brfss %>%
  filter(!is.na(diabetes) & !is.na(high_bp)) %>%
  group_by(high_bp) %>%
  summarise(당뇨유병률 = mean(diabetes) * 100, .groups = "drop") %>%
  mutate(고혈압여부 = factor(high_bp, levels = c(0, 1), labels = c("정상 혈압 (0)", "고혈압 (1)")))

brfss_bp_row <- brfss_bin_res[brfss_bin_res$변수 == "high_bp", ]
brfss_bp_lbl <- paste0("Chi-square p ", brfss_bp_row$단변량_p_표기,
                       " (연령·성별 보정 OR = ", brfss_bp_row$연령성별_보정OR, ")")

p1_brfss <- ggplot(brfss_bp_summary, aes(x = 고혈압여부, y = 당뇨유병률, fill = 고혈압여부)) +
  geom_col(width = 0.45) +
  geom_text(aes(label = paste0(round(당뇨유병률, 1), "%")), vjust = -0.5, fontface = "bold", size = 4.5) +
  annotate("text", x = 1.5, y = max(brfss_bp_summary$당뇨유병률) * 1.18,
           label = brfss_bp_lbl, fontface = "bold", size = 4) +
  ylim(0, max(brfss_bp_summary$당뇨유병률) * 1.3) +
  scale_fill_manual(values = c("#76B7B2", "#F28E2B")) +
  labs(title = "[1. BRFSS] 고혈압 여부에 따른 당뇨 유병률(%) 차이",
       x = "", y = "당뇨 유병률 (%)") +
  theme_minimal(base_size = 13) +
  theme(legend.position = "none")

print(p1_brfss)
ggsave("results/plots/1_brfss_highbp_barplot.png", p1_brfss, width = 7, height = 5, dpi = 150)


# ------------------------------------------------------------------------------
# 2-1. [Mendeley] 혈당(glucose) 분포 비교 Boxplot + 평균점
# ------------------------------------------------------------------------------
# [보완] y축에 단위가 없습니다. DiaBD 혈당은 mmol/L입니다 → y = "무작위 혈당 (mmol/L)"
#   효과크기 r = 0.187(작음)인데 그림에서는 차이가 커 보입니다. 당뇨군이 6.5%(342명)로 적어 평균 순위 차이가 희석되기 때문입니다.
#   함께 보면 좋은 숫자: 보정 OR 1.25 (1 mmol/L당), SMD 0.87(큼, 기술통계 파일 제안 6). 지표마다 보는 관점이 다르다고 한 줄 설명하세요.
mendeley_glu_df <- mendeley_clean %>%
  filter(!is.na(diabetes) & !is.na(glucose)) %>%
  mutate(당뇨여부 = factor(diabetes, levels = c(0, 1), labels = c("정상 (0)", "당뇨 (1)")))

mendeley_glu_row <- mendeley_num_res[mendeley_num_res$변수 == "glucose", ]
mendeley_glu_lbl <- paste0("Wilcoxon p ", mendeley_glu_row$wilcox_p_표기,
                           " (효과크기 r = ", mendeley_glu_row$효과크기_r, ", ", mendeley_glu_row$효과크기_해석, ")")

p2_mendeley_glu <- ggplot(mendeley_glu_df, aes(x = 당뇨여부, y = glucose, fill = 당뇨여부)) +
  geom_boxplot(width = 0.45, alpha = 0.8, outlier.alpha = 0.4) +
  stat_summary(fun = mean, geom = "point", shape = 23, size = 3.5, fill = "white") +
  annotate("text", x = 1.5, y = max(mendeley_glu_df$glucose) * 1.06,
           label = mendeley_glu_lbl, fontface = "bold", size = 4) +
  scale_fill_manual(values = c("#4E79A7", "#E15759")) +
  labs(title = "[2-1. Mendeley] 당뇨 여부에 따른 혈당(glucose) 분포 비교",
       subtitle = "상자 안 가로선 = 중앙값(Median), 흰색 다이아몬드 = 평균(Mean)",
       x = "", y = "혈당 수치") +
  theme_minimal(base_size = 13) +
  theme(legend.position = "none")

print(p2_mendeley_glu)
ggsave("results/plots/2_1_mendeley_glucose_boxplot.png", p2_mendeley_glu, width = 7, height = 5, dpi = 150)


# ------------------------------------------------------------------------------
# 2-2. [Mendeley] 당뇨 가족력(family_diabetes) 여부에 따른 당뇨 유병률(%) 막대그래프
# ------------------------------------------------------------------------------
# [보완] 이 그림은 '유의하지 않은 결과'(p = 0.19, 보정 OR 0.72, 0.32~1.67)이고 가족력 있음은 169명뿐입니다.
#   방향: 발표 핵심 그림 3장 중 하나로 쓰기에는 약합니다. 둘 중 하나를 권합니다.
#     (1) DiaBD 대표 그림을 고혈압(OR 12.77)으로 바꾸고, 가족력은 '예상과 달리 차이 없음'으로 한 줄 언급
#     (2) 이 그림을 유지한다면 n과 95% 신뢰구간 오차막대를 꼭 넣어 '차이가 불확실함'이 보이게 하기
#   그리고 코드북에서 family_diabetes의 0/1 의미를 한 번 더 확인해 주세요(상식과 반대 방향).
mendeley_fam_summary <- mendeley_clean %>%
  filter(!is.na(diabetes) & !is.na(family_diabetes)) %>%
  group_by(family_diabetes) %>%
  summarise(당뇨유병률 = mean(diabetes) * 100, .groups = "drop") %>%
  mutate(가족력여부 = factor(family_diabetes, levels = c(0, 1), labels = c("가족력 없음 (0)", "가족력 있음 (1)")))

mendeley_fam_row <- mendeley_bin_res[mendeley_bin_res$변수 == "family_diabetes", ]
mendeley_fam_lbl <- paste0(mendeley_fam_row$적용_검정, " p ", mendeley_fam_row$단변량_p_표기,
                           " (연령·성별 보정 OR = ", mendeley_fam_row$연령성별_보정OR, ")")

p2_mendeley_fam <- ggplot(mendeley_fam_summary, aes(x = 가족력여부, y = 당뇨유병률, fill = 가족력여부)) +
  geom_col(width = 0.45) +
  geom_text(aes(label = paste0(round(당뇨유병률, 1), "%")), vjust = -0.5, fontface = "bold", size = 4.5) +
  annotate("text", x = 1.5, y = max(mendeley_fam_summary$당뇨유병률) * 1.18,
           label = mendeley_fam_lbl, fontface = "bold", size = 4) +
  ylim(0, max(mendeley_fam_summary$당뇨유병률) * 1.3) +
  scale_fill_manual(values = c("#76B7B2", "#F28E2B")) +
  labs(title = "[2-2. Mendeley] 당뇨 가족력 여부에 따른 당뇨 유병률(%) 차이",
       x = "", y = "당뇨 유병률 (%)") +
  theme_minimal(base_size = 13) +
  theme(legend.position = "none")

print(p2_mendeley_fam)
ggsave("results/plots/2_2_mendeley_family_barplot.png", p2_mendeley_fam, width = 7, height = 5, dpi = 150)


# ------------------------------------------------------------------------------
# 3. [Pima] 경구포도당(glucose_ogtt) 분포 비교 Boxplot + 평균점
# ------------------------------------------------------------------------------
# [보완] Pima 혈당 단위는 원자료에 적혀 있지 않습니다. y축을 "혈당 수치 (mg/dL 추정)"로 바꾸세요(기술통계 파일과 같은 표기).
#   효과크기 r = 0.483은 '큼' 기준(0.5)에 거의 닿은 값이라, 세 데이터 중 가장 강한 단일 지표라는 점을 강조하기 좋습니다.
pima_plot_df <- pima %>%
  filter(!is.na(diabetes) & !is.na(glucose_ogtt)) %>%
  mutate(당뇨여부 = factor(diabetes, levels = c(0, 1), labels = c("정상 (0)", "당뇨 (1)")))

pima_glu_row <- pima_num_res[pima_num_res$변수 == "glucose_ogtt", ]
pima_glu_lbl <- paste0("Wilcoxon p ", pima_glu_row$wilcox_p_표기,
                       " (효과크기 r = ", pima_glu_row$효과크기_r, ", ", pima_glu_row$효과크기_해석, ")")

p3_pima <- ggplot(pima_plot_df, aes(x = 당뇨여부, y = glucose_ogtt, fill = 당뇨여부)) +
  geom_boxplot(width = 0.45, alpha = 0.8, outlier.alpha = 0.4) +
  stat_summary(fun = mean, geom = "point", shape = 23, size = 3.5, fill = "white") +
  annotate("text", x = 1.5, y = max(pima_plot_df$glucose_ogtt) * 1.06,
           label = pima_glu_lbl, fontface = "bold", size = 4) +
  scale_fill_manual(values = c("#4E79A7", "#E15759")) +
  labs(title = "[3. Pima] 당뇨 여부에 따른 경구포도당(glucose_ogtt) 분포 비교",
       subtitle = "상자 안 가로선 = 중앙값(Median), 흰색 다이아몬드 = 평균(Mean)",
       x = "", y = "혈당 수치 (mg/dL)") +
  theme_minimal(base_size = 13) +
  theme(legend.position = "none")

print(p3_pima)
ggsave("results/plots/3_pima_glucose_boxplot.png", p3_pima, width = 7, height = 5, dpi = 150)

# ==============================================================================
# [추가 작업] 하면 좋은 분석·시각화 (12/6 작성, 예시 코드는 이 파일의 객체로 실제 실행 확인)
# ==============================================================================
# ------------------------------------------------------------------------------
# [추가 1] ★ 세 집단 이상 비교: 분산분석(aov) → 사후검정(TukeyHSD) / 비모수(kruskal) — 수업 필수 범위
# ------------------------------------------------------------------------------
#   왜 필요한가: 지금 파일은 '두 집단'(당뇨 0 vs 1) 비교만 있습니다. 수업의 aov·TukeyHSD·bartlett·kruskal이 빠져 있습니다.
#   주제 예: "주관적 건강(gen_hlth 1~5단계)에 따라 BMI가 다른가?" (BRFSS)
#   결과(실행 확인): 평균 BMI 1단계 25.7 → 2단계 27.6 → 3단계 29.5 → 4단계 30.6 → 5단계 30.5
#     - aov F = 4,050, p < 0.001 / 효과크기 η²(에타제곱) = 0.061 (전체 차이의 6%를 건강단계가 설명)
#     - bartlett p < 0.001 (등분산 아님) → kruskal.test도 p < 0.001로 같은 결론
#     - TukeyHSD: 10쌍 중 9쌍 유의, '4단계 vs 5단계'만 차이 없음(p = 0.70) → "건강이 나쁠수록 BMI가 높아지다가 4단계 이후 멈춤"
#   예시:
#     a <- aov(bmi ~ factor(gen_hlth), data = brfss)              # factor(): 숫자 1~5를 '집단'으로 취급
#     summary(a)                                                 # F값, p값
#     s <- summary(a)[[1]]; s[1, "Sum Sq"] / sum(s[, "Sum Sq"])   # η² = 집단 간 제곱합 / 전체 제곱합
#     bartlett.test(bmi ~ factor(gen_hlth), data = brfss)         # 등분산 검정
#     kruskal.test(bmi ~ factor(gen_hlth), data = brfss)          # 비모수 버전
#     tk <- TukeyHSD(a); round(tk[[1]], 3)                       # 모든 쌍 비교 (p adj 열 확인)
#
# ------------------------------------------------------------------------------
# [추가 2] 추세 검정: 나이가 많을수록 당뇨 비율이 '꾸준히' 높아지는가
# ------------------------------------------------------------------------------
#   왜 좋은가: 연령 13구간을 chisq.test로 하면 "어딘가 다르다"만 알 수 있습니다. 추세 검정은 "순서대로 증가한다"를 직접 검정합니다.
#   결과: χ² = 8,224.8 (자유도 1), p < 0.001
#   예시:
#     tb <- brfss %>% group_by(age_group) %>% summarise(x = sum(diabetes), n = n())
#     prop.trend.test(tb$x, tb$n)                                # x: 구간별 당뇨 수, n: 구간별 인원
#
# ------------------------------------------------------------------------------
# [추가 3] 상관분석(cor.test) — 변수끼리 정보가 겹치는지 확인
# ------------------------------------------------------------------------------
#   왜 좋은가: 두 변수가 강하게 상관되면 모델에 같이 넣었을 때 OR이 불안정해집니다(다중공선성). 모델링 담당에게 바로 넘길 정보입니다.
#   결과(Spearman): Pima 혈당–인슐린 ρ = 0.66, DiaBD 수축기–이완기 혈압 ρ = 0.73 → 두 혈압을 한 모델에 같이 넣을 때 주의
#   예시:
#     cor.test(pima$glucose_ogtt, pima$insulin_2h, method = "spearman", exact = FALSE)   # 동점이 많아 exact = FALSE

# ------------------------------------------------------------------------------
# [추가 4] 상호작용 검정: BMI의 효과가 나이에 따라 다른가 (BRFSS)
# ------------------------------------------------------------------------------
#   왜 좋은가: 기술통계 팀원의 '연령×BMI 히트맵'을 통계적으로 확인하는 짝입니다.
#   결과: 우도비검정 이탈도 감소 450.7, p < 0.001 → 상호작용 있음
#         연령대별 BMI 5당 OR: 18-44세 1.43 / 45-64세 1.58 / 65세 이상 1.66 (나이가 많을수록 BMI 효과가 큼)
#   예시:
#     m1 <- glm(diabetes ~ bmi + age_group + sex, data = brfss, family = binomial)
#     m2 <- glm(diabetes ~ bmi * age_group + sex, data = brfss, family = binomial)   # * = 각 효과 + 상호작용
#     anova(m1, m2, test = "Chisq")                                                  # p < 0.05면 상호작용 있음
#
# ------------------------------------------------------------------------------
# [추가 5] 세 데이터 공통 결과표 1장 (발표용)
# ------------------------------------------------------------------------------
#   왜 좋은가: 지금은 데이터별로 CSV가 따로 있습니다. 발표에는 "세 데이터에서 공통으로 확인된 요인"을 한 표로 보여 주는 게 강력합니다.
#   예시: BMI·나이·혈압처럼 공통 변수만 골라 한 표로
#     common <- bind_rows(brfss_num_res, mendeley_num_res, pima_num_res) %>%
#       filter(변수 %in% c("bmi", "age_group", "age", "age_years", "systolic_bp", "diastolic_bp", "glucose", "glucose_ogtt")) %>%
#       dplyr::select(데이터셋, 변수, n_당뇨없음, n_당뇨있음, 중앙값_차이, 효과크기_r, 효과크기_해석, wilcox_p_표기, 연령성별_보정OR)
#     write.csv(common, "results/tables/common_summary_3datasets.csv", row.names = FALSE)
#   ※ [보완 2]의 단위 변경 후 만들면 OR 열도 세 데이터끼리 비교가 됩니다(BMI 5당: BRFSS 1.61, Pima 1.71).
#
# ------------------------------------------------------------------------------
# [추가 6] 결과 해석 문장 정리
# ------------------------------------------------------------------------------
#   그림·표마다 한 문장 결론을 적어 두세요. 예:
#     - "고혈압이 있으면 연령·성별을 보정해도 당뇨 오즈가 4.1배 (BRFSS, n=249,049)"
#     - "세 데이터 모두 혈당이 가장 강한 단일 지표 (Pima r = 0.48, DiaBD 1 mmol/L당 OR 1.25)"
#     - "당뇨 가족력은 표본이 작아(169명) 통계적 차이 없음 (p = 0.19)"
#     - "뇌졸중은 다중검정 보정 후 유의하지 않음 (p = 0.036 → 0.073)"
#   공통 주의 문장: "단면 관찰 자료라 인과관계가 아닌 연관성"
#
# ------------------------------------------------------------------------------