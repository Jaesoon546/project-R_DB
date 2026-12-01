# 통계 분석 (통계 담당) — BRFSS 주 분석
# 저장소 루트에서: source("R/analysis.R")
# 분석 기준: docs/data_analysis.md 5절, 변수 코드: docs/codebook.md
# 결과 표·그림은 results/ 에 저장한다 (Git에 올라가지 않음).

source("config/db_connect.R")

brfss <- read_ready("brfss_ready")        # DB 대신 CSV: read_ready("brfss_ready", from = "csv")
stopifnot(nrow(brfss) == 249049L, ncol(brfss) == 24L)

# 검정·회귀에서 범주로 해석할 코드 열 (상관분석은 원래 숫자 brfss를 사용)
categorical <- c("high_bp", "high_chol", "chol_check", "smoker", "stroke",
                 "heart_disease_or_attack", "phys_activity", "fruits", "veggies",
                 "hvy_alcohol_consump", "any_healthcare", "no_doc_bc_cost", "diff_walk",
                 "sex", "age_group", "education", "income", "gen_hlth", "diabetes")
brfss_f <- brfss
brfss_f[categorical] <- lapply(brfss_f[categorical], factor)

dir.create("results", showWarnings = FALSE)

# TODO(통계 담당)
# 1. 기술통계: 당뇨 여부별 BMI 분포, 연령대·성별 교차표
# 2. 가설검정: t-검정(BMI ~ diabetes), 카이제곱(diabetes × 범주 변수, 기대빈도 확인)
# 3. 상관분석: 숫자 변수 간 상관 (is_duplicate, split 제외)
# 4. 시각화: ggplot2
