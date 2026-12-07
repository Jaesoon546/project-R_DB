# ==============================================================================
# [코드 확인 결과 · 12/7] 상관분석·다중공선성 담당
# ==============================================================================
# · 우선 보완할 것 (자세한 설명과 고치는 방법은 각 [보완] 주석에 있습니다)
#   1. Pima 분석에 768명 중 392명만 쓰이고 있음 → 코드 4줄 수정으로 해결          [보완 1]
#   2. Mendeley 가족력 두 변수가 사실상 같은 변수 → 하나로 합치기                [보완 2]
#   3. 고상관 그림의 부제목(결론 문장)이 실제 결과와 다름 → 문장 한 줄 바꾸기       [보완 3]
# · 추가로 하면 좋은 작업 6가지는 파일 맨 아래에 예시 코드와 실제 결과 수치를 함께 적었습니다(예시는 모두 실행 확인).
source("config/db_connect.R")

# 전처리데이터 불러오기
brfss <- read_ready("brfss_ready")  
mendeley<- read_ready("mendeley_ready")
pima <- read_ready("pima_ready")

# ==============================================================================
# [5단계] 세 데이터셋(BRFSS, Mendeley, Pima) 상관관계 분석 및 다중공선성 확인 (팀 공유용)
#   - 주요 산출물:
#       1) results/tables/*_cor_target.csv, *_vif.csv : 종속변수 상관계수 순위 및 VIF 표
#       2) results/tables/all_datasets_high_cor_pairs.csv, mendeley_vif_before_after.csv
#       3) results/plots/*_corrplot.png, *_pheatmap.png, cor_high_pairs_summary.png, mendeley_vif_before_after.png
# ==============================================================================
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
# [함수] 데이터셋별 상관분석(Pearson/Spearman), VIF, 히트맵 일괄 실행 함수
# ==============================================================================
analyze_correlation_class <- function(df, target_col, feature_cols, dataset_name) {
  
  # [보완 1] Pima는 768명 중 392명만 분석되고 있습니다
  #
  #   ■ 무슨 일이 일어나나?
  #     na.omit()은 "빈칸이 하나라도 있는 사람은 통째로 뺀다"는 함수입니다.
  #     Pima는 인슐린 값이 374명이나 비어 있어서, 혈당·나이·BMI가 멀쩡한 사람도 인슐린 하나 때문에 모두 빠집니다.
  #     → 768명 중 392명(51%)만 남습니다. (BRFSS는 빈칸이 없고, Mendeley는 38명만 빠져서 문제없음)
  #
  #   ■ 왜 문제인가?
  #     설문지 10문항 중 1문항을 안 쓴 사람의 답안지를 전부 버리는 것과 같습니다. 남은 사람만으로 계산하니 결과가 달라집니다.
  #       예) 나이와 당뇨의 상관: 768명 기준 0.31 → 392명 기준 0.40 (실제보다 크게 나옴)
  #
  #   ■ 어떻게 고치나? (실제로 바꿔서 실행 확인함)
  #     상관은 '두 변수 모두 값이 있는 사람'만 있으면 계산할 수 있습니다. 그래서 상관용 데이터와 VIF용 데이터를 나눕니다.
  #       - 상관(cor, cor.test): 빈칸을 지우지 않은 all_df 사용 → 변수 쌍마다 가능한 사람을 모두 씀
  #       - VIF(glm): 모든 변수가 다 있어야 계산되므로 지금처럼 na.omit한 sub_df 사용
  #
  #     ① 바로 아래 4줄(sub_df <- na.omit ... 반복문 끝)을 이렇게 바꾸기
  #          all_df <- df[, use_cols]                         # 빈칸 그대로 둔 데이터 (상관용)
  #          for (col in use_cols) {
  #            all_df[[col]] <- as.numeric(all_df[[col]])
  #          }
  #          sub_df <- na.omit(all_df)                        # 빈칸 있는 사람을 뺀 데이터 (VIF용)
  #
  #     ② '1. 상관행렬 산출' 두 줄에서 sub_df → all_df, 그리고 use = "pairwise.complete.obs" 추가
  #          cor_pearson  <- cor(all_df, method = "pearson",  use = "pairwise.complete.obs")
  #          cor_spearman <- cor(all_df, method = "spearman", use = "pairwise.complete.obs")
  #
  #     ③ '2. 순위표'의 cor.test 두 줄에서 sub_df → all_df 로만 바꾸기 (cor.test는 빈칸 쌍을 알아서 뺌)
  #
  #   ■ 바꾼 뒤 결과 (Pima 당뇨와의 Spearman ρ)
  #       혈당 0.50 → 0.48 / 인슐린 0.38 → 0.38 / BMI 0.27 → 0.31 / 나이 0.40 → 0.31
  #       고상관 쌍: 피부두께-BMI 0.685, 혈당-인슐린 0.659, 임신횟수-나이 0.607 (모두 여전히 0.5 이상)
  #     VIF 표는 그대로입니다(392명 기준). 표 아래에 "VIF는 결측 없는 392명 기준"이라고 적어 주세요.
  #     (VIF를 더 많은 사람으로 보고 싶다면 맨 아래 [추가 1]처럼 인슐린·피부두께를 빼면 724명으로 계산됩니다.)
  use_cols <- unique(c(target_col, feature_cols))
  sub_df   <- na.omit(df[, use_cols])
  for (col in use_cols) {
    sub_df[[col]] <- as.numeric(sub_df[[col]])
  }
  
  #   Pearson과 Spearman이 크게 다르면 극단값이나 치우친 분포가 있다는 신호입니다. 발표에서 설명하기 좋은 포인트입니다.
  #   예: Mendeley 혈당 Pearson 0.31 vs Spearman 0.19 → 당뇨군 일부의 매우 높은 혈당이 Pearson을 끌어올림
  #       BRFSS ment_hlth 0.072 vs 0.042 → 0일이 대부분인 치우친 분포
  # 1. 상관행렬 산출 (Pearson & Spearman)
  cor_pearson  <- cor(sub_df, method = "pearson")
  cor_spearman <- cor(sub_df, method = "spearman")
  
  # 2. 종속변수(diabetes) 기준 상관계수 및 p-value 순위표 생성
  target_res_list <- lapply(feature_cols, function(v) {
    ct_p <- cor.test(sub_df[[target_col]], sub_df[[v]], method = "pearson")
    ct_s <- suppressWarnings(cor.test(sub_df[[target_col]], sub_df[[v]], method = "spearman"))
    
    data.frame(
      데이터셋         = dataset_name,
      변수             = v,
      Pearson_r        = round(as.numeric(ct_p$estimate), 4),
      Pearson_p_표기   = ifelse(ct_p$p.value < 0.001, "< 0.001", as.character(round(ct_p$p.value, 4))),
      Spearman_rho     = round(as.numeric(ct_s$estimate), 4),
      Spearman_p_표기  = ifelse(ct_s$p.value < 0.001, "< 0.001", as.character(round(ct_s$p.value, 4))),
      상관_방향        = ifelse(ct_s$estimate > 0, "양(+)의 상관", "음(-)의 상관"),
      stringsAsFactors = FALSE
    )
  })
  target_cor_df <- bind_rows(target_res_list) %>% arrange(desc(abs(Spearman_rho)))
  
  # 3. 다중공선성(VIF) 산출
  fit_glm  <- glm(diabetes ~ ., data = sub_df, family = binomial)
  vif_vals <- car::vif(fit_glm)
  
  vif_df <- data.frame(
    데이터셋         = dataset_name,
    변수             = names(vif_vals),
    VIF              = round(as.numeric(vif_vals), 2),
    다중공선성_판정  = ifelse(vif_vals >= 10, "심각 (10 이상 - 제거 검토)",
                       ifelse(vif_vals >= 5, "주의 (5 이상)", "안정적 (5 미만)")),
    stringsAsFactors = FALSE
  ) %>% arrange(desc(VIF))
  
  # 4. 상관행렬 및 클러스터링 히트맵 이미지 저장
  file_prefix <- tolower(dataset_name)
  
  png(paste0("results/plots/", file_prefix, "_corrplot.png"), width = 900, height = 800, res = 120)
  corrplot(cor_spearman, method = "color", type = "upper", addCoef.col = "black",
           number.cex = 0.7, tl.col = "black", tl.srt = 45,
           title = paste(dataset_name, "Spearman 상관행렬"), mar = c(0, 0, 2, 0))
  dev.off()
  
  png(paste0("results/plots/", file_prefix, "_pheatmap.png"), width = 900, height = 800, res = 120)
  pheatmap(cor_spearman, display_numbers = TRUE, number_format = "%.2f",
           main = paste(dataset_name, "변수 군집 히트맵 (Spearman)"))
  dev.off()
  
  return(list(
    target_cor   = target_cor_df,
    vif_table    = vif_df,
    cor_spearman = round(cor_spearman, 3),
    cor_pearson  = round(cor_pearson, 3)
  ))
}


# ==============================================================================
# [실행 1] 세 데이터셋 상관분석 및 VIF 결과 저장
# ==============================================================================

# 1. BRFSS
vars_brfss <- c("bmi", "gen_hlth", "ment_hlth", "phys_hlth", "age_group", "education", "income",
                "sex", "high_bp", "high_chol", "diff_walk", "heart_disease_or_attack",
                "phys_activity", "fruits", "veggies", "hvy_alcohol_consump")

brfss_cor_res <- analyze_correlation_class(brfss, "diabetes", vars_brfss, "BRFSS")
write.csv(brfss_cor_res$target_cor, "results/tables/brfss_cor_target.csv", row.names = FALSE)
write.csv(brfss_cor_res$vif_table,  "results/tables/brfss_vif.csv", row.names = FALSE)

# 2. Mendeley (극단값 임시 NA 처리)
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

# [참고] 아래 Pima 결과는 392명 기준입니다(함수 안 na.omit 주석 ①). 발표 표에 "결측 없는 392명 기준"이라고 적거나, pairwise 결과로 바꾸세요.
# 3. Pima
vars_pima <- c("pregnancies", "glucose_ogtt", "diastolic_bp", "skin_thickness",
               "insulin_2h", "bmi", "diabetes_pedigree", "age_years")

pima_cor_res <- analyze_correlation_class(pima, "diabetes", vars_pima, "Pima")
write.csv(pima_cor_res$target_cor, "results/tables/pima_cor_target.csv", row.names = FALSE)
write.csv(pima_cor_res$vif_table,  "results/tables/pima_vif.csv", row.names = FALSE)

# 결과 콘솔 출력
print(brfss_cor_res$target_cor);    print(brfss_cor_res$vif_table)
print(mendeley_cor_res$target_cor); print(mendeley_cor_res$vif_table)
print(pima_cor_res$target_cor);     print(pima_cor_res$vif_table)

# [참고] 이 산점도 행렬도 인슐린 때문에 392명만 그려집니다. 인슐린을 빼면 724명으로 그릴 수 있습니다.
# Pima 핵심 5개 연속형 변수 산점도 행렬 출력
pima_core <- na.omit(pima[, c("glucose_ogtt", "bmi", "age_years", "pregnancies", "insulin_2h")])
chart.Correlation(pima_core, histogram = TRUE, pch = "+")


# ==============================================================================
# [실행 2] 독립변수 간 고상관 쌍(|Spearman rho| >= 0.5) 추출 및 비교 시각화
# ==============================================================================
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

# [보완 2] Mendeley의 '당뇨 가족력'과 '고혈압 가족력'은 사실상 같은 변수입니다
#
#   ■ 무슨 일이 일어나나?
#     두 변수의 상관이 0.968로, 아래 고상관 쌍 중 1위입니다. 직접 세어 보면:
#       당뇨 가족력 있음 169명 → 그중 168명이 고혈압 가족력도 있음
#       고혈압 가족력 있음 178명 → 그중 168명이 당뇨 가족력도 있음
#     즉 "가족력 있음"이라고 답한 거의 같은 사람들이 두 칸에 모두 1을 받은 상태입니다.
#
#   ■ 왜 문제인가?
#     거의 같은 변수 두 개를 한 모델에 넣으면, 모델은 "당뇨 가족력 효과"와 "고혈압 가족력 효과"를 나눌 수 없습니다.
#     쌍둥이 중 누가 일을 했는지 구분하지 못하는 것과 같습니다. 그래서 두 변수의 결과가 불안정하게 나옵니다.
#     (이 변수는 기술통계·가설검정에서도 "가족력이 있으면 당뇨가 오히려 적다(3.6% vs 6.6%)"는 이상한 결과가 나왔습니다.)
#
#   ■ 어떻게 고치나?
#     둘 중 하나라도 있으면 1인 '가족력' 변수 하나로 합쳐서 씁니다. ([실행 1]의 Mendeley 부분, vars_mendeley 만들기 전에 추가)
#       mendeley_clean$family_history <- as.integer(mendeley_clean$family_diabetes == 1 |
#                                                   mendeley_clean$family_hypertension == 1)   # | 는 '또는'
#     그리고 vars_mendeley에서 "family_diabetes", "family_hypertension" 두 개를 지우고 "family_history" 하나를 넣으면 됩니다.
#     결과: 가족력 있음 179명 / 없음 5,109명. 가족력 VIF도 4.0 → 1.04로 내려갑니다(실행 확인). 발표에서는 "두 가족력 변수가 거의 겹쳐 하나로 합침"이라고 한 줄 설명하세요.
high_cor_all <- bind_rows(
  extract_high_cor_pairs(brfss_cor_res$cor_spearman,    "BRFSS",    0.5),
  extract_high_cor_pairs(mendeley_cor_res$cor_spearman, "Mendeley", 0.5),
  extract_high_cor_pairs(pima_cor_res$cor_spearman,     "Pima",     0.5)
)

print(high_cor_all)
write.csv(high_cor_all, "results/tables/all_datasets_high_cor_pairs.csv", row.names = FALSE)

# 고상관 쌍 비교 막대그래프
if (nrow(high_cor_all) > 0) {
  high_cor_plot_df <- high_cor_all %>%
    mutate(변수쌍_라벨 = paste0("[", 데이터셋, "] ", 변수1, " ↔ ", 변수2))
  
  p_high_cor <- ggplot(high_cor_plot_df,
                       aes(x = reorder(변수쌍_라벨, abs(Spearman_rho)), y = Spearman_rho, fill = 데이터셋)) +
    geom_col(width = 0.6) +
    geom_hline(yintercept = 0.5, linetype = "dashed", color = "#E15759", linewidth = 0.8) +
    geom_hline(yintercept = 0.7, linetype = "dotted", color = "#B0171F", linewidth = 0.9) +
    geom_text(aes(label = sprintf("ρ = %.3f", Spearman_rho)), hjust = -0.15, fontface = "bold", size = 3.8) +
    coord_flip() +
    ylim(0, max(high_cor_plot_df$Spearman_rho, 0.8) * 1.15) +
    scale_fill_manual(values = c("BRFSS" = "#4E79A7", "Mendeley" = "#F28E2B", "Pima" = "#59A14F")) +
    # [보완 3] 부제목(결론 문장)이 그림에 실제로 나온 결과와 다릅니다
    #
    #   ■ 무슨 일이 일어나나?
    #     부제목은 사람이 직접 쓴 문장이라, 그림 막대와 내용이 어긋났습니다.
    #       - 부제목에는 "키-몸무게"가 있지만, 실제 상관은 0.5 미만이라 그림에 막대가 없습니다.
    #       - 그림 1위인 "가족력 2개(0.968)"는 부제목에 없습니다.
    #     그림에 실제로 나오는 7쌍: 가족력 2개 0.968, 체중-BMI 0.851, 수축기-이완기 혈압 0.733, Pima 피부두께-BMI 0.674,
    #                             혈당-인슐린 0.659, 임신횟수-나이 0.634, 키-성별 0.552
    #
    #   ■ 왜 문제인가?
    #     발표에서 청중은 부제목을 결론으로 읽습니다. 그림에 없는 내용이 결론에 있으면 "근거가 어디 있나요?"라는 질문을 받습니다.
    #
    #   ■ 어떻게 고치나? 아래 labs()의 subtitle 줄을 이 문장으로 바꾸기
    #       subtitle = "결론: 가족력 2개(ρ=0.97), 체중-BMI(0.85), 수축기-이완기 혈압(0.73) 등은 한 모델에 함께 넣을 때 주의",
    #     ※ [보완 1]·[보완 2]를 먼저 반영하면 숫자가 조금 바뀝니다(가족력 쌍은 사라지고, Pima 쌍 숫자가 달라짐).
    #       보완을 모두 반영한 뒤 print(high_cor_all)로 실제 목록을 확인하고 문장을 마지막에 맞추세요.
    labs(title    = "[상관분석] 독립변수 간 고상관 쌍 (|Spearman ρ| ≥ 0.5) 비교",
         subtitle = "결론: 혈압(수축기-이완기), 체격(키-몸무게-BMI), 혈당-인슐린 등 강하게 겹치는 쌍은 모델 투입 시 다중공선성 주의",
         caption  = paste0("빨간 점선: ρ = 0.5(주의), 진한 점선: ρ = 0.7(강한 상관) | ", common_caption),
         x = "", y = "Spearman 상관계수 (ρ)", fill = "데이터셋") +
    theme_minimal(base_size = 12) +
    theme(plot.subtitle = element_text(face = "bold", color = "#1B365D", size = 9.5))
  
  print(p_high_cor)
  ggsave("results/plots/cor_high_pairs_summary.png", p_high_cor, width = 9, height = 5.2, dpi = 150)
}


# ==============================================================================
# [실행 3] Mendeley 다중공선성 해결 확인: height, weight 제거 전·후 VIF 비교
# ==============================================================================
vars_mendeley_reduced <- setdiff(vars_mendeley, c("height", "weight"))
sub_mendeley_red      <- na.omit(mendeley_clean[, c("diabetes", vars_mendeley_reduced)])
fit_mendeley_red      <- glm(diabetes ~ ., data = sub_mendeley_red, family = binomial)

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

# 제거 전·후 VIF 비교 막대그래프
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
       subtitle = "결론: 파생 관계인 height·weight를 제거하면 모든 변수의 VIF가 안정 기준(5 미만)으로 낮아짐",
       caption  = paste0("주황 점선: VIF = 5(주의), 빨간 실선: VIF = 10(심각한 다중공선성) | ", common_caption),
       x = "", y = "분산팽창계수 (VIF)", fill = "분석 단계") +
  theme_minimal(base_size = 12) +
  theme(legend.position = "top",
        plot.subtitle   = element_text(face = "bold", color = "#1B365D", size = 9.5))

print(p_vif_comp)
ggsave("results/plots/mendeley_vif_before_after.png", p_vif_comp, width = 9, height = 6, dpi = 150)


# ==============================================================================
# [추가로 하면 좋은 작업] (12/7 작성, 예시 코드는 이 파일을 실행한 뒤 이어서 실행 확인)
# ==============================================================================
#
# [추가 1] ★ Pima 결측 처리 방식 바꾸기 (상관: pairwise / VIF: 결측 많은 변수 제외)
#   왜: 지금은 392명만 분석돼 '결측이 적은 Pima 전체'와 결과가 다릅니다. 상관은 쌍마다, VIF는 결측 변수를 빼면 더 많은 사람을 씁니다.
#   예시:
#     cor_pair <- cor(pima[, c("diabetes", vars_pima)], method = "spearman", use = "pairwise.complete.obs")
#     round(cor_pair["diabetes", -1], 3)                         # 당뇨와의 상관 (변수마다 가능한 인원 모두 사용)
#     vars_pima_vif <- setdiff(vars_pima, c("insulin_2h", "skin_thickness"))
#     sub_pima_vif  <- na.omit(pima[, c("diabetes", vars_pima_vif)])          # 724명
#     round(car::vif(glm(diabetes ~ ., data = sub_pima_vif, family = binomial)), 2)
#   결과: 혈당 0.483, 인슐린 0.377, BMI 0.309, 나이 0.309 … / VIF 최대 1.55(나이) → 724명 기준으로도 다중공선성 없음
#
# [추가 2] ★ 세 데이터셋 공통 변수의 '당뇨와의 상관' 비교 그림
#   왜: 같은 BMI·나이·혈당이라도 데이터셋마다 당뇨와의 관련 크기가 다릅니다. 한 그림에 놓으면 "어떤 인구·측정 방식에서 강한가"가 보입니다.
#   예시:
#     common_vars <- data.frame(
#       데이터셋 = c("BRFSS", "BRFSS", "Mendeley", "Mendeley", "Mendeley", "Mendeley", "Pima", "Pima", "Pima", "Pima"),
#       변수     = c("bmi", "age_group", "bmi", "age", "glucose", "diastolic_bp", "bmi", "age_years", "glucose_ogtt", "diastolic_bp"),
#       공통이름 = c("BMI", "나이", "BMI", "나이", "혈당", "이완기 혈압", "BMI", "나이", "혈당", "이완기 혈압"))
#     cmp <- bind_rows(brfss_cor_res$target_cor, mendeley_cor_res$target_cor, pima_cor_res$target_cor) %>%
#       inner_join(common_vars, by = c("데이터셋", "변수"))           # 공통 변수만 남김
#     p_cmp <- ggplot(cmp, aes(x = 공통이름, y = Spearman_rho, fill = 데이터셋)) +
#       geom_col(position = position_dodge(width = 0.8), width = 0.7) +
#       geom_text(aes(label = sprintf("%.2f", Spearman_rho)), position = position_dodge(width = 0.8), vjust = -0.4, size = 3.5) +
#       scale_fill_manual(values = c("BRFSS" = "#4E79A7", "Mendeley" = "#F28E2B", "Pima" = "#59A14F")) +
#       labs(title = "같은 변수라도 데이터셋마다 당뇨와의 상관 크기가 다름", x = NULL, y = "당뇨와의 Spearman ρ", fill = NULL) +
#       theme_minimal(base_size = 12)
#     ggsave("results/plots/cor_target_3datasets.png", p_cmp, width = 8, height = 5, dpi = 150, bg = "white")
#   결과: 혈당 Pima 0.50 vs Mendeley 0.19 (Pima는 2시간 부하검사, Mendeley는 무작위 1회 측정 → 측정 방식 차이)
#         BMI BRFSS 0.23 / Pima 0.27 / Mendeley 0.10 (방글라데시 표본은 BMI가 낮은 사람이 대부분)
#   ※ 위 Pima 수치는 지금 코드(392명) 기준입니다. [추가 1]을 반영하면 pairwise 값(혈당 0.48, BMI 0.31)으로 바뀝니다.
#
# [추가 3] 가족력 변수 정리 (위 ② 해결)
#   예시: mendeley_clean$family_history <- as.integer(mendeley_clean$family_diabetes == 1 | mendeley_clean$family_hypertension == 1)
#         # 이후 vars_mendeley에서 family_diabetes, family_hypertension 대신 family_history 하나만 사용
#   결과: 가족력 있음 179명 / 없음 5,109명. 데이터 담당 확인 결과에 따라 '하나만 쓰기' 또는 '합치기' 중 선택하세요.
#
# [추가 4] 모델링과 같은 조건의 VIF (순서형 변수를 범주로 넣었을 때, GVIF)
#   왜: 모델링 담당은 gen_hlth·age_group·education·income을 factor(범주)로 넣습니다. 범주형이 있으면 car::vif()가
#       'GVIF'를 돌려주고, 자유도(Df)가 다른 변수끼리 비교하려면 GVIF^(1/(2*Df)) 값을 봐야 합니다(기준: 2.24 ≈ VIF 5의 제곱근).
#   예시:
#     b2 <- brfss[, c("diabetes", vars_brfss)]
#     for (v in c("gen_hlth", "age_group", "education", "income")) b2[[v]] <- factor(b2[[v]])
#     round(car::vif(glm(diabetes ~ ., data = b2, family = binomial)), 2)
#   결과: GVIF^(1/(2*Df)) 최대 1.35(phys_hlth) → 모델링 담당의 BRFSS 모델에는 다중공선성 문제 없음(모델링 결과 해석에 바로 쓸 수 있음)
#
# [추가 5] 상관 순위와 모델 중요도 대조 (12/7 검산용)
#   왜: 상관분석 상위 변수와 모델이 중요하게 쓴 변수가 비슷하면 결과가 서로를 뒷받침합니다.
#   비교: BRFSS 당뇨와의 상관 상위 = gen_hlth 0.29, high_bp 0.27, bmi 0.23, diff_walk 0.22, high_chol 0.21
#         모델링 담당 랜덤포레스트 중요도 상위 = gen_hlth, phys_hlth, heart_disease_or_attack, age_group, bmi, diff_walk
#   → gen_hlth·bmi·diff_walk는 둘 다 상위, high_bp는 상관은 2위지만 RF 중요도에서는 낮음 → "다른 변수와 정보가 겹친다"는 해석 가능
#     (가설검정 담당의 다변량 로지스틱에서도 high_bp가 있을 때 당뇨 가능성이 약 4.10배 → 2.20배로 줄어든 것과 같은 이야기)
#
# [추가 6] 결과 해석 문장 정리
#     - "BRFSS 변수끼리는 다중공선성이 없음(VIF 최대 1.74) → 모든 변수를 한 모델에 넣어도 됨"
#     - "Mendeley는 BMI·키·체중이 서로 계산 관계(VIF 최대 48.6) → BMI만 남겨 해결(제거 후 최대 4.0)"
#     - "Pima에서 혈당이 당뇨와 가장 강한 상관(ρ ≈ 0.5), 세 데이터 중 최고"
#     - 공통 주의 문장: "상관은 인과가 아니며, 이진 변수와의 상관은 크기가 작게 나오는 경향이 있음"