# ==============================================================================
# 통계 v3 — 상관분석·다중공선성 (통계 담당)
#   실행: 저장소 루트에서 Rscript R/analysis_correlation.R   (개인 CSV: READY_FROM=csv Rscript ...)
#         또는 RUN_ANALYSIS=1 Rscript main.R 로 v1 → v2 → v3 한 번에 실행
#   목적: ① 각 변수와 당뇨의 1:1 관계 크기(상관) ② 설명변수끼리 정보가 겹치는지(다중공선성)를 확인해
#         가설검정·모델링 결과를 해석할 근거를 만든다
# ==============================================================================
source("config/db_connect.R")

# 전처리데이터 불러오기
# read_ready()는 from을 생략하면 READY_FROM 환경변수(기본 db)를 따른다 (config/db_connect.R)
brfss <- read_ready("brfss_ready")  
mendeley<- read_ready("mendeley_ready")
pima <- read_ready("pima_ready")

# ==============================================================================
# [5단계] 세 데이터셋(BRFSS, Mendeley, Pima) 상관관계 분석 및 다중공선성 검증
#   - 주요 산출물:
#       1) results/tables/*.csv : 데이터셋별 상관계수 순위, VIF/GVIF, 고상관 쌍, 대조·요약표
#       2) results/plots/*.png  : 상관행렬/히트맵, 고상관 쌍, VIF 전·후, 공통 변수 비교, GVIF 그래프
#   - 각 데이터셋·단계 블록 실행 시 해당 단계의 그래프(Plots 창)와 표(콘솔)가 즉시 출력됨
# ==============================================================================
# 패키지는 source("install_packages.R") 한 번으로 설치·불러오기 (requirements.txt 기준). 아래는 개별 설치 예시
# 최초 1회 미설치 시 주석 해제 후 설치:
# install.packages(c("corrplot", "pheatmap", "car", "PerformanceAnalytics"))

library(dplyr)
library(ggplot2)
library(corrplot)
library(pheatmap)
library(car)
library(PerformanceAnalytics)

dir.create("results/tables", recursive = TRUE, showWarnings = FALSE)
dir.create("results/plots", recursive = TRUE, showWarnings = FALSE)

common_caption <- "※ 단면 관찰 자료로 인과관계가 아닌 통계적 연관성을 나타냄"


# ==============================================================================
# [함수] 데이터셋별 상관분석(Pearson/Spearman), VIF 계산 함수
#   - use_pairwise     : TRUE 시 쌍별 가용 표본(pairwise.complete.obs)으로 상관 계산
#   - vif_exclude_cols : VIF 계산 시 제외할 결측 다수 변수 벡터 지정
# ==============================================================================
analyze_correlation_class <- function(df, target_col, feature_cols, dataset_name,
                                      use_pairwise = FALSE, vif_exclude_cols = NULL) {
  
  use_cols <- unique(c(target_col, feature_cols))
  # 반환값: target_cor(당뇨와의 상관 순위표), vif_table(VIF 표), cor_spearman·cor_pearson(상관행렬, 소수 셋째 자리)
  # 상관용 표본과 VIF용 표본을 따로 둔다
  #   - 상관: 두 변수 모두 값이 있는 사람만 있으면 계산 가능 → use_pairwise = TRUE면 변수 쌍마다 가능한 인원을 모두 사용
  #   - VIF : glm에 모든 변수가 동시에 있어야 하므로 결측 행 제거(na.omit) 필요
  
  # 1. 결측 처리 방식에 따른 상관행렬 산출 (Pearson & Spearman)
  if (use_pairwise) {
    sub_cor <- df[, use_cols]
    for (col in use_cols) sub_cor[[col]] <- as.numeric(sub_cor[[col]])
    cor_pearson  <- cor(sub_cor, method = "pearson",  use = "pairwise.complete.obs")
    cor_spearman <- cor(sub_cor, method = "spearman", use = "pairwise.complete.obs")
  } else {
    sub_cor <- na.omit(df[, use_cols])
    for (col in use_cols) sub_cor[[col]] <- as.numeric(sub_cor[[col]])
    cor_pearson  <- cor(sub_cor, method = "pearson")
    cor_spearman <- cor(sub_cor, method = "spearman")
  }
  
  # 2. 종속변수(diabetes) 기준 상관계수 및 유의확률 순위표 생성
  #   Pearson(값 그대로의 직선 관계)과 Spearman(순위 기반, 극단값·치우침에 강함)을 함께 계산한다.
  #   두 값이 크게 다르면 극단값이나 치우친 분포가 있다는 신호 (예: DiaBD 혈당 Pearson 0.31 vs Spearman 0.19)
  #   당뇨(0/1)와의 상관은 사실상 점이연 상관이라, 이진 변수끼리의 상관은 크기가 작게 나오는 경향이 있다
  target_res_list <- lapply(feature_cols, function(v) {
    pair_sub <- na.omit(sub_cor[, c(target_col, v)])
    ct_p     <- cor.test(pair_sub[[target_col]], pair_sub[[v]], method = "pearson")
    ct_s     <- suppressWarnings(cor.test(pair_sub[[target_col]], pair_sub[[v]], method = "spearman"))
    
    data.frame(
      데이터셋         = dataset_name,
      변수             = v,
      분석_n           = nrow(pair_sub),
      Pearson_r        = round(as.numeric(ct_p$estimate), 4),
      Pearson_p_표기   = ifelse(ct_p$p.value < 0.001, "< 0.001", as.character(round(ct_p$p.value, 4))),
      Spearman_rho     = round(as.numeric(ct_s$estimate), 4),
      Spearman_p_표기  = ifelse(ct_s$p.value < 0.001, "< 0.001", as.character(round(ct_s$p.value, 4))),
      상관_방향        = ifelse(ct_s$estimate > 0, "양(+)의 상관", "음(-)의 상관"),
      stringsAsFactors = FALSE
    )
  })
  target_cor_df <- bind_rows(target_res_list) %>% arrange(desc(abs(Spearman_rho)))
  
  # 3. 다중공선성(VIF) 산출 (결측 다수 변수 제외 옵션 반영)
  #   VIF(분산팽창계수) = 1 / (1 − R²_j): 변수 j를 나머지 설명변수로 설명하는 정도.
  #   5 이상이면 주의, 10 이상이면 다른 변수와 정보가 거의 겹쳐 회귀계수가 불안정해진다
  vif_features <- setdiff(feature_cols, vif_exclude_cols)
  sub_vif      <- na.omit(df[, unique(c(target_col, vif_features))])
  for (col in colnames(sub_vif)) sub_vif[[col]] <- as.numeric(sub_vif[[col]])
  
  fit_glm  <- glm(diabetes ~ ., data = sub_vif, family = binomial)
  vif_vals <- car::vif(fit_glm)
  
  vif_df <- data.frame(
    데이터셋         = dataset_name,
    변수             = names(vif_vals),
    VIF_분석_n       = nrow(sub_vif),
    VIF              = round(as.numeric(vif_vals), 2),
    다중공선성_판정  = ifelse(vif_vals >= 10, "심각 (10 이상 - 제거 검토)",
                       ifelse(vif_vals >= 5, "주의 (5 이상)", "안정적 (5 미만)")),
    stringsAsFactors = FALSE
  ) %>% arrange(desc(VIF))
  
  return(list(
    target_cor   = target_cor_df,
    vif_table    = vif_df,
    cor_spearman = round(cor_spearman, 3),
    cor_pearson  = round(cor_pearson, 3)
  ))
}

# ==============================================================================
# [1단계] 데이터셋별 상관분석·VIF 산출 및 해당 단계에서 바로 시각화·표 확인
# ==============================================================================

# ------------------------------------------------------------------------------
# 1-1. BRFSS 상관분석 & 시각화 (corrplot -> pheatmap -> 결과 표 출력)
# ------------------------------------------------------------------------------
# BRFSS 설명변수 16개 (순서형은 여기서는 숫자 그대로 사용, factor로 넣은 경우는 [6단계] GVIF에서 확인)
vars_brfss <- c("bmi", "gen_hlth", "ment_hlth", "phys_hlth", "age_group", "education", "income",
                "sex", "high_bp", "high_chol", "diff_walk", "heart_disease_or_attack",
                "phys_activity", "fruits", "veggies", "hvy_alcohol_consump")

brfss_cor_res <- analyze_correlation_class(brfss, "diabetes", vars_brfss, "BRFSS")
write.csv(brfss_cor_res$target_cor, "results/tables/brfss_cor_target.csv", row.names = FALSE)
write.csv(brfss_cor_res$vif_table,  "results/tables/brfss_vif.csv", row.names = FALSE)

# BRFSS 상관행렬 & 히트맵 즉시 출력 및 저장
#   같은 그림을 두 번 그리는 이유: 첫 번째는 RStudio Plots 창에 보여 주기, 두 번째는 png()로 파일 저장
#   corrplot: 위쪽 삼각형에 상관계수 표시 / pheatmap: 비슷한 변수끼리 묶어(군집) 나란히 배치
corrplot(brfss_cor_res$cor_spearman, method = "color", type = "upper", addCoef.col = "black",
         number.cex = 0.7, tl.col = "black", tl.srt = 45,
         title = "BRFSS Spearman 상관행렬", mar = c(0, 0, 2, 0))
png("results/plots/brfss_corrplot.png", width = 900, height = 800, res = 120)
corrplot(brfss_cor_res$cor_spearman, method = "color", type = "upper", addCoef.col = "black",
         number.cex = 0.7, tl.col = "black", tl.srt = 45,
         title = "BRFSS Spearman 상관행렬", mar = c(0, 0, 2, 0))
dev.off()

pheatmap(brfss_cor_res$cor_spearman, display_numbers = TRUE, number_format = "%.2f",
         main = "BRFSS 변수 군집 히트맵 (Spearman)")
png("results/plots/brfss_pheatmap.png", width = 900, height = 800, res = 120)
pheatmap(brfss_cor_res$cor_spearman, display_numbers = TRUE, number_format = "%.2f",
         main = "BRFSS 변수 군집 히트맵 (Spearman)")
dev.off()

print("=== [1-1. BRFSS] 당뇨와의 상관계수 순위 & VIF ===")
print(brfss_cor_res$target_cor)
print(brfss_cor_res$vif_table)

# ------------------------------------------------------------------------------
# 1-2. Mendeley 상관분석 & 시각화 (비현실적 극단값 임시 NA 처리 후 진행)
# ------------------------------------------------------------------------------
# 생리적으로 불가능한 값(키 1.2m 미만 등)은 상관·VIF 계산에서만 NA 처리 (v1·v2와 같은 기준)
mendeley_clean <- mendeley
mendeley_clean$height[mendeley_clean$height < 1.2]        <- NA
mendeley_clean$weight[mendeley_clean$weight < 25]         <- NA
mendeley_clean$pulse_rate[mendeley_clean$pulse_rate < 30] <- NA

vars_mendeley <- c("age", "pulse_rate", "systolic_bp", "diastolic_bp", "glucose",
                   "height", "weight", "bmi", "sex", "hypertensive",
                   "cardiovascular_disease", "stroke", "family_diabetes", "family_hypertension")

mendeley_cor_res <- analyze_correlation_class(mendeley_clean, "diabetes", vars_mendeley, "Mendeley")
write.csv(mendeley_cor_res$target_cor, "results/tables/mendeley_cor_target.csv", row.names = FALSE)
write.csv(mendeley_cor_res$vif_table,  "results/tables/mendeley_vif.csv", row.names = FALSE)

# Mendeley 상관행렬 & 히트맵 즉시 출력 및 저장
corrplot(mendeley_cor_res$cor_spearman, method = "color", type = "upper", addCoef.col = "black",
         number.cex = 0.7, tl.col = "black", tl.srt = 45,
         title = "Mendeley Spearman 상관행렬", mar = c(0, 0, 2, 0))
png("results/plots/mendeley_corrplot.png", width = 900, height = 800, res = 120)
corrplot(mendeley_cor_res$cor_spearman, method = "color", type = "upper", addCoef.col = "black",
         number.cex = 0.7, tl.col = "black", tl.srt = 45,
         title = "Mendeley Spearman 상관행렬", mar = c(0, 0, 2, 0))
dev.off()

pheatmap(mendeley_cor_res$cor_spearman, display_numbers = TRUE, number_format = "%.2f",
         main = "Mendeley 변수 군집 히트맵 (Spearman)")
png("results/plots/mendeley_pheatmap.png", width = 900, height = 800, res = 120)
pheatmap(mendeley_cor_res$cor_spearman, display_numbers = TRUE, number_format = "%.2f",
         main = "Mendeley 변수 군집 히트맵 (Spearman)")
dev.off()

print("=== [1-2. Mendeley] 당뇨와의 상관계수 순위 & VIF ===")
print(mendeley_cor_res$target_cor)
print(mendeley_cor_res$vif_table)


# ------------------------------------------------------------------------------
# 1-3. Pima 상관분석 & 시각화 (상관: pairwise 최대 표본 / VIF: 결측 다수 2개 제외 n=724)
# ------------------------------------------------------------------------------
# Pima는 인슐린(374명)·피부두께(227명) 결측이 많아 na.omit을 하면 768명 중 392명만 남는다
#   → 상관은 pairwise(쌍마다 가능한 인원), VIF는 결측 많은 두 변수를 빼고 724명으로 계산
vars_pima <- c("pregnancies", "glucose_ogtt", "diastolic_bp", "skin_thickness",
               "insulin_2h", "bmi", "diabetes_pedigree", "age_years")

pima_cor_res <- analyze_correlation_class(
  pima, "diabetes", vars_pima, "Pima",
  use_pairwise     = TRUE,
  vif_exclude_cols = c("insulin_2h", "skin_thickness")
)
write.csv(pima_cor_res$target_cor, "results/tables/pima_cor_target.csv", row.names = FALSE)
write.csv(pima_cor_res$vif_table,  "results/tables/pima_vif.csv", row.names = FALSE)

# Pima 상관행렬 & 히트맵 즉시 출력 및 저장
corrplot(pima_cor_res$cor_spearman, method = "color", type = "upper", addCoef.col = "black",
         number.cex = 0.7, tl.col = "black", tl.srt = 45,
         title = "Pima Spearman 상관행렬", mar = c(0, 0, 2, 0))
png("results/plots/pima_corrplot.png", width = 900, height = 800, res = 120)
corrplot(pima_cor_res$cor_spearman, method = "color", type = "upper", addCoef.col = "black",
         number.cex = 0.7, tl.col = "black", tl.srt = 45,
         title = "Pima Spearman 상관행렬", mar = c(0, 0, 2, 0))
dev.off()

pheatmap(pima_cor_res$cor_spearman, display_numbers = TRUE, number_format = "%.2f",
         main = "Pima 변수 군집 히트맵 (Spearman)")
png("results/plots/pima_pheatmap.png", width = 900, height = 800, res = 120)
pheatmap(pima_cor_res$cor_spearman, display_numbers = TRUE, number_format = "%.2f",
         main = "Pima 변수 군집 히트맵 (Spearman)")
dev.off()

# Pima 연속형 핵심 5개 변수 산점도 행렬 (화면 출력 + 파일 저장)
# 산점도 행렬은 인슐린 결측 때문에 결측 없는 392명으로 그려진다
pima_core <- na.omit(pima[, c("glucose_ogtt", "bmi", "age_years", "pregnancies", "insulin_2h")])
chart.Correlation(pima_core, histogram = TRUE, pch = "+")
png("results/plots/pima_scatter_matrix.png", width = 1000, height = 900, res = 120)
chart.Correlation(pima_core, histogram = TRUE, pch = "+")
dev.off()

print("=== [1-3. Pima] 당뇨와의 상관계수 순위 (pairwise) & VIF (724명 기준) ===")
print(pima_cor_res$target_cor)
print(pima_cor_res$vif_table)


# ==============================================================================
# [2단계] 독립변수 간 고상관 쌍(|Spearman rho| >= 0.5) 추출 및 비교 시각화
# ==============================================================================
# 상관행렬에서 |ρ| ≥ threshold 인 설명변수 쌍만 뽑는다
#   lower.tri로 아래 삼각형·대각선을 지워 같은 쌍이 두 번 나오지 않게 하고, 타깃(diabetes)이 들어간 쌍은 제외
extract_high_cor_pairs <- function(cor_mat, dataset_name, threshold = 0.5) {
  cor_mat[lower.tri(cor_mat, diag = TRUE)] <- NA
  pair_df <- na.omit(as.data.frame(as.table(cor_mat), stringsAsFactors = FALSE))
  colnames(pair_df) <- c("변수1", "변수2", "Spearman_rho")
  
  pair_df %>%
    filter(변수1 != "diabetes" & 변수2 != "diabetes" & abs(Spearman_rho) >= threshold) %>%
    mutate(
      데이터셋     = dataset_name,
      Spearman_rho = round(Spearman_rho, 3),
      한문장_결론  = paste0(변수1, "와(과) ", 변수2, "의 상관이 높음 (ρ = ", Spearman_rho, ") → 한 모델에 동시 투입 시 다중공선성 주의")
    ) %>%
    dplyr::select(데이터셋, 변수1, 변수2, Spearman_rho, 한문장_결론) %>%
    arrange(desc(abs(Spearman_rho)))
}

high_cor_all <- bind_rows(
  extract_high_cor_pairs(brfss_cor_res$cor_spearman,    "BRFSS",    0.5),
  extract_high_cor_pairs(mendeley_cor_res$cor_spearman, "Mendeley", 0.5),
  extract_high_cor_pairs(pima_cor_res$cor_spearman,     "Pima",     0.5)
)

print("=== [2단계] 독립변수 간 고상관 쌍 (|rho| >= 0.5) 요약표 ===")
print(high_cor_all)
write.csv(high_cor_all, "results/tables/all_datasets_high_cor_pairs.csv", row.names = FALSE)

# 고상관 쌍 비교 막대그래프 출력 및 저장
if (nrow(high_cor_all) > 0) {
  high_cor_plot_df <- high_cor_all %>%
    mutate(변수쌍_라벨 = paste0("[", 데이터셋, "] ", 변수1, " ↔ ", 변수2))
  
  # 부제목은 실제로 뽑힌 쌍에서 자동으로 만든다 (데이터가 바뀌어도 그림 속 문장과 막대가 어긋나지 않게)
  #   |ρ| ≥ 0.7(강한 상관) 쌍을 한글 이름과 ρ로 나열하고, 어느 단계에서 처리하는지 덧붙인다
  var_label_kr <- c(
    family_diabetes = "당뇨 가족력", family_hypertension = "고혈압 가족력",
    weight = "몸무게", height = "키", bmi = "BMI", sex = "성별", age = "나이", age_years = "나이",
    systolic_bp = "수축기 혈압", diastolic_bp = "이완기 혈압",
    glucose = "혈당", glucose_ogtt = "2시간 혈당", insulin_2h = "인슐린",
    skin_thickness = "피부두께", pregnancies = "임신 횟수",
    gen_hlth = "주관적 건강", phys_hlth = "신체 건강 나쁜 날", ment_hlth = "정신 건강 나쁜 날",
    diff_walk = "보행 곤란", income = "소득", education = "교육 수준", age_group = "연령대"
  )
  to_kr <- function(v) ifelse(v %in% names(var_label_kr), var_label_kr[v], v)
  strong_pairs <- high_cor_all %>% filter(abs(Spearman_rho) >= 0.7)
  strong_text  <- if (nrow(strong_pairs) > 0) {
    paste(sprintf("%s-%s %.2f", to_kr(strong_pairs$변수1), to_kr(strong_pairs$변수2), strong_pairs$Spearman_rho),
          collapse = ", ")
  } else "없음"
  high_cor_subtitle <- paste0(
    "결론: |ρ| ≥ 0.5 쌍 ", nrow(high_cor_all), "개 중 강한 상관(|ρ| ≥ 0.7) ", nrow(strong_pairs), "개\n  ", strong_text,
    "\n→ 한 모델 동시 투입 시 다중공선성 주의 (Mendeley 키·몸무게 제거: 3단계, 가족력 통합: 5단계에서 검증)"
  )

  p_high_cor <- ggplot(high_cor_plot_df,
                       aes(x = reorder(변수쌍_라벨, abs(Spearman_rho)), y = Spearman_rho, fill = 데이터셋)) +
    geom_col(width = 0.6) +
    geom_hline(yintercept = 0.5, linetype = "dashed", color = "#E15759", linewidth = 0.8) +
    geom_hline(yintercept = 0.7, linetype = "dotted", color = "#B0171F", linewidth = 0.9) +
    geom_text(aes(label = sprintf("ρ = %.3f", Spearman_rho)), hjust = -0.15, fontface = "bold", size = 3.8) +
    coord_flip() +
    ylim(0, max(high_cor_plot_df$Spearman_rho, 0.8) * 1.25) +  # 막대 끝 ρ 라벨이 잘리지 않도록 여유
    scale_fill_manual(values = c("BRFSS" = "#4E79A7", "Mendeley" = "#F28E2B", "Pima" = "#59A14F")) +
    labs(title    = "[상관분석] 독립변수 간 고상관 쌍 (|Spearman ρ| ≥ 0.5) 비교",
         subtitle = high_cor_subtitle,
         caption  = paste0("빨간 점선: ρ = 0.5(주의), 진한 점선: ρ = 0.7(강한 상관) | ", common_caption),
         x = "", y = "Spearman 상관계수 (ρ)", fill = "데이터셋") +
    theme_minimal(base_size = 12) +
    theme(plot.subtitle = element_text(face = "bold", color = "#1B365D", size = 9.5),
          plot.title.position = "plot", plot.caption.position = "plot")  # 제목·부제목을 그림 왼쪽 끝부터 배치
  
  print(p_high_cor)
  ggsave("results/plots/cor_high_pairs_summary.png", p_high_cor, width = 10, height = 6, dpi = 150, bg = "white")
}


# ==============================================================================
# [3단계] Mendeley 다중공선성 해결 검증 (height·weight 제거 전·후 VIF 비교)
# ==============================================================================
# BMI = 체중 / 키² 이라 세 변수를 함께 넣으면 VIF가 크게 오른다(계산 관계).
#   해석이 쉬운 BMI만 남기고 height·weight를 뺀 뒤 VIF를 다시 계산해 전·후를 비교
vars_mendeley_reduced <- setdiff(vars_mendeley, c("height", "weight"))
sub_mendeley_red      <- na.omit(mendeley_clean[, c("diabetes", vars_mendeley_reduced)])
fit_mendeley_red      <- glm(diabetes ~ ., data = sub_mendeley_red, family = binomial)

print("=== [3단계] Mendeley height·weight 제거 후 VIF 안정화 확인 ===")
print(round(car::vif(fit_mendeley_red), 2))

vif_before <- mendeley_cor_res$vif_table %>%
  dplyr::select(변수, VIF) %>%
  mutate(구분 = "1. 제거 전 (전체 변수 포함)")

vif_after_vec <- car::vif(fit_mendeley_red)
vif_after <- data.frame(
  변수 = names(vif_after_vec),
  VIF  = round(as.numeric(vif_after_vec), 2),
  구분 = "2. 제거 후 (height·weight 제외)",
  stringsAsFactors = FALSE
)

vif_comp_df <- bind_rows(vif_before, vif_after)
write.csv(vif_comp_df, "results/tables/mendeley_vif_before_after.csv", row.names = FALSE)

# 제거 전·후 VIF 비교 막대그래프 출력 및 저장
p_vif_comp <- ggplot(vif_comp_df, aes(x = reorder(변수, VIF), y = VIF, fill = 구분)) +
  geom_col(position = position_dodge(width = 0.75), width = 0.65) +
  geom_hline(yintercept = 5,  linetype = "dashed", color = "#F28E2B", linewidth = 0.8) +
  geom_hline(yintercept = 10, linetype = "solid",  color = "#E15759", linewidth = 0.8) +
  geom_text(aes(label = VIF), position = position_dodge(width = 0.75), hjust = -0.15, size = 3.2, fontface = "bold") +
  coord_flip() +
  ylim(0, max(vif_comp_df$VIF) * 1.15) +
  scale_fill_manual(values = c("1. 제거 전 (전체 변수 포함)" = "#BAB0AC",
                               "2. 제거 후 (height·weight 제외)" = "#4E79A7")) +
  labs(title    = "[Mendeley] 다중공선성(VIF) 해결 전·후 비교 (height·weight 제거 효과)",
       # 최대 VIF를 결과에서 직접 읽어 문장을 만든다 (5 미만 여부도 결과에 따라 바뀜)
       subtitle = paste0("결론: 파생 관계인 height·weight를 제거하면 최대 VIF ", max(vif_before$VIF), " → ",
                         max(vif_after$VIF),
                         ifelse(max(vif_after$VIF) < 5, " (모든 변수가 안정 기준 5 미만)", " (일부 변수는 아직 5 이상)")),
       caption  = paste0("주황 점선: VIF = 5(주의), 빨간 실선: VIF = 10(심각한 다중공선성) | ", common_caption),
       x = "", y = "분산팽창계수 (VIF)", fill = "분석 단계") +
  theme_minimal(base_size = 12) +
  theme(legend.position = "top",
        plot.subtitle   = element_text(face = "bold", color = "#1B365D", size = 9.5))

print(p_vif_comp)
ggsave("results/plots/mendeley_vif_before_after.png", p_vif_comp, width = 9, height = 6, dpi = 150, bg = "white")


# ==============================================================================
# [4단계] 세 데이터셋 공통 변수(혈당·BMI·나이·이완기 혈압) 당뇨 상관계수 비교
# ==============================================================================
# 데이터셋마다 이름이 다른 같은 개념의 변수(나이: age_group/age/age_years 등)를 공통이름으로 연결하는 대응표
common_vars <- data.frame(
  데이터셋 = c("BRFSS", "BRFSS",
           "Mendeley", "Mendeley", "Mendeley", "Mendeley",
           "Pima", "Pima", "Pima", "Pima"),
  변수     = c("bmi", "age_group",
             "bmi", "age", "glucose", "diastolic_bp",
             "bmi", "age_years", "glucose_ogtt", "diastolic_bp"),
  공통이름 = c("BMI", "나이",
           "BMI", "나이", "혈당", "이완기 혈압",
           "BMI", "나이", "혈당", "이완기 혈압"),
  stringsAsFactors = FALSE
)

cmp <- bind_rows(brfss_cor_res$target_cor, mendeley_cor_res$target_cor, pima_cor_res$target_cor) %>%
  inner_join(common_vars, by = c("데이터셋", "변수")) %>%
  mutate(공통이름 = factor(공통이름, levels = c("혈당", "BMI", "나이", "이완기 혈압")))

print("=== [4단계] 세 데이터셋 공통 변수 당뇨 상관계수 비교표 ===")
print(cmp %>% dplyr::select(공통이름, 데이터셋, 변수, 분석_n, Spearman_rho, Spearman_p_표기))
write.csv(cmp, "results/tables/cor_target_3datasets_common.csv", row.names = FALSE)

# 공통 변수 당뇨 상관계수 그룹 막대그래프 출력 및 저장
p_cmp <- ggplot(cmp, aes(x = 공통이름, y = Spearman_rho, fill = 데이터셋)) +
  geom_col(position = position_dodge(width = 0.8), width = 0.7) +
  geom_text(aes(label = sprintf("%.2f", Spearman_rho)),
            position = position_dodge(width = 0.8), vjust = -0.4, fontface = "bold", size = 3.6) +
  ylim(0, max(cmp$Spearman_rho) * 1.18) +
  scale_fill_manual(values = c("BRFSS" = "#4E79A7", "Mendeley" = "#F28E2B", "Pima" = "#59A14F")) +
  labs(title    = "[공통 지표 비교] 같은 변수라도 데이터셋마다 당뇨와의 상관 크기가 다름",
       subtitle = "결론: 혈당(Pima 2시간 부하검사 0.48 vs Mendeley 무작위 0.19), BMI(Pima 0.31·BRFSS 0.23 vs Mendeley 0.10) 등 측정·인구 차이 반영",
       caption  = paste0("※ Pima는 pairwise 가용 표본 기준 | ", common_caption),
       x = NULL, y = "당뇨와의 Spearman ρ", fill = "데이터셋") +
  theme_minimal(base_size = 12) +
  theme(legend.position = "top",
        plot.subtitle   = element_text(face = "bold", color = "#1B365D", size = 9.2))

print(p_cmp)
ggsave("results/plots/cor_target_3datasets.png", p_cmp, width = 8.5, height = 5.2, dpi = 150, bg = "white")


# ==============================================================================
# [5단계] Mendeley 가족력 통합 변수(family_history) 생성 및 상관계수·VIF 검산
# ==============================================================================
# DiaBD의 당뇨 가족력·고혈압 가족력은 거의 같은 사람들이 1로 답해 ρ ≈ 0.97 (사실상 같은 변수)
#   → 둘 중 하나라도 있으면 1인 family_history 하나로 합쳐 VIF가 안정되는지 확인
mendeley_clean$family_history <- as.integer(
  mendeley_clean$family_diabetes == 1 | mendeley_clean$family_hypertension == 1
)

print("=== [5단계] Mendeley 통합 가족력(family_history) 빈도 및 VIF 검산 ===")
print(table(가족력_통합 = mendeley_clean$family_history, useNA = "ifany"))

ct_fam_s <- suppressWarnings(cor.test(mendeley_clean$diabetes, mendeley_clean$family_history, method = "spearman"))
cat(sprintf("-> 통합 family_history vs diabetes Spearman ρ = %.4f (p = %.4e)\n",
            as.numeric(ct_fam_s$estimate), ct_fam_s$p.value))

vars_mendeley_fam_merged <- c(setdiff(vars_mendeley_reduced, c("family_diabetes", "family_hypertension")),
                              "family_history")
sub_mendeley_fam         <- na.omit(mendeley_clean[, c("diabetes", vars_mendeley_fam_merged)])
fit_mendeley_fam         <- glm(diabetes ~ ., data = sub_mendeley_fam, family = binomial)

print(round(car::vif(fit_mendeley_fam), 2))


# ==============================================================================
# [6단계] BRFSS 모델링 동일 조건(순서형 변수 factor 변환) GVIF 검증 및 시각화
# ==============================================================================
# 모델링 담당은 gen_hlth·age_group·education·income을 범주(factor)로 넣는다. 범주형이 있으면 car::vif()가
#   GVIF를 돌려주며, 자유도(Df)가 다른 변수끼리 비교하려면 GVIF^(1/(2·Df))를 본다 (기준 2.24 ≈ √5, 일반 VIF 5에 해당)
b2 <- na.omit(brfss[, c("diabetes", vars_brfss)])

factor_cols_brfss <- c("gen_hlth", "age_group", "education", "income")
for (v in factor_cols_brfss) {
  b2[[v]] <- factor(b2[[v]])
}

fit_brfss_factor <- glm(diabetes ~ ., data = b2, family = binomial)
gvif_mat         <- car::vif(fit_brfss_factor)

gvif_df <- data.frame(
  변수            = rownames(gvif_mat),
  변수유형        = ifelse(rownames(gvif_mat) %in% factor_cols_brfss, "범주형(factor)", "연속/이진형"),
  GVIF            = round(gvif_mat[, "GVIF"], 3),
  Df              = gvif_mat[, "Df"],
  GVIF_보정값     = round(gvif_mat[, "GVIF^(1/(2*Df))"], 3),
  다중공선성_판정 = ifelse(gvif_mat[, "GVIF^(1/(2*Df))"] >= 2.24, "주의 (2.24 이상)", "안정적 (2.24 미만)"),
  stringsAsFactors = FALSE
) %>% arrange(desc(GVIF_보정값))

print("=== [6단계] BRFSS 순서형 변수 factor 변환 후 GVIF 검증표 ===")
print(gvif_df)
write.csv(gvif_df, "results/tables/brfss_gvif_factor_model.csv", row.names = FALSE)

# BRFSS GVIF^(1/(2*Df)) 막대그래프 출력 및 저장 (기준선: 2.24)
p_gvif <- ggplot(gvif_df, aes(x = reorder(변수, GVIF_보정값), y = GVIF_보정값, fill = 변수유형)) +
  geom_col(width = 0.65) +
  geom_hline(yintercept = 2.24, linetype = "dashed", color = "#E15759", linewidth = 0.8) +
  geom_text(aes(label = sprintf("%.2f", GVIF_보정값)), hjust = -0.15, fontface = "bold", size = 3.5) +
  coord_flip() +
  ylim(0, max(gvif_df$GVIF_보정값, 2.5) * 1.15) +
  scale_fill_manual(values = c("범주형(factor)" = "#F28E2B", "연속/이진형" = "#4E79A7")) +
  labs(title    = "[BRFSS] 모델링 동일 조건(factor 변환) 다중공선성 GVIF 검증",
       subtitle = paste0("결론: GVIF^(1/(2*Df)) 최대 ", max(gvif_df$GVIF_보정값),
                         "(", gvif_df$변수[1], ")로 기준(2.24)보다 낮아 모델링 투입 시 다중공선성 없음"),
       caption  = "빨간 점선: GVIF^(1/(2*Df)) = 2.24 (일반 VIF = 5에 대응하는 주의 기준선)",
       x = "", y = "GVIF^(1/(2*Df))", fill = "모델 투입 형태") +
  theme_minimal(base_size = 12) +
  theme(legend.position = "top",
        plot.subtitle   = element_text(face = "bold", color = "#1B365D", size = 9.3))

print(p_gvif)
ggsave("results/plots/brfss_gvif_factor.png", p_gvif, width = 8.8, height = 5.6, dpi = 150, bg = "white")


# ==============================================================================
# [7단계] 상관 순위 vs 모델링(RF)·가설검정(당뇨 가능성 배수) 교차 검산 및 최종 해석 요약표 저장
# ==============================================================================

# 7-1. BRFSS 상관 순위 vs 모델 중요도·당뇨 가능성 배수 대조표
#   상관(1:1 관계)·모델 중요도(RF)·가설검정(다른 변수 감안 후 당뇨 가능성 배수)이 같은 변수를 가리키면 결과가 서로를 뒷받침한다.
#   표의 수치는 각 파트 결과를 옮겨 적은 값이다: 4.10배는 연령·성별만 감안(v2 가설검정),
#   2.20배·1.37배는 BRFSS 설명변수 16개(vars_brfss)를 모두 넣은 로지스틱 회귀 결과 (12/7 재계산 확인, 직접 적은 값)
cross_check_df <- data.frame(
  구분 = c("일치 핵심 변수", "일치 핵심 변수", "일치 핵심 변수", "정보 중복(교란) 해석 변수"),
  변수 = c("gen_hlth (주관적 건강)", "bmi (체질량지수)", "diff_walk (보행 어려움)", "high_bp (고혈압)"),
  단변량_상관_순위 = c("1위 (ρ = 0.29)", "3위 (ρ = 0.23)", "4위 (ρ = 0.22)", "2위 (ρ = 0.27)"),
  모델링_RF_중요도 = c("상위 핵심", "상위 핵심", "상위 핵심", "상대적으로 낮음"),
  가설검정_당뇨가능성_배수 = c("유의함", "유의함 (BMI 5 증가 시 약 1.37배, 16개 변수 감안)", "유의함",
                         "연령·성별만 감안 시 약 4.10배 → 16개 변수 모두 감안 시 약 2.20배로 감소"),
  종합_해석        = c(
    "단변량 상관과 다변량 모델 모두에서 가장 일관된 핵심 지표",
    "단변량·다변량 모두에서 독립적 설명력을 유지하는 핵심 지표",
    "신체 기능 저하를 반영하며 상관·모델 모두 상위권 유지",
    "1:1 상관은 2위(0.27)로 높으나 연령·건강상태·심장질환 등과 정보가 겹쳐 다변량 모델에서는 기여도가 분산됨"
  ),
  stringsAsFactors = FALSE
)

print("=== [7-1] BRFSS 상관 순위 vs 모델링(RF)·가설검정(당뇨 가능성 배수) 교차 검산표 ===")
print(cross_check_df)
write.csv(cross_check_df, "results/tables/brfss_cor_vs_model_crosscheck.csv", row.names = FALSE)

# 7-2. 발표·보고서용 최종 핵심 해석 문장 저장
#   발표·보고서에 그대로 옮길 수 있게 핵심 결론을 문장으로 저장 (수치는 위 결과 객체에서 자동으로 채움)
final_takeaways <- data.frame(
  영역 = c("1. BRFSS 다중공선성",
         "2. Mendeley 다중공선성",
         "3. Pima 핵심 상관",
         "4. 공통 해석 주의점"),
  핵심_결론_문장 = c(
    paste0("BRFSS 변수끼리는 다중공선성이 없음 (연속형 VIF 최대 ", max(brfss_cor_res$vif_table$VIF),
           ", factor 변환 GVIF 보정 최대 ", max(gvif_df$GVIF_보정값), ") → 모든 변수를 한 모델에 넣어도 됨"),
    paste0("Mendeley는 BMI·키·체중이 서로 계산 관계 (제거 전 VIF 최대 ", max(mendeley_cor_res$vif_table$VIF),
           ") → BMI만 남겨 해결 (제거 후 VIF 최대 ", max(vif_after$VIF), ")"),
    paste0("Pima에서 혈당(glucose_ogtt)이 당뇨와 가장 강한 상관 (pairwise Spearman ρ = ",
           pima_cor_res$target_cor$Spearman_rho[pima_cor_res$target_cor$변수 == "glucose_ogtt"],
           "), 세 데이터셋 중 최고"),
    "상관은 인과관계가 아니며, 이진 변수(0/1)와의 상관계수는 연속형 변수에 비해 수치 크기가 작게 나오는 경향이 있음"
  ),
  stringsAsFactors = FALSE
)

print("=== [7-2] 상관분석·다중공선성 최종 핵심 해석 문장 ===")
print(final_takeaways)
write.csv(final_takeaways, "results/tables/cor_final_summary_sentences.csv", row.names = FALSE)
