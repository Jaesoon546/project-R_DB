# ==============================================================================
# 통계 v1 — EDA(탐색적 자료 분석): 기술통계·시각화 (통계 담당)
#   실행: 저장소 루트에서 Rscript R/analysis_descriptive.R   (개인 CSV: READY_FROM=csv Rscript ...)
#         또는 RUN_ANALYSIS=1 Rscript main.R 로 v1 → v2 → v3 한 번에 실행
#   입력: 공용 DB(또는 data/processed/ready/)의 분석본 brfss_ready · mendeley_ready · pima_ready
#   출력: results/tables/*_summary_by_diabetes.csv, *_age_diabetes_rate.csv,
#         brfss_binary_diff.csv, mendeley_binary_rate_ci.csv
#         그림: results/plots/eda_*.png 11개 (화면 출력 + 파일 저장, save_plot())
#   흐름: 데이터셋마다 ① 구조·타깃 분포 → ② 당뇨 여부별 요약표 → ③ BMI 분포
#         → ④ 연령대별 당뇨 비율 → ⑤ 이진 위험요인별 당뇨 비율 → ⑥ 혈당 분포(DiaBD·Pima)
#   해석 주의: 단면 관찰 자료라 모든 차이는 인과가 아닌 '연관성'이다.
# ------------------------------------------------------------------------------
# [0단계] 데이터 불러오기, 패키지 로드 및 결과 저장 폴더 생성
# ==============================================================================
source("config/db_connect.R")

# 전처리데이터 불러오기
# read_ready()는 from을 생략하면 READY_FROM 환경변수(기본 db)를 따른다 (config/db_connect.R)
brfss <- read_ready("brfss_ready")  
mendeley<- read_ready("mendeley_ready")
pima <- read_ready("pima_ready")

library(dplyr)
library(ggplot2)
library(tidyr)

# 결과 폴더가 없으면 만든다 (results/는 Git에 올리지 않음)
dir.create("results/tables", recursive = TRUE, showWarnings = FALSE)
dir.create("results/plots", recursive = TRUE, showWarnings = FALSE)

# 그림을 화면(Plots 창)에 보여 주고 results/plots/에 PNG로 저장한다
#   발표 자료에 바로 쓰도록 흰 배경, 300dpi로 저장. 파일 이름은 eda_데이터셋_번호_내용.png
save_plot <- function(p, file, width = 8, height = 6) {
  print(p)
  ggsave(file.path("results/plots", file), p, width = width, height = height, dpi = 300, bg = "white")
}


# ==============================================================================
# 1. BRFSS 데이터셋 탐색 및 시각화
# ==============================================================================
# 1) 기본 구조 및 타깃 분포 확인
dim(brfss)
str(brfss)
table(brfss$diabetes, useNA = "ifany")
prop.table(table(brfss$diabetes)) * 100
# → 당뇨 비율 약 14.2%: 양성이 적은 불균형 자료라 정확도보다 재현율·PR-AUC로 모델을 평가하는 근거가 된다

# 2) 연속형/일수/순서형 변수 요약 (당뇨 없음(0) vs 있음(1) 집단별 비교)
# gen_hlth·age_group·education·income은 연속값이 아니라 '순서 번호'라 평균보다 중앙값·Q1·Q3로 해석한다
# ment_hlth·phys_hlth는 '최근 30일 중 건강이 나빴던 날 수'로 0일이 대부분 → 영일_비율_pct로 치우침을 함께 본다
num_vars_brfss <- c("bmi", "gen_hlth", "ment_hlth", "phys_hlth", "age_group", "education", "income")

brfss_desc <- brfss %>%
  dplyr::select(diabetes, all_of(num_vars_brfss)) %>%
  mutate(across(all_of(num_vars_brfss), as.numeric)) %>%
  pivot_longer(-diabetes, names_to = "변수", values_to = "값") %>%
  group_by(diabetes, 변수) %>%
  summarise(
    n = sum(!is.na(값)),
    결측수 = sum(is.na(값)),
    평균 = round(mean(값, na.rm = TRUE), 2),
    표준편차 = round(sd(값, na.rm = TRUE), 2),
    중앙값 = round(median(값, na.rm = TRUE), 2),
    Q1 = round(quantile(값, 0.25, na.rm = TRUE), 2),
    Q3 = round(quantile(값, 0.75, na.rm = TRUE), 2),
    최소값 = round(min(값, na.rm = TRUE), 2),
    최대값 = round(max(값, na.rm = TRUE), 2),
    영일_비율_pct = round(mean(값 == 0, na.rm = TRUE) * 100, 1),
    .groups = "drop"
  )

print(brfss_desc, n = 20)
write.csv(brfss_desc, "results/tables/brfss_summary_by_diabetes.csv", row.names = FALSE)

# 3) 시각화 A: 당뇨 여부별 BMI 분포 비교
# 그림 부제목에 넣을 집단별 n·중앙값·IQR을 먼저 계산한다 (숫자를 직접 적지 않고 코드로 계산)
brfss_bmi_stat <- brfss %>%
  filter(!is.na(bmi)) %>%
  group_by(diabetes) %>%
  summarise(n = n(), med = median(bmi), iqr = IQR(bmi), .groups = "drop")

p_brfss_1_bmi <- brfss %>%
  filter(!is.na(bmi)) %>%
  mutate(당뇨여부 = factor(diabetes, levels = c(0, 1),
                       labels = c("당뇨 없음(0)", "당뇨 있음(1)"))) %>%
  ggplot(aes(x = 당뇨여부, y = bmi, fill = 당뇨여부)) +
  # 바이올린(분포 모양) 위에 상자그림(중앙값·사분위)을 겹쳐 두 집단의 분포 이동을 한눈에 비교
  geom_violin(alpha = 0.3, color = NA) +
  geom_boxplot(width = 0.25, outlier.alpha = 0.05) +
  # coord_cartesian은 데이터를 지우지 않고 화면만 확대한다 (ylim()은 범위 밖 값을 제거해 통계가 바뀜)
  coord_cartesian(ylim = c(12, 60)) +
  labs(
    title = "당뇨 진단 여부에 따른 BMI 분포 비교 (BRFSS)",
    subtitle = paste0("당뇨 없음: 중앙값 ", brfss_bmi_stat$med[1], " (IQR ", brfss_bmi_stat$iqr[1], ", n=", format(brfss_bmi_stat$n[1], big.mark=","), ") | ",
                      "당뇨 있음: 중앙값 ", brfss_bmi_stat$med[2], " (IQR ", brfss_bmi_stat$iqr[2], ", n=", format(brfss_bmi_stat$n[2], big.mark=","), ")"),
    x = "당뇨 진단 응답 여부",
    y = "BMI (kg/m²)",
    caption = "※ 이상치(BMI > 70, 572명)는 데이터에 보존하되 분포 형태 확인을 위해 y축을 12~60 범위로 확대 표시함"
  ) +
  theme_minimal() +
  theme(legend.position = "none")
save_plot(p_brfss_1_bmi, "eda_brfss_1_bmi.png", width = 8, height = 6)

# 4) 시각화 B: 연령대 및 성별에 따른 당뇨 진단 비율
# BRFSS age_group은 1~13 코드 → 실제 연령 구간 라벨로 바꿔 표·그림에 사용
age_labels_brfss <- c("18-24", "25-29", "30-34", "35-39", "40-44", "45-49",
                      "50-54", "55-59", "60-64", "65-69", "70-74", "75-79", "80+")

brfss_age_table <- brfss %>%
  mutate(연령대 = factor(age_group, levels = 1:13, labels = age_labels_brfss)) %>%
  group_by(연령대) %>%
  summarise(
    유효응답자수 = n(),
    당뇨응답수 = sum(diabetes == 1),
    당뇨비율 = round(mean(diabetes) * 100, 2),
    .groups = "drop"
  )
write.csv(brfss_age_table, "results/tables/brfss_age_diabetes_rate.csv", row.names = FALSE)

p_brfss_2_age_sex <- brfss %>%
  mutate(
    연령대 = factor(age_group, levels = 1:13, labels = age_labels_brfss),
    성별 = factor(sex, levels = c(0, 1), labels = c("여성", "남성"))
  ) %>%
  group_by(연령대, 성별) %>%
  summarise(
    n = n(),
    p = mean(diabetes),
    # 95% 신뢰구간: 정규근사(Wald) p ± 1.96·SE. 칸마다 수천 명이라 충분히 정확하며,
    # 0% 아래·100% 위로 넘어가지 않도록 pmax/pmin으로 자른다
    se = sqrt(p * (1 - p) / n),
    당뇨비율 = p * 100,
    ci_low = pmax(0, (p - 1.96 * se) * 100),
    ci_high = pmin(100, (p + 1.96 * se) * 100),
    .groups = "drop"
  ) %>%
  ggplot(aes(x = 연령대, y = 당뇨비율, color = 성별, fill = 성별, group = 성별)) +
  scale_color_manual(values = c("여성" = "#D95F59", "남성" = "#2B5C8F")) +
  scale_fill_manual(values = c("여성" = "#D95F59", "남성" = "#2B5C8F")) +
  geom_ribbon(aes(ymin = ci_low, ymax = ci_high), alpha = 0.15, color = NA) +
  geom_line(linewidth = 1) +
  geom_point(size = 2.2) +
  labs(
    title = "연령대 및 성별에 따른 당뇨 진단 비율 (BRFSS)",
    subtitle = "음영 영역은 각 연령대·성별 표본 크기를 반영한 95% 신뢰구간",
    x = "연령대 (세)",
    y = "당뇨 진단 비율 (%)",
    color = "성별",
    fill = "성별"
  ) +
  theme_minimal() +
  theme(axis.text.x = element_text(angle = 35, hjust = 1))
save_plot(p_brfss_2_age_sex, "eda_brfss_2_age_sex.png", width = 10, height = 6)

# 5) 시각화 C [발표용 핵심]: 주요 건강·생활습관 지표별 당뇨 비율 차이 (덤벨 차트)
# 덤벨 차트: 지표마다 '미해당(0)'과 '해당(1)' 집단의 당뇨 비율을 두 점으로 찍고 선으로 이어
#   두 점 사이 거리(차이 %p)가 클수록 당뇨와 관련이 큰 지표로 읽는다
bin_cols_brfss <- c("high_bp", "high_chol", "diff_walk", "heart_disease_or_attack",
                    "phys_activity", "fruits", "veggies", "hvy_alcohol_consump")

bin_labels_brfss <- c(
  "heart_disease_or_attack" = "심장질환/심근경색 병력",
  "diff_walk"               = "보행·계단 오르기 어려움",
  "high_bp"                 = "고혈압 응답",
  "high_chol"               = "고콜레스테롤 응답",
  "phys_activity"           = "최근 30일 신체활동 있음",
  "hvy_alcohol_consump"     = "과음 (남 주14잔·여 7잔 초과)",
  "veggies"                 = "하루 1회 이상 채소 섭취",
  "fruits"                  = "하루 1회 이상 과일 섭취"
)

brfss_bin_summary <- brfss %>%
  dplyr::select(diabetes, all_of(bin_cols_brfss)) %>%
  pivot_longer(-diabetes, names_to = "지표", values_to = "상태") %>%
  group_by(지표, 상태) %>%
  summarise(당뇨비율 = mean(diabetes) * 100, .groups = "drop") %>%
  # 지표 × 상태(0/1) 긴 표 → 상태_0, 상태_1 두 열로 펼쳐 차이(상태_1 − 상태_0)를 계산
  pivot_wider(names_from = 상태, values_from = 당뇨비율, names_prefix = "상태_") %>%
  mutate(
    차이_pp = 상태_1 - 상태_0,
    지표한글 = bin_labels_brfss[지표],
    차이라벨 = sprintf("%+.1f%%p", 차이_pp)
  ) %>%
  # 차이 크기 순으로 정렬해 그림에서 위쪽일수록 차이가 큰 지표가 오도록 factor 순서 고정
  arrange(abs(차이_pp)) %>%
  mutate(지표한글 = factor(지표한글, levels = 지표한글))

write.csv(brfss_bin_summary, "results/tables/brfss_binary_diff.csv", row.names = FALSE)

brfss_bin_long <- brfss_bin_summary %>%
  dplyr::select(지표한글, 상태_0, 상태_1, 차이_pp, 차이라벨) %>%
  pivot_longer(cols = c(상태_0, 상태_1), names_to = "상태", values_to = "당뇨비율") %>%
  mutate(상태라벨 = ifelse(상태 == "상태_1", "해당(1)", "미해당(0)"))

p_brfss_3_risk_dumbbell <- ggplot() +
  geom_segment(data = brfss_bin_summary,
               aes(x = 상태_0, xend = 상태_1, y = 지표한글, yend = 지표한글),
               color = "grey65", linewidth = 1.2) +
  geom_point(data = brfss_bin_long,
             aes(x = 당뇨비율, y = 지표한글, color = 상태라벨), size = 3.8) +
  geom_text(data = brfss_bin_summary,
            aes(x = pmax(상태_0, 상태_1) + 1.5, y = 지표한글, label = 차이라벨),
            hjust = 0, size = 3.6, fontface = "bold") +
  scale_x_continuous(limits = c(0, 42)) +
  labs(
    title = "어떤 지표에서 두 집단의 당뇨 진단 비율 차이가 가장 컸는가? (BRFSS)",
    subtitle = "우측 수치는 '해당(1) − 미해당(0)' 당뇨 비율 차이(%p)이며, 절댓값 순으로 정렬",
    x = "당뇨 진단 비율 (%)",
    y = NULL,
    color = "지표 상태",
    caption = "※ 주의: 단일 시점 설문 집계로 인과관계를 의미하지 않음(예: 과음의 음(-)의 차이는 진단 후 금주 영향 가능성 포함)"
  ) +
  theme_minimal()
save_plot(p_brfss_3_risk_dumbbell, "eda_brfss_3_risk_dumbbell.png", width = 10, height = 7)


# ==============================================================================
# 2. Mendeley (DiaBD) 데이터셋 탐색 및 시각화
# ==============================================================================
# 1) 기본 구조 및 결측치 확인
dim(mendeley)
colSums(is.na(mendeley))
prop.table(table(mendeley$diabetes)) * 100

# 2) 연속형 변수 요약 (생리학적 불가능값 임시 NA 처리 후 집단별 요약)
# DiaBD 원자료에는 키 1.2m 미만, 체중 25kg 미만, 맥박 30 미만처럼 생리적으로 불가능한 값이 일부 있다.
#   분석본(원값)은 그대로 두고, 요약 계산에서만 NA로 바꿔 평균·표준편차가 왜곡되지 않게 한다
num_vars_mendeley <- c("age", "pulse_rate", "systolic_bp", "diastolic_bp", "glucose", "height", "weight", "bmi")

mendeley_desc <- mendeley %>%
  mutate(
    height     = ifelse(height < 1.2, NA, height),
    weight     = ifelse(weight < 25, NA, weight),
    pulse_rate = ifelse(pulse_rate < 30, NA, pulse_rate)
  ) %>%
  dplyr::select(diabetes, all_of(num_vars_mendeley)) %>%
  pivot_longer(-diabetes, names_to = "변수", values_to = "값") %>%
  group_by(diabetes, 변수) %>%
  summarise(
    n = sum(!is.na(값)),
    결측수 = sum(is.na(값)),
    평균 = round(mean(값, na.rm = TRUE), 2),
    표준편차 = round(sd(값, na.rm = TRUE), 2),
    중앙값 = round(median(값, na.rm = TRUE), 2),
    Q1 = round(quantile(값, 0.25, na.rm = TRUE), 2),
    Q3 = round(quantile(값, 0.75, na.rm = TRUE), 2),
    최소값 = round(min(값, na.rm = TRUE), 2),
    최대값 = round(max(값, na.rm = TRUE), 2),
    .groups = "drop"
  )

print(mendeley_desc, n = 20)
write.csv(mendeley_desc, "results/tables/mendeley_summary_by_diabetes.csv", row.names = FALSE)

# 3) 시각화 A: 당뇨 여부별 BMI 분포 비교
p_mendeley_1_bmi <- mendeley %>%
  filter(!is.na(bmi)) %>%
  mutate(당뇨여부 = factor(diabetes, levels = c(0, 1),
                       labels = c("당뇨 없음(0)", "당뇨 있음(1)"))) %>%
  ggplot(aes(x = 당뇨여부, y = bmi, fill = 당뇨여부)) +
  geom_boxplot(outlier.alpha = 0.25, na.rm = TRUE) +
  labs(
    title = "당뇨 여부에 따른 BMI 분포 비교 (DiaBD)",
    x = "당뇨 여부",
    y = "BMI (kg/m²)"
  ) +
  theme_minimal() +
  theme(legend.position = "none")
save_plot(p_mendeley_1_bmi, "eda_mendeley_1_bmi.png", width = 8, height = 6)

# 4) 시각화 B: 연령대 구간별 당뇨 비율
mendeley_age_table <- mendeley %>%
  mutate(
    연령대구간 = cut(
      age,
      breaks = c(20, 29, 39, 49, 59, 69, 120),
      labels = c("21-29", "30-39", "40-49", "50-59", "60-69", "70+"),
      right = TRUE
    )
  ) %>%
  group_by(연령대구간, .drop = FALSE) %>%
  summarise(
    유효응답자수 = n(),
    당뇨분류수 = sum(diabetes == 1),
    당뇨비율 = round(mean(diabetes) * 100, 2),
    .groups = "drop"
  )
write.csv(mendeley_age_table, "results/tables/mendeley_age_diabetes_rate.csv", row.names = FALSE)

p_mendeley_2_age <- ggplot(mendeley_age_table, aes(x = 연령대구간, y = 당뇨비율, group = 1)) +
  geom_line(linewidth = 1) +
  geom_point(size = 2.5) +
  geom_text(aes(label = paste0(당뇨비율, "%\n(n=", 유효응답자수, ")")), vjust = -0.6, size = 3.2) +
  ylim(0, max(mendeley_age_table$당뇨비율) * 1.25) +
  labs(
    title = "연령대 구간별 당뇨 비율 (DiaBD)",
    x = "연령대 구간 (세)",
    y = "당뇨 비율 (%)"
  ) +
  theme_minimal()
save_plot(p_mendeley_2_age, "eda_mendeley_2_age.png", width = 8, height = 6)

# 5) 시각화 C [발표용 핵심]: 가족력·기저질환·성별 지표별 당뇨 비율 및 95% 신뢰구간
# DiaBD는 BRFSS보다 표본이 작아(5,288명, 당뇨 342명) 집단별 비율의 불확실성이 크다
#   → 막대마다 n과 95% 신뢰구간 오차막대를 함께 표시해 '차이가 확실한지'를 보여 준다
bin_cols_mendeley <- c("hypertensive", "cardiovascular_disease", "stroke",
                       "sex", "family_diabetes", "family_hypertension")

bin_labels_mendeley <- c(
  "family_diabetes"        = "당뇨 가족력",
  "family_hypertension"    = "고혈압 가족력",
  "hypertensive"           = "고혈압",
  "cardiovascular_disease" = "심혈관질환",
  "stroke"                 = "뇌졸중 병력",
  "sex"                    = "성별 (0=여성, 1=남성)"
)

mendeley_bin_summary <- mendeley %>%
  dplyr::select(diabetes, all_of(bin_cols_mendeley)) %>%
  pivot_longer(-diabetes, names_to = "지표", values_to = "상태") %>%
  group_by(지표, 상태) %>%
  summarise(
    n = n(),
    당뇨수 = sum(diabetes == 1),
    p = mean(diabetes),
    se = sqrt(p * (1 - p) / n),
    당뇨비율 = p * 100,
    ci_low = pmax(0, (p - 1.96 * se) * 100),
    ci_high = pmin(100, (p + 1.96 * se) * 100),
    .groups = "drop"
  ) %>%
  mutate(
    지표한글 = bin_labels_mendeley[지표],
    상태라벨 = case_when(
      지표 == "sex" & 상태 == 0 ~ "여성 (0)",
      지표 == "sex" & 상태 == 1 ~ "남성 (1)",
      상태 == 1 ~ "해당 (1)",
      TRUE ~ "미해당 (0)"
    ),
    막대라벨 = sprintf("%.1f%% (n=%d)", 당뇨비율, n)
  )

write.csv(mendeley_bin_summary, "results/tables/mendeley_binary_rate_ci.csv", row.names = FALSE)

p_mendeley_3_risk_ci <- mendeley_bin_summary %>%
  mutate(색상그룹 = paste(지표한글, 상태라벨, sep = "_")) %>%
  ggplot(aes(x = 지표한글, y = 당뇨비율, fill = 색상그룹)) +
  geom_col(position = position_dodge(width = 0.8), width = 0.72) +
  geom_errorbar(aes(ymin = ci_low, ymax = ci_high),
                position = position_dodge(width = 0.8), width = 0.25, color = "grey30") +
  geom_text(aes(y = ci_high + 1.5, label = 막대라벨),
            position = position_dodge(width = 0.8), hjust = 0, size = 3.1) +
  scale_fill_manual(
    values = c(
      "성별 (0=여성, 1=남성)_남성 (1)" = "#2B5C8F",
      "성별 (0=여성, 1=남성)_여성 (0)" = "#D95F59",
      "심혈관질환_해당 (1)"            = "#6A1B9A",
      "심혈관질환_미해당 (0)"          = "#CE93D8",
      "뇌졸중 병력_해당 (1)"           = "#C62828",
      "뇌졸중 병력_미해당 (0)"         = "#EF9A9A",
      "고혈압_해당 (1)"                = "#EF6C00",
      "고혈압_미해당 (0)"              = "#FFCC80",
      "당뇨 가족력_해당 (1)"           = "#2E7D32",
      "당뇨 가족력_미해당 (0)"         = "#A5D6A7",
      "고혈압 가족력_해당 (1)"         = "#00838F",
      "고혈압 가족력_미해당 (0)"       = "#80DEEA"
    )
  ) +
  guides(fill = "none") +
  coord_flip() +
  ylim(0, max(mendeley_bin_summary$ci_high) * 1.45) +
  labs(
    title = "가족력·기저질환·성별에 따른 표본 내 당뇨 비율 및 95% 신뢰구간 (DiaBD)",
    subtitle = "진한 막대는 해당(1), 연한 막대는 미해당(0)을 의미하며 표본 수(n)와 95% 신뢰구간 병기",
    x = NULL,
    y = "당뇨 비율 (%)"
  ) +
  theme_minimal()
save_plot(p_mendeley_3_risk_ci, "eda_mendeley_3_risk_ci.png", width = 10, height = 7)

# 6) 추가 시각화 D: 무작위 혈당 검사(glucose) 분포 비교
#   DiaBD glucose는 공복 여부를 가리지 않은 무작위 1회 측정(mmol/L)이라 Pima의 2시간 부하검사 혈당과 단위·의미가 다르다
p_mendeley_4_glucose <- mendeley %>%
  filter(!is.na(glucose)) %>%
  mutate(당뇨여부 = factor(diabetes, levels = c(0, 1),
                       labels = c("당뇨 없음(0)", "당뇨 있음(1)"))) %>%
  ggplot(aes(x = 당뇨여부, y = glucose, fill = 당뇨여부)) +
  geom_boxplot(outlier.alpha = 0.25, na.rm = TRUE) +
  labs(
    title = "당뇨 여부에 따른 무작위 혈당 검사 분포 비교 (DiaBD)",
    x = "당뇨 여부",
    y = "무작위 혈당 검사 (mmol/L)"
  ) +
  theme_minimal() +
  theme(legend.position = "none")
save_plot(p_mendeley_4_glucose, "eda_mendeley_4_glucose.png", width = 8, height = 6)


# ==============================================================================
# 3. Pima 데이터셋 탐색 및 시각화
# ==============================================================================
# 1) 기본 구조 및 결측치 확인
dim(pima)
colSums(is.na(pima))
prop.table(table(pima$diabetes)) * 100

# 2) 연속형 변수 요약 (당뇨 없음(0) vs 있음(1) 집단별 비교)
#   Pima는 원자료의 0값(혈당·혈압·피부두께·인슐린·BMI)을 전처리에서 결측(NA)으로 바꿨다 → 결측수 열로 확인
num_vars_pima <- c("pregnancies", "glucose_ogtt", "diastolic_bp", "skin_thickness",
                   "insulin_2h", "bmi", "diabetes_pedigree", "age_years")

pima_desc <- pima %>%
  dplyr::select(diabetes, all_of(num_vars_pima)) %>%
  pivot_longer(-diabetes, names_to = "변수", values_to = "값") %>%
  group_by(diabetes, 변수) %>%
  summarise(
    n = sum(!is.na(값)),
    결측수 = sum(is.na(값)),
    평균 = round(mean(값, na.rm = TRUE), 2),
    표준편차 = round(sd(값, na.rm = TRUE), 2),
    중앙값 = round(median(값, na.rm = TRUE), 2),
    Q1 = round(quantile(값, 0.25, na.rm = TRUE), 2),
    Q3 = round(quantile(값, 0.75, na.rm = TRUE), 2),
    최소값 = round(min(값, na.rm = TRUE), 2),
    최대값 = round(max(값, na.rm = TRUE), 2),
    .groups = "drop"
  )

print(pima_desc, n = 20)
write.csv(pima_desc, "results/tables/pima_summary_by_diabetes.csv", row.names = FALSE)

# 3) 시각화 A: 당뇨 여부별 BMI 분포 비교
p_pima_1_bmi <- pima %>%
  filter(!is.na(bmi)) %>%
  mutate(당뇨여부 = factor(diabetes, levels = c(0, 1),
                       labels = c("당뇨 없음(0)", "당뇨 있음(1)"))) %>%
  ggplot(aes(x = 당뇨여부, y = bmi, fill = 당뇨여부)) +
  geom_boxplot(outlier.alpha = 0.35, na.rm = TRUE) +
  labs(
    title = "당뇨 여부에 따른 BMI 분포 비교 (Pima)",
    x = "당뇨 여부",
    y = "BMI (kg/m²)"
  ) +
  theme_minimal() +
  theme(legend.position = "none")
save_plot(p_pima_1_bmi, "eda_pima_1_bmi.png", width = 8, height = 6)

# 4) 시각화 B: 연령대 구간별 당뇨 비율
pima_age_table <- pima %>%
  mutate(
    연령대구간 = cut(
      age_years,
      breaks = c(20, 29, 39, 49, 59, 120),
      labels = c("21-29", "30-39", "40-49", "50-59", "60+"),
      right = TRUE
    )
  ) %>%
  group_by(연령대구간, .drop = FALSE) %>%
  summarise(
    유효응답자수 = n(),
    당뇨분류수 = sum(diabetes == 1),
    당뇨비율 = round(mean(diabetes) * 100, 2),
    .groups = "drop"
  )
write.csv(pima_age_table, "results/tables/pima_age_diabetes_rate.csv", row.names = FALSE)

p_pima_2_age <- ggplot(pima_age_table, aes(x = 연령대구간, y = 당뇨비율, group = 1)) +
  geom_line(linewidth = 1) +
  geom_point(size = 2.5) +
  geom_text(aes(label = paste0(당뇨비율, "%\n(n=", 유효응답자수, ")")), vjust = -0.6, size = 3.2) +
  ylim(0, max(pima_age_table$당뇨비율) * 1.25) +
  labs(
    title = "연령대 구간별 당뇨 비율 (Pima)",
    subtitle = "60+ 구간은 표본 수(n=32)가 적어 변동 폭이 클 수 있음",
    x = "연령대 구간 (세)",
    y = "당뇨 비율 (%)"
  ) +
  theme_minimal()
save_plot(p_pima_2_age, "eda_pima_2_age.png", width = 8, height = 6)

# 5) 시각화 C: 주요 임상·가족력 지표 분포 비교
other_vars_pima <- c("insulin_2h", "diastolic_bp", "pregnancies", "diabetes_pedigree")

pima_facet_labels <- c(
  "insulin_2h"        = "2시간 혈청 인슐린 (μU/mL 추정, n=394)",
  "diastolic_bp"      = "이완기 혈압 (mmHg, n=733)",
  "pregnancies"       = "임신 횟수 (회, n=768)",
  "diabetes_pedigree" = "당뇨 가족력 점수 (연속형, n=768)"
)

p_pima_3_clinical <- pima %>%
  dplyr::select(diabetes, all_of(other_vars_pima)) %>%
  pivot_longer(-diabetes, names_to = "지표", values_to = "값") %>%
  filter(!is.na(값)) %>%
  mutate(
    당뇨여부 = factor(diabetes, levels = c(0, 1), labels = c("당뇨 없음(0)", "당뇨 있음(1)")),
    지표패널 = pima_facet_labels[지표]
  ) %>%
  ggplot(aes(x = 당뇨여부, y = 값, fill = 당뇨여부)) +
  geom_boxplot(outlier.alpha = 0.35, na.rm = TRUE) +
  facet_wrap(~ 지표패널, scales = "free_y", ncol = 2) +
  labs(
    title = "주요 임상·가족력 지표별 당뇨 여부 분포 비교 (Pima)",
    subtitle = "지표별 단위와 결측 규모가 다르므로 패널별 유효 표본 수(n) 병기",
    x = "당뇨 여부",
    y = "측정값"
  ) +
  theme_minimal() +
  theme(legend.position = "none")
save_plot(p_pima_3_clinical, "eda_pima_3_clinical.png", width = 10, height = 7)

# 6) 추가 시각화 D [Pima 발표용 후보]: 2시간 경구당부하 혈당 분포 비교
pima_glu_stat <- pima %>%
  filter(!is.na(glucose_ogtt)) %>%
  group_by(diabetes) %>%
  summarise(n = n(), med = median(glucose_ogtt), iqr = IQR(glucose_ogtt), .groups = "drop")

p_pima_4_glucose_ogtt <- pima %>%
  filter(!is.na(glucose_ogtt)) %>%
  mutate(당뇨여부 = factor(diabetes, levels = c(0, 1),
                       labels = c("당뇨 없음(0)", "당뇨 있음(1)"))) %>%
  ggplot(aes(x = 당뇨여부, y = glucose_ogtt, fill = 당뇨여부)) +
  geom_boxplot(outlier.alpha = 0.35, na.rm = TRUE) +
  labs(
    title = "당뇨 여부에 따른 2시간 경구당부하 혈당 분포 비교 (Pima)",
    subtitle = paste0("당뇨 없음: 중앙값 ", pima_glu_stat$med[1], " (IQR ", pima_glu_stat$iqr[1], ", n=", pima_glu_stat$n[1], ") | ",
                      "당뇨 있음: 중앙값 ", pima_glu_stat$med[2], " (IQR ", pima_glu_stat$iqr[2], ", n=", pima_glu_stat$n[2], ")"),
    x = "당뇨 여부",
    y = "2시간 혈당 (원 척도, mg/dL로 추정)",
    caption = "※ Pima 원본 문서(mlbench)에 혈당 단위가 명시되지 않아 값의 범위로 보아 mg/dL로 추정함"
  ) +
  theme_minimal() +
  theme(legend.position = "none")
save_plot(p_pima_4_glucose_ogtt, "eda_pima_4_glucose_ogtt.png", width = 8, height = 6)
