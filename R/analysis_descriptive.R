# ==============================================================================
# 기술통계·시각화 (통계 담당) — BRFSS · DiaBD(Mendeley) · Pima   [v2: 리뷰 반영]
# 저장소 루트에서:  Rscript R/analysis_descriptive.R   (개인 CSV: READY_FROM=csv Rscript ...)
# 결과: results/tables/*.csv, results/figures/d*.png  (Git 제외)
#
# v1 리뷰 코멘트 반영 내역
#   - 세 번 반복되던 요약 코드 → summarise_by_dm() 하나 (R/stats_utils.R)
#   - 비율 신뢰구간 Wald → Wilson (작은 집단에서도 0~100% 안), rate_table()로 통일
#   - 직접 적은 숫자(BMI>70 572명, n=394, n=733, n=32) → 코드로 계산
#   - 모든 그림을 변수에 담아 파일로 저장 (Rscript·source()로 실행해도 결과가 남음)
#   - 색 의미 통일: 당뇨·해당(1) = 빨강(COL_POS), 비당뇨·미해당(0) = 회청색(COL_NEG)
#   - DiaBD 성별을 위험요인 그림에서 분리, 막대 순서 고정, 카이제곱/피셔 검정 + Cramér's V 추가
#   - 제안 1~8 구현: 위험요인 개수, BMI 구간(3개 데이터), 연령×BMI 히트맵, 단계별 비율,
#     상대위험(RR), 효과크기(SMD), 임상 기준선 혈당, 결측 패턴
# 해석 주의: 단면 관찰 자료라 모든 결과는 인과가 아닌 '연관성'이다.
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(ggplot2)
  library(tidyr)
})
source("config/db_connect.R", encoding = "UTF-8")
source("R/stats_utils.R", encoding = "UTF-8")
theme_set(theme_minimal(base_size = 12))

brfss    <- read_ready("brfss_ready",    from = ready_source())
mendeley <- read_ready("mendeley_ready", from = ready_source())
pima     <- read_ready("pima_ready",     from = ready_source())
stopifnot(nrow(brfss) == 249049L, nrow(mendeley) == 5288L, nrow(pima) == 768L)

dm_label <- function(y) factor(y, levels = c(0, 1), labels = c("당뇨 없음(0)", "당뇨 있음(1)"))
dm_fill  <- scale_fill_manual(values = c("당뇨 없음(0)" = COL_NEG, "당뇨 있음(1)" = COL_POS))
fmt_n    <- function(n) format(n, big.mark = ",", trim = TRUE)

# DiaBD 생리적으로 불가능한 값은 요약·SMD 계산에서만 NA로 둔다 (분석본 원값은 보존)
mendeley_clean <- mendeley |>
  mutate(height     = ifelse(height < 1.2, NA, height),
         weight     = ifelse(weight < 25, NA, weight),
         pulse_rate = ifelse(pulse_rate < 30, NA, pulse_rate))

# ==============================================================================
# 1. BRFSS
# ==============================================================================
cat("\n[BRFSS] 차원:", dim(brfss), " 당뇨 비율:", round(mean(brfss$diabetes) * 100, 2), "%\n")

# 1) 집단별 요약. gen_hlth·age_group·education·income은 '순서 번호'라 중앙값·Q1·Q3로 해석한다
num_vars_brfss <- c("bmi", "gen_hlth", "ment_hlth", "phys_hlth", "age_group", "education", "income")
brfss_desc <- summarise_by_dm(brfss, num_vars_brfss)
save_table(brfss_desc, "brfss_summary_by_diabetes.csv")

# 2) 시각화 A: 당뇨 여부별 BMI 분포 (이상치 수는 코드로 계산)
brfss_bmi_stat <- brfss |> group_by(diabetes) |>
  summarise(n = n(), med = median(bmi), iqr = IQR(bmi), .groups = "drop")
n_over70 <- sum(brfss$bmi > 70, na.rm = TRUE)
p_brfss_bmi <- brfss |>
  mutate(당뇨여부 = dm_label(diabetes)) |>
  ggplot(aes(당뇨여부, bmi, fill = 당뇨여부)) +
  geom_violin(alpha = 0.3, color = NA) +
  geom_boxplot(width = 0.25, outlier.alpha = 0.05) +
  coord_cartesian(ylim = c(12, 60)) + dm_fill +
  labs(title = "당뇨군의 BMI가 더 높다 (BRFSS)",
       subtitle = sprintf("당뇨 없음: 중앙값 %s (IQR %s, n=%s) | 당뇨 있음: 중앙값 %s (IQR %s, n=%s)",
                          brfss_bmi_stat$med[1], brfss_bmi_stat$iqr[1], fmt_n(brfss_bmi_stat$n[1]),
                          brfss_bmi_stat$med[2], brfss_bmi_stat$iqr[2], fmt_n(brfss_bmi_stat$n[2])),
       x = "당뇨 진단 응답 여부", y = "BMI (kg/m²)",
       caption = sprintf("※ BMI > 70 이상치 %s명은 데이터에 보존하고, 분포 확인을 위해 y축을 12~60으로 확대함",
                         fmt_n(n_over70))) +
  theme(legend.position = "none")
save_plot(p_brfss_bmi, "d01_brfss_bmi.png")

# 3) 시각화 B: 연령대·성별 당뇨 비율 (Wilson 95% CI)
age_labels_brfss <- c("18-24", "25-29", "30-34", "35-39", "40-44", "45-49",
                      "50-54", "55-59", "60-64", "65-69", "70-74", "75-79", "80+")
brfss_age_sex <- brfss |>
  mutate(연령대 = factor(age_group, levels = 1:13, labels = age_labels_brfss),
         성별 = factor(sex, levels = c(0, 1), labels = c("여성", "남성"))) |>
  rate_table(pick(연령대, 성별))
save_table(rate_table(mutate(brfss, 연령대 = factor(age_group, 1:13, age_labels_brfss)), 연령대),
           "brfss_age_diabetes_rate.csv")
p_brfss_age <- ggplot(brfss_age_sex, aes(연령대, 당뇨비율, color = 성별, fill = 성별, group = 성별)) +
  geom_ribbon(aes(ymin = ci_low, ymax = ci_high), alpha = 0.15, color = NA) +
  geom_line(linewidth = 1) + geom_point(size = 2.2) +
  scale_color_manual(values = c("여성" = "#D95F59", "남성" = "#2B5C8F")) +
  scale_fill_manual(values = c("여성" = "#D95F59", "남성" = "#2B5C8F")) +
  labs(title = "나이가 많을수록 당뇨 비율이 높고, 대부분 연령대에서 남성이 더 높다 (BRFSS)",
       subtitle = "음영 = Wilson 95% 신뢰구간", x = "연령대 (세)", y = "당뇨 진단 비율 (%)",
       color = "성별", fill = "성별") +
  theme(axis.text.x = element_text(angle = 35, hjust = 1))
save_plot(p_brfss_age, "d02_brfss_age_sex.png")

# 4) 시각화 C: 지표별 당뇨 비율 차이 (덤벨). 해당(1) = 빨강으로 고정
bin_labels_brfss <- c(
  heart_disease_or_attack = "심장질환/심근경색 병력", diff_walk = "보행·계단 오르기 어려움",
  high_bp = "고혈압 응답", high_chol = "고콜레스테롤 응답", stroke = "뇌졸중 병력",
  smoker = "흡연 (평생 100개비 이상)", phys_activity = "최근 30일 신체활동 있음",
  hvy_alcohol_consump = "과음 (남 주14잔·여 7잔 초과)", veggies = "하루 1회 이상 채소 섭취",
  fruits = "하루 1회 이상 과일 섭취")
dumbbell_cols <- c("high_bp", "high_chol", "diff_walk", "heart_disease_or_attack",
                   "phys_activity", "fruits", "veggies", "hvy_alcohol_consump")
brfss_bin_summary <- brfss |>
  select(diabetes, all_of(dumbbell_cols)) |>
  pivot_longer(-diabetes, names_to = "지표", values_to = "상태") |>
  group_by(지표, 상태) |>
  summarise(당뇨비율 = mean(diabetes) * 100, .groups = "drop") |>
  pivot_wider(names_from = 상태, values_from = 당뇨비율, names_prefix = "상태_") |>
  mutate(차이_pp = 상태_1 - 상태_0, 지표한글 = bin_labels_brfss[지표],
         차이라벨 = sprintf("%+.1f%%p", 차이_pp)) |>
  arrange(abs(차이_pp)) |>
  mutate(지표한글 = factor(지표한글, levels = 지표한글))
save_table(brfss_bin_summary, "brfss_binary_diff.csv")
brfss_bin_long <- brfss_bin_summary |>
  pivot_longer(c(상태_0, 상태_1), names_to = "상태", values_to = "당뇨비율") |>
  mutate(상태라벨 = ifelse(상태 == "상태_1", "해당(1)", "미해당(0)"))
p_dumbbell <- ggplot() +
  geom_segment(data = brfss_bin_summary, aes(x = 상태_0, xend = 상태_1, y = 지표한글, yend = 지표한글),
               color = "grey65", linewidth = 1.2) +
  geom_point(data = brfss_bin_long, aes(당뇨비율, 지표한글, color = 상태라벨), size = 3.8) +
  geom_text(data = brfss_bin_summary, aes(x = pmax(상태_0, 상태_1) + 1.5, y = 지표한글, label = 차이라벨),
            hjust = 0, size = 3.6, fontface = "bold") +
  scale_color_manual(values = c("미해당(0)" = COL_NEG, "해당(1)" = COL_POS)) +
  scale_x_continuous(limits = c(0, 42)) +
  labs(title = "심장질환·보행 어려움·고혈압이 있으면 당뇨 비율 차이가 가장 크다 (BRFSS)",
       subtitle = "우측 수치 = 해당(1) − 미해당(0) 당뇨 비율 차이(%p), 절댓값 순 정렬",
       x = "당뇨 진단 비율 (%)", y = NULL, color = "지표 상태",
       caption = "※ 단일 시점 설문이라 인과가 아님 (예: 과음의 음(-)의 차이는 진단 후 금주 영향 가능)")
save_plot(p_dumbbell, "d03_brfss_dumbbell.png")

# ==============================================================================
# 2. DiaBD (Mendeley)
# ==============================================================================
cat("\n[DiaBD] 차원:", dim(mendeley), " 당뇨 비율:", round(mean(mendeley$diabetes) * 100, 2), "%\n")
num_vars_mendeley <- c("age", "pulse_rate", "systolic_bp", "diastolic_bp", "glucose", "height", "weight", "bmi")
mendeley_desc <- summarise_by_dm(mendeley_clean, num_vars_mendeley)
save_table(mendeley_desc, "mendeley_summary_by_diabetes.csv")

p_mend_bmi <- mendeley |> filter(!is.na(bmi)) |> mutate(당뇨여부 = dm_label(diabetes)) |>
  ggplot(aes(당뇨여부, bmi, fill = 당뇨여부)) +
  geom_boxplot(outlier.alpha = 0.25) + dm_fill +
  labs(title = "당뇨군의 BMI가 약간 높다 (DiaBD)", x = "당뇨 여부", y = "BMI (kg/m²)") +
  theme(legend.position = "none")
save_plot(p_mend_bmi, "d04_mendeley_bmi.png")

# 연령대별 비율 + Wilson CI. 70+에서 낮아지는 구간은 표본 구성 영향일 수 있다
mendeley_age_table <- mendeley |>
  mutate(연령대구간 = cut(age, breaks = c(20, 29, 39, 49, 59, 69, 120),
                     labels = c("21-29", "30-39", "40-49", "50-59", "60-69", "70+"))) |>
  rate_table(연령대구간)
save_table(mendeley_age_table, "mendeley_age_diabetes_rate.csv")
p_mend_age <- ggplot(mendeley_age_table, aes(연령대구간, 당뇨비율, group = 1)) +
  geom_errorbar(aes(ymin = ci_low, ymax = ci_high), width = 0.15, color = "grey40") +
  geom_line(linewidth = 1, color = COL_POS) + geom_point(size = 2.5, color = COL_POS) +
  geom_text(aes(y = ci_high, label = sprintf("%.1f%%\n(n=%s)", 당뇨비율, fmt_n(n))), vjust = -0.3, size = 3.1) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.2))) +
  labs(title = "DiaBD 당뇨 비율은 50대에서 가장 높다 (오차막대 = Wilson 95% CI)",
       subtitle = "70+에서 낮아지는 것은 표본 구성 영향일 수 있음", x = "연령대 구간 (세)", y = "당뇨 비율 (%)")
save_plot(p_mend_age, "d05_mendeley_age.png")

# 기저질환·가족력 지표 (성별은 위험요인이 아니라 집단 구분이므로 별도 표로 분리)
bin_labels_mendeley <- c(hypertensive = "고혈압", cardiovascular_disease = "심혈관질환",
                         stroke = "뇌졸중 병력", family_diabetes = "당뇨 가족력",
                         family_hypertension = "고혈압 가족력")
mendeley_bin_summary <- mendeley |>
  select(diabetes, all_of(names(bin_labels_mendeley))) |>
  pivot_longer(-diabetes, names_to = "지표", values_to = "상태") |>
  rate_table(pick(지표, 상태)) |>
  mutate(지표한글 = bin_labels_mendeley[지표],
         상태라벨 = factor(ifelse(상태 == 1, "해당(1)", "미해당(0)"), levels = c("미해당(0)", "해당(1)")),
         막대라벨 = sprintf("%.1f%% (n=%s)", 당뇨비율, fmt_n(n)))
save_table(mendeley_bin_summary, "mendeley_binary_rate_ci.csv")
save_table(rate_table(mutate(mendeley, 성별 = factor(sex, 0:1, c("여성", "남성"))), 성별),
           "mendeley_sex_rate_ci.csv")

# 비율 차이 검정: 기대빈도 5 미만 칸이 있으면 피셔 정확검정, 아니면 카이제곱 + Cramér's V
mendeley_bin_test <- bind_rows(lapply(c(names(bin_labels_mendeley), "sex"), function(v) {
  tab <- table(mendeley[[v]], mendeley$diabetes)
  expected <- suppressWarnings(chisq.test(tab)$expected)
  use_fisher <- any(expected < 5)
  data.frame(지표 = v, 최소기대빈도 = round(min(expected), 2),
             검정 = ifelse(use_fisher, "fisher.test", "chisq.test"),
             p = if (use_fisher) fisher.test(tab)$p.value else chisq.test(tab)$p.value,
             cramers_v = round(cramers_v(tab), 3))
})) |> mutate(p_BH = p.adjust(p, "BH"), p_표기 = fmt_p(p_BH))
save_table(mendeley_bin_test, "mendeley_binary_tests.csv")

p_mend_bin <- ggplot(mendeley_bin_summary,
                     aes(지표한글, 당뇨비율, fill = 상태라벨, group = 상태라벨)) +   # group: 해당(1) 위치 고정
  geom_col(position = position_dodge(0.8), width = 0.72) +
  geom_errorbar(aes(ymin = ci_low, ymax = ci_high), position = position_dodge(0.8), width = 0.25, color = "grey30") +
  geom_text(aes(y = ci_high + 1.5, label = 막대라벨), position = position_dodge(0.8), hjust = 0, size = 3.1) +
  scale_fill_manual(values = c("미해당(0)" = COL_NEG, "해당(1)" = COL_POS)) +
  coord_flip() + ylim(0, max(mendeley_bin_summary$ci_high) * 1.5) +
  labs(title = "고혈압·심혈관질환이 있으면 당뇨 비율이 높다 (DiaBD)",
       subtitle = "오차막대 = Wilson 95% CI. 당뇨 가족력은 표본(n)이 작아 차이 불확실",
       x = NULL, y = "당뇨 비율 (%)", fill = NULL)
save_plot(p_mend_bin, "d06_mendeley_binary.png", height = 6)

# 당뇨 가족력 코딩 확인용 교차표 (상식과 반대 방향이라 코드북 0/1 의미 재확인 필요)
print(table(family_diabetes = mendeley$family_diabetes, diabetes = mendeley$diabetes))

# 무작위 혈당 분포 + 윌콕슨 검정 (치우친 분포라 t검정 대신)
glu_w <- wilcox.test(glucose ~ diabetes, data = mendeley)
p_mend_glu <- mendeley |> filter(!is.na(glucose)) |> mutate(당뇨여부 = dm_label(diabetes)) |>
  ggplot(aes(당뇨여부, glucose, fill = 당뇨여부)) +
  geom_boxplot(outlier.alpha = 0.25) + dm_fill +
  geom_hline(yintercept = 11.1, linetype = 2) +
  labs(title = "당뇨군의 무작위 혈당이 높다 (DiaBD)",
       subtitle = sprintf("Wilcoxon p %s · 점선 11.1 mmol/L = 무작위 혈당 당뇨 의심 기준", fmt_p(glu_w$p.value)),
       x = "당뇨 여부", y = "무작위 혈당 (mmol/L)") +
  theme(legend.position = "none")
save_plot(p_mend_glu, "d07_mendeley_glucose.png")

# ==============================================================================
# 3. Pima
# ==============================================================================
cat("\n[Pima] 차원:", dim(pima), " 당뇨 비율:", round(mean(pima$diabetes) * 100, 2), "%\n")
num_vars_pima <- c("pregnancies", "glucose_ogtt", "diastolic_bp", "skin_thickness",
                   "insulin_2h", "bmi", "diabetes_pedigree", "age_years")
pima_desc <- summarise_by_dm(pima, num_vars_pima)
save_table(pima_desc, "pima_summary_by_diabetes.csv")

p_pima_bmi <- pima |> filter(!is.na(bmi)) |> mutate(당뇨여부 = dm_label(diabetes)) |>
  ggplot(aes(당뇨여부, bmi, fill = 당뇨여부)) +
  geom_boxplot(outlier.alpha = 0.35) + dm_fill +
  labs(title = "당뇨군의 BMI가 더 높다 (Pima)", x = "당뇨 여부", y = "BMI (kg/m²)") +
  theme(legend.position = "none")
save_plot(p_pima_bmi, "d08_pima_bmi.png")

pima_age_table <- pima |>
  mutate(연령대구간 = cut(age_years, breaks = c(20, 29, 39, 49, 59, 120),
                     labels = c("21-29", "30-39", "40-49", "50-59", "60+"))) |>
  rate_table(연령대구간)
save_table(pima_age_table, "pima_age_diabetes_rate.csv")
n_60 <- pima_age_table$n[pima_age_table$연령대구간 == "60+"]
p_pima_age <- ggplot(pima_age_table, aes(연령대구간, 당뇨비율, group = 1)) +
  geom_ribbon(aes(ymin = ci_low, ymax = ci_high), fill = COL_POS, alpha = 0.15) +
  geom_line(linewidth = 1, color = COL_POS) + geom_point(size = 2.5, color = COL_POS) +
  geom_text(aes(label = sprintf("%.1f%%\n(n=%s)", 당뇨비율, fmt_n(n))), vjust = -0.6, size = 3.1) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.2))) +
  labs(title = "Pima 당뇨 비율은 50대까지 증가 (띠 = Wilson 95% CI)",
       subtitle = sprintf("60+ 구간은 n=%d로 작아 구간이 넓음 → 감소처럼 보여도 불확실", n_60),
       x = "연령대 구간 (세)", y = "당뇨 비율 (%)")
save_plot(p_pima_age, "d09_pima_age.png")

# 패널별 n은 결측 아닌 개수로 계산
base_lab <- c(insulin_2h = "2시간 혈청 인슐린 (μU/mL 추정)", diastolic_bp = "이완기 혈압 (mmHg)",
              pregnancies = "임신 횟수 (회)", diabetes_pedigree = "당뇨 가족력 점수 (연속형)")
pima_n <- colSums(!is.na(pima[names(base_lab)]))
pima_facet_labels <- setNames(sprintf("%s, n=%d", base_lab, pima_n[names(base_lab)]), names(base_lab))
p_pima_other <- pima |>
  select(diabetes, all_of(names(base_lab))) |>
  pivot_longer(-diabetes, names_to = "지표", values_to = "값") |>
  filter(!is.na(값)) |>
  mutate(당뇨여부 = dm_label(diabetes), 지표패널 = pima_facet_labels[지표]) |>
  ggplot(aes(당뇨여부, 값, fill = 당뇨여부)) +
  geom_boxplot(outlier.alpha = 0.35) + dm_fill +
  facet_wrap(~ 지표패널, scales = "free_y", ncol = 2) +
  labs(title = "주요 임상·가족력 지표의 당뇨 여부별 분포 (Pima)",
       subtitle = "패널별 유효 표본 수(n) 병기", x = "당뇨 여부", y = "측정값") +
  theme(legend.position = "none")
save_plot(p_pima_other, "d10_pima_other.png", height = 7)

# ==============================================================================
# 4. 추가 분석 (리뷰 제안 1~8)
# ==============================================================================

# [제안 1] 위험요인 개수별 당뇨 비율 (BRFSS) — 위험이 쌓이는 모습 (설명용 묶음, 진단 도구 아님)
risk_tbl <- brfss |>
  mutate(위험요인수 = high_bp + high_chol + heart_disease_or_attack + diff_walk + (bmi >= 30)) |>
  rate_table(위험요인수)
save_table(risk_tbl, "brfss_risk_count.csv")
p_risk <- ggplot(risk_tbl, aes(factor(위험요인수), 당뇨비율)) +
  geom_col(fill = COL_POS, width = 0.7) +
  geom_errorbar(aes(ymin = ci_low, ymax = ci_high), width = 0.2) +
  geom_text(aes(y = ci_high, label = sprintf("%.1f%%\nn=%s", 당뇨비율, fmt_n(n))), vjust = -0.4, size = 3.2) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.2))) +
  labs(title = sprintf("위험요인이 많을수록 당뇨 비율이 계단식으로 증가 (0개 %.1f%% → 5개 %.1f%%)",
                       risk_tbl$당뇨비율[1], risk_tbl$당뇨비율[nrow(risk_tbl)]),
       x = "위험요인 개수 (고혈압·고콜레스테롤·심장질환·보행 어려움·비만)", y = "당뇨 비율 (%)")
save_plot(p_risk, "d11_risk_count.png")

# [제안 2] BMI 구간별 당뇨 비율 — 세 데이터 비교 (같은 경향이 다른 인구에서도 보이는가)
bmi_band <- function(b) cut(b, c(0, 25, 30, 35, Inf), right = FALSE,
                            labels = c("<25", "25-29.9", "30-34.9", "35+"))
bmi_cmp <- bind_rows(
  brfss    |> transmute(데이터 = "BRFSS", diabetes, BMI구간 = bmi_band(bmi)),
  mendeley |> transmute(데이터 = "DiaBD", diabetes, BMI구간 = bmi_band(bmi)),
  pima     |> transmute(데이터 = "Pima",  diabetes, BMI구간 = bmi_band(bmi))) |>
  filter(!is.na(BMI구간)) |>
  rate_table(pick(데이터, BMI구간))
save_table(bmi_cmp, "bmi_band_3datasets.csv")
p_bmi_cmp <- ggplot(bmi_cmp, aes(BMI구간, 당뇨비율, color = 데이터, group = 데이터)) +
  geom_ribbon(aes(ymin = ci_low, ymax = ci_high, fill = 데이터), alpha = 0.12, color = NA) +
  geom_line(linewidth = 1) + geom_point(size = 2.5) +
  labs(title = "세 데이터 모두 BMI가 높을수록 당뇨 비율 증가 (기울기는 인구마다 다름)",
       subtitle = "DiaBD(방글라데시 표본)는 BMI <25가 대부분이고 30 이상 구간 n이 작음",
       x = "BMI 구간 (kg/m²)", y = "당뇨 비율 (%)", color = NULL, fill = NULL)
save_plot(p_bmi_cmp, "d12_bmi_3datasets.png")

# [제안 3] 연령 × BMI 히트맵 (BRFSS). age_group 1-5=18-44, 6-9=45-64, 10-13=65+
age3 <- function(a) cut(a, c(0, 5, 9, 13), labels = c("18-44", "45-64", "65+"))
stopifnot(all(age3(c(5, 6, 9, 10)) == c("18-44", "45-64", "45-64", "65+")))   # 65-69세(10)가 65+인지 확인
heat_tbl <- brfss |>
  mutate(연령 = age3(age_group), BMI구간 = bmi_band(bmi)) |>
  rate_table(pick(연령, BMI구간))
save_table(heat_tbl, "brfss_age_bmi_heatmap.csv")
p_heat <- ggplot(heat_tbl, aes(BMI구간, 연령, fill = 당뇨비율)) +
  geom_tile(color = "white") +
  geom_text(aes(label = sprintf("%.1f%%\n(n=%s)", 당뇨비율, fmt_n(n)))) +
  scale_fill_gradient(low = "#FBE9E7", high = COL_POS) +
  labs(title = "나이와 BMI가 겹치면 당뇨 비율이 크게 증가 (BRFSS)",
       x = "BMI 구간", y = "연령", fill = "당뇨 비율(%)")
save_plot(p_heat, "d13_age_bmi_heatmap.png")

# [제안 4] 주관적 건강·소득·교육 단계별 당뇨 비율 (순서형은 평균 대신 단계별 비율로)
grad <- bind_rows(
  rate_table(brfss, gen_hlth)  |> transmute(구분 = "주관적 건강 (1=매우 좋음 → 5=나쁨)", 단계 = gen_hlth,  n, 당뇨비율, ci_low, ci_high),
  rate_table(brfss, income)    |> transmute(구분 = "소득 (1=최저 → 8=최고)",            단계 = income,    n, 당뇨비율, ci_low, ci_high),
  rate_table(brfss, education) |> transmute(구분 = "교육 (1=최저 → 6=최고)",            단계 = education, n, 당뇨비율, ci_low, ci_high))
save_table(grad, "brfss_gradients.csv")
p_grad <- ggplot(grad, aes(단계, 당뇨비율)) +
  geom_ribbon(aes(ymin = ci_low, ymax = ci_high), fill = COL_POS, alpha = 0.15) +
  geom_line(color = COL_POS, linewidth = 1) + geom_point(color = COL_POS, size = 2.5) +
  scale_x_continuous(breaks = 1:8) + facet_wrap(~ 구분, scales = "free_x") +
  labs(title = "건강 인식이 나쁠수록, 소득·교육이 낮을수록 당뇨 비율이 높다 (BRFSS)",
       subtitle = "주관적 건강은 당뇨 때문에 나빠졌을 수도 있음(역인과) → '관련 있다'로만 해석",
       x = "단계", y = "당뇨 비율 (%)")
save_plot(p_grad, "d14_gradients.png", width = 11, height = 4.5)

# [제안 5] 상대위험(RR) 포레스트 그림 — %p 차이를 '몇 배'로
rr_vars <- c("high_bp", "high_chol", "heart_disease_or_attack", "diff_walk", "stroke", "smoker",
             "phys_activity", "hvy_alcohol_consump", "veggies", "fruits")
rr_tbl <- brfss |>
  select(diabetes, all_of(rr_vars)) |>
  pivot_longer(-diabetes, names_to = "지표", values_to = "상태") |>
  group_by(지표) |>
  summarise(a = sum(상태 == 1 & diabetes == 1), n1 = sum(상태 == 1),
            c = sum(상태 == 0 & diabetes == 1), n0 = sum(상태 == 0), .groups = "drop") |>
  mutate(relative_risk(a, n1, c, n0), 지표한글 = bin_labels_brfss[지표])
save_table(rr_tbl, "brfss_relative_risk.csv")
p_rr <- ggplot(rr_tbl, aes(RR, reorder(지표한글, RR))) +
  geom_vline(xintercept = 1, linetype = 2) +
  geom_errorbarh(aes(xmin = RR_low, xmax = RR_high), height = 0.2) +
  geom_point(size = 3, color = COL_POS) +
  geom_text(aes(label = sprintf("%.2f", RR)), vjust = -0.9, size = 3.2) +
  scale_x_log10() +
  labs(title = "지표별 당뇨 상대위험 (BRFSS, 95% CI)", subtitle = "1 = 차이 없음, 로그축",
       x = "상대위험 RR", y = NULL)
save_plot(p_rr, "d15_relative_risk.png")

# [제안 6] 효과크기(SMD) 순위 — 어떤 수치가 당뇨군을 가장 잘 가르나 (DiaBD는 불가능값 NA 처리본)
smd_table <- function(data, vars, name) {
  tibble(데이터 = name, 변수 = vars, SMD = vapply(vars, function(v) smd(data[[v]], data$diabetes), numeric(1)))
}
d_smd <- bind_rows(
  smd_table(pima, c("glucose_ogtt", "bmi", "insulin_2h", "age_years", "pregnancies",
                    "diabetes_pedigree", "diastolic_bp"), "Pima"),
  smd_table(mendeley_clean, c("glucose", "systolic_bp", "diastolic_bp", "bmi", "age", "pulse_rate"), "DiaBD"),
  smd_table(brfss, c("bmi", "age_group", "phys_hlth", "ment_hlth"), "BRFSS")) |>
  arrange(desc(SMD))
save_table(d_smd, "smd_3datasets.csv")
p_smd <- ggplot(d_smd, aes(SMD, reorder(paste0(변수, " (", 데이터, ")"), SMD), fill = 데이터)) +
  geom_col(width = 0.7) +
  geom_vline(xintercept = c(0.2, 0.5, 0.8), linetype = 3, color = "grey50") +
  labs(title = "세 데이터 모두 '혈당'이 당뇨군을 가장 크게 가른다",
       subtitle = "점선: 0.2 작음 · 0.5 중간 · 0.8 큼 (age_group은 순서 번호라 참고용)",
       x = "표준화 평균차 (SMD)", y = NULL)
save_plot(p_smd, "d16_effect_size.png", height = 6)

# [제안 7] 임상 기준선을 그은 혈당 분포 (Pima OGTT 140·200 mg/dL)
p_glu <- pima |> filter(!is.na(glucose_ogtt)) |>
  mutate(당뇨 = factor(diabetes, levels = c(0, 1), labels = c("당뇨 아님", "당뇨"))) |>
  ggplot(aes(glucose_ogtt, fill = 당뇨)) +
  geom_density(alpha = 0.45, color = NA) +
  geom_vline(xintercept = c(140, 200), linetype = 2) +
  annotate("text", x = c(140, 200), y = Inf, label = c("140 내당능장애", "200 당뇨 기준"),
           vjust = 1.5, hjust = c(-0.05, 1.05), size = 3.2) +
  scale_fill_manual(values = c("당뇨 아님" = COL_NEG, "당뇨" = COL_POS)) +
  labs(title = "OGTT 2시간 혈당 분포와 임상 기준선 (Pima)",
       subtitle = sprintf("원자료 최댓값 %d → 200 이상 구간 없음", max(pima$glucose_ogtt, na.rm = TRUE)),
       x = "2시간 혈당 (mg/dL 추정)", y = "밀도", fill = NULL)
save_plot(p_glu, "d17_glucose_cutoff.png")
glucose_band <- bind_rows(
  pima |> filter(!is.na(glucose_ogtt)) |>
    transmute(데이터 = "Pima OGTT (mg/dL)", diabetes,
              혈당구간 = as.character(cut(glucose_ogtt, c(0, 100, 140, 200), right = FALSE))),
  mendeley |> filter(!is.na(glucose)) |>
    transmute(데이터 = "DiaBD 무작위 (mmol/L)", diabetes,
              혈당구간 = as.character(cut(glucose, c(0, 7.8, 11.1, Inf), right = FALSE)))) |>
  rate_table(pick(데이터, 혈당구간))
save_table(glucose_band, "glucose_band_rate.csv")

# [제안 8] 결측 패턴 점검 — 결측인 사람의 당뇨 비율이 다른가 (Pima 인슐린·피부두께)
missing_check <- bind_rows(
  pima |> mutate(결측 = is.na(insulin_2h)) |> rate_table(결측) |> mutate(변수 = "insulin_2h"),
  pima |> mutate(결측 = is.na(skin_thickness)) |> rate_table(결측) |> mutate(변수 = "skin_thickness"))
save_table(missing_check, "pima_missing_pattern.csv")

# ==============================================================================
# 콘솔 요약
# ==============================================================================
cat("\n[제안 1] 위험요인 개수별 당뇨 비율(%):\n")
print(setNames(round(risk_tbl$당뇨비율, 1), risk_tbl$위험요인수))
cat("\n[제안 5] 상대위험 상위:\n"); print(head(arrange(rr_tbl, desc(RR))[c("지표", "RR", "RR_low", "RR_high")], 5))
cat("\n[제안 6] SMD 상위:\n"); print(head(d_smd, 5))
cat("\n[제안 8] Pima 결측 여부별 당뇨 비율:\n"); print(missing_check[c("변수", "결측", "n", "당뇨비율", "ci_low", "ci_high")])
cat("\n[DiaBD 이진 지표 검정]\n"); print(mendeley_bin_test)
message("결과 저장: results/tables, results/figures")
