#   세 번 반복된 요약 코드를 '함수 하나'로 → 수정할 곳이 한 군데로 줄어듦
#   표본이 작은 집단은 Wilson 신뢰구간 → 지금 방식은 n이 작으면 구간이 틀어짐
#   직접 적은 숫자(572명, n=394 등)는 코드로 계산 → 데이터가 바뀌어도 자동으로 맞음
#   기술통계 다음 단계: 검정(p값)과 효과크기 → 수업 필수 범위

source("config/db_connect.R")

# 전처리데이터 불러오기
brfss <- read_ready("brfss_ready")  
mendeley<- read_ready("mendeley_ready")
pima <- read_ready("pima_ready")

library(dplyr)
library(ggplot2)
library(tidyr)

# ==============================================================================
# [0단계] 데이터 불러오기, 패키지 로드 및 결과 저장 폴더 생성
# ==============================================================================

# dir.create("results/tables", recursive = TRUE, showWarnings = FALSE)

# ==============================================================================
# 1. BRFSS 데이터셋 탐색 및 시각화
# ==============================================================================
# 1) 기본 구조 및 타깃 분포 확인
dim(brfss)
str(brfss)
table(brfss$diabetes, useNA = "ifany")
prop.table(table(brfss$diabetes)) * 100

#   참고: gen_hlth, age_group, education, income은 실제 숫자가 아니라 '순서가 있는 번호'입니다.
#   이유: 예를 들어 당뇨군 age_group 평균 9.38은 "평균 나이"가 아니라 번호의 평균이라 해석이 애매합니다(중앙값 10 = 65-69세 구간).
#   방향: 이 네 변수는 표에서 '중앙값·Q1·Q3'를 중심으로 설명하고, 평균은 참고로만 쓰세요.
#         연령은 아래 시각화 B처럼 '구간별 비율'로 보여 주는 것이 더 정확합니다.
# 2) 연속형/일수/순서형 변수 요약 (당뇨 없음(0) vs 있음(1) 집단별 비교)
num_vars_brfss <- c("bmi", "gen_hlth", "ment_hlth", "phys_hlth", "age_group", "education", "income")

#   방향: 이 요약 코드가 BRFSS·DiaBD·Pima에서 세 번 반복됩니다(32행, 194행, 368행). 함수 하나로 만드세요.
#   이유: 같은 코드를 세 번 복사하면, 예를 들어 '사분위범위(IQR)' 열을 추가할 때 세 곳을 다 고쳐야 하고 한 곳을 빠뜨리기 쉽습니다.
#         함수로 만들면 한 곳만 고치면 세 데이터에 똑같이 적용됩니다.
#   예시: (함수 정의는 파일 위쪽에 한 번만 적기)
#     summarise_by_dm <- function(data, vars) {           # data: 데이터, vars: 요약할 변수 이름들
#       data %>%
#         dplyr::select(diabetes, all_of(vars)) %>%
#         mutate(across(all_of(vars), as.numeric)) %>%
#         pivot_longer(-diabetes, names_to = "변수", values_to = "값") %>%
#         group_by(diabetes, 변수) %>%
#         summarise(n = sum(!is.na(값)), 결측수 = sum(is.na(값)),
#                   평균 = round(mean(값, na.rm = TRUE), 2), 표준편차 = round(sd(값, na.rm = TRUE), 2),
#                   중앙값 = round(median(값, na.rm = TRUE), 2),
#                   Q1 = round(quantile(값, 0.25, na.rm = TRUE), 2), Q3 = round(quantile(값, 0.75, na.rm = TRUE), 2),
#                   최소값 = round(min(값, na.rm = TRUE), 2), 최대값 = round(max(값, na.rm = TRUE), 2),
#                   .groups = "drop")
#     }
#     brfss_desc <- summarise_by_dm(brfss, num_vars_brfss)   # 사용할 때는 이 한 줄
#     pima_desc  <- summarise_by_dm(pima,  num_vars_pima)
#   ※ BRFSS에만 있는 '영일_비율_pct'는 함수 밖에서 따로 계산하거나, 함수에 열을 하나 더 추가하면 됩니다.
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


# theme_minimal() 대신 theme_project()를 쓰면 한글 글꼴과 팀 공통 디자인이 적용됩니다.
# 3) 시각화 A: 당뇨 여부별 BMI 분포 비교
brfss_bmi_stat <- brfss %>%
  filter(!is.na(bmi)) %>%
  group_by(diabetes) %>%
  summarise(n = n(), med = median(bmi), iqr = IQR(bmi), .groups = "drop")

brfss %>%
  filter(!is.na(bmi)) %>%
  mutate(당뇨여부 = factor(diabetes, levels = c(0, 1),
                       labels = c("당뇨 없음(0)", "당뇨 있음(1)"))) %>%
  ggplot(aes(x = 당뇨여부, y = bmi, fill = 당뇨여부)) +
  geom_violin(alpha = 0.3, color = NA) +
  geom_boxplot(width = 0.25, outlier.alpha = 0.05) +
  coord_cartesian(ylim = c(12, 60)) +
  labs(
    title = "당뇨 진단 여부에 따른 BMI 분포 비교 (BRFSS)",
    subtitle = paste0("당뇨 없음: 중앙값 ", brfss_bmi_stat$med[1], " (IQR ", brfss_bmi_stat$iqr[1], ", n=", format(brfss_bmi_stat$n[1], big.mark=","), ") | ",
                      "당뇨 있음: 중앙값 ", brfss_bmi_stat$med[2], " (IQR ", brfss_bmi_stat$iqr[2], ", n=", format(brfss_bmi_stat$n[2], big.mark=","), ")"),
    x = "당뇨 진단 응답 여부",
    y = "BMI (kg/m²)",
    #   방향: caption의 '572명'은 직접 적은 숫자입니다. 지금 데이터에서는 실제로 572명이 맞습니다(확인함). 그래도 코드로 계산하세요.
    #   이유: 월요일에 데이터를 추가하거나 전처리가 바뀌면 숫자가 달라지는데, 직접 적은 숫자는 그대로 남아 틀린 그림이 됩니다.
    #   예시:
    #     n_over70 <- sum(brfss$bmi > 70, na.rm = TRUE)
    #     caption = paste0("※ 이상치(BMI > 70, ", format(n_over70, big.mark = ","), "명)는 데이터에 보존하되 ...")
    caption = "※ 이상치(BMI > 70, 572명)는 데이터에 보존하되 분포 형태 확인을 위해 y축을 12~60 범위로 확대 표시함"
  ) +
  theme_minimal() +
  theme(legend.position = "none")

# → 아래 [제안 3] 연령×BMI 히트맵: 이 그림의 '나이 효과'에 BMI를 겹쳐 보는 확장판입니다.
# 4) 시각화 B: 연령대 및 성별에 따른 당뇨 진단 비율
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

brfss %>%
  mutate(
    연령대 = factor(age_group, levels = 1:13, labels = age_labels_brfss),
    성별 = factor(sex, levels = c(0, 1), labels = c("여성", "남성"))
  ) %>%
  group_by(연령대, 성별) %>%
  summarise(
    n = n(),
    p = mean(diabetes),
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

# → 아래 [제안 1] 위험요인 개수, [제안 5] 상대위험(RR): 이 덤벨 차트와 짝을 이루는 그림입니다.
# 5) 시각화 C [발표용 핵심]: 주요 건강·생활습관 지표별 당뇨 비율 차이 (덤벨 차트)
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
  pivot_wider(names_from = 상태, values_from = 당뇨비율, names_prefix = "상태_") %>%
  mutate(
    차이_pp = 상태_1 - 상태_0,
    지표한글 = bin_labels_brfss[지표],
    차이라벨 = sprintf("%+.1f%%p", 차이_pp)
  ) %>%
  arrange(abs(차이_pp)) %>%
  mutate(지표한글 = factor(지표한글, levels = 지표한글))

write.csv(brfss_bin_summary, "results/tables/brfss_binary_diff.csv", row.names = FALSE)

brfss_bin_long <- brfss_bin_summary %>%
  dplyr::select(지표한글, 상태_0, 상태_1, 차이_pp, 차이라벨) %>%
  pivot_longer(cols = c(상태_0, 상태_1), names_to = "상태", values_to = "당뇨비율") %>%
  mutate(상태라벨 = ifelse(상태 == "상태_1", "해당(1)", "미해당(0)"))

#   방향: 점 색을 '해당(1) = 빨강 계열'로 직접 지정하세요.
#   이유: 지금은 ggplot 기본색이라 '미해당(0)'이 빨강, '해당(1)'이 청록입니다. 보는 사람은 보통 빨강을 위험 쪽으로 읽어서 헷갈립니다.
#         팀 공통 색(PAL)을 쓰면 다른 팀원 그림과도 색 의미가 같아집니다.
#   예시: (ggplot 뒤에 한 줄 추가)
#     scale_color_manual(values = c("미해당(0)" = unname(PAL["neg"]), "해당(1)" = unname(PAL["pos"])))
ggplot() +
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


# ==============================================================================
# 2. Mendeley (DiaBD) 데이터셋 탐색 및 시각화
# ==============================================================================
# 1) 기본 구조 및 결측치 확인
dim(mendeley)
colSums(is.na(mendeley))
prop.table(table(mendeley$diabetes)) * 100

# 2) 연속형 변수 요약 (생리학적 불가능값 임시 NA 처리 후 집단별 요약)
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
mendeley %>%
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

#   참고: DiaBD는 50-59세(9.6%)에서 가장 높고 70+(6.9%, n=336)에서 다시 낮아집니다. 21-29세는 1.7%(7명/404명)입니다.
#   방향: 나이가 많을수록 낮아지는 구간은 '표본 구성 때문일 수 있음'으로 설명하고, 신뢰구간을 함께 그리면 좋습니다(아래 Wilson 예시 참고).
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

ggplot(mendeley_age_table, aes(x = 연령대구간, y = 당뇨비율, group = 1)) +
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

#    방향 1: 표본이 작은 집단은 신뢰구간을 'Wilson 방식'으로 바꾸세요.
#   이유: 지금 쓰는 p ± 1.96×se(Wald 방식)는 n이 크면 괜찮지만, n이 작거나 비율이 0·100%에 가까우면 구간이 틀어집니다.
#         예) 뇌졸중 병력(n=20, 당뇨 4명): Wald 2.5~37.5% → Wilson 8.1~41.6%
#             심혈관질환(n=60):            Wald 16.9~39.7% → Wilson 18.5~40.8%
#         Wilson은 0% 아래로 내려가지 않아서 pmax(0, …) 같은 보정도 필요 없습니다. 통계 검증 파일(statistics_validation.R)도 Wilson을 씁니다.
#   예시: (함수는 위쪽에 한 번 정의)
#     wilson_ci <- function(x, n, z = 1.96) {        # x: 당뇨 수, n: 전체 수
#       p <- x / n
#       center <- (p + z^2 / (2 * n)) / (1 + z^2 / n)
#       half   <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / (1 + z^2 / n)
#       cbind(low = (center - half) * 100, high = (center + half) * 100)    # % 단위
#     }
#     # summarise() 안의 se, ci_low, ci_high 대신 summarise 뒤에:
#     mutate(ci_low  = wilson_ci(당뇨수, n)[, "low"],
#            ci_high = wilson_ci(당뇨수, n)[, "high"])
#
#   방향 2: '당뇨 가족력 있음'이 오히려 당뇨 비율이 낮습니다(3.6%, 6/169명 vs 없음 6.6%). 상식과 반대라 꼭 확인
#   이유: 코딩이 뒤바뀌었거나(0/1 의미), 가족력을 아는 사람이 이미 관리 중인 표본 특성일 수 있습니다.
#         통계적으로는 차이가 우연 수준입니다(fisher.test p=0.15). "차이 없음"으로 해석하는 것이 안전합니다.
#   할 일: 코드북에서 family_diabetes의 0/1 의미를 확인하고, 발표에서는 '표본 n=169로 작아 결론 보류'라고 적기.
#
#   방향 3: 성별은 '위험 요인'이 아니라 '집단 구분'이라 다른 지표와 성격이 다릅니다.
#   이유: 부제목의 "진한 막대=해당(1)" 설명이 성별에는 맞지 않습니다. 또 그림을 보면 성별만 막대 위아래 순서가 반대로 나옵니다.
#   예시: 성별은 별도 그림이나 표로 빼고, 나머지는 막대 순서를 고정하세요.
#     ggplot(aes(x = 지표한글, y = 당뇨비율, fill = 색상그룹,
#                group = factor(상태, levels = c(0, 1)))) +   # ← group 추가: 모든 지표에서 '해당(1)'이 위로 통일됨
#
#   방향 4 (다음 단계 검정): 비율 차이가 '우연인지' 확인하려면 카이제곱 검정을 씁니다. 단, 칸의 기대빈도가 5 미만이면 fisher.test를 씁니다.
#   이유: 뇌졸중 병력은 당뇨 칸 기대빈도가 1.3명이라 chisq.test가 "approximation may be incorrect" 경고를 냅니다.
#   예시:
#     tab <- table(mendeley$hypertensive, mendeley$diabetes)
#     chisq.test(tab)$expected                      # 기대빈도 확인 (5 미만 칸이 있는지)
#     ch <- chisq.test(tab); ch$p.value             # 고혈압: p < 0.001
#     sqrt(unname(ch$statistic) / sum(tab))         # 효과크기 Cramér's V (2×2 표): 0.36 → 중간 이상
#     fisher.test(table(mendeley$stroke, mendeley$diabetes))$p.value   # 뇌졸중: p = 0.036
#   효과크기를 같이 쓰는 이유: 표본이 크면 아주 작은 차이도 p < 0.05가 되므로, '얼마나 큰 차이인지'를 따로 보여 줘야 합니다.
# 5) 시각화 C [발표용 핵심]: 가족력·기저질환·성별 지표별 당뇨 비율 및 95% 신뢰구간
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

mendeley_bin_summary %>%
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

#   다음 단계: 혈당 분포 차이는 그림만이 아니라 검정 결과도 함께 적으세요.
#   이유: 상자그림은 '차이가 있어 보인다'까지만 말해 줍니다. 혈당은 한쪽으로 치우친 분포라 t검정보다 윌콕슨 검정이 적합합니다.
#   예시:
#     wilcox.test(glucose ~ diabetes, data = mendeley)$p.value    # p < 0.001 (확인함)
#     # 수업 순서대로 하려면: shapiro.test(정규성) → var.test(등분산) → t.test 또는 wilcox.test
# → 아래 [제안 7] 임상 기준선: DiaBD 무작위 혈당은 11.1 mmol/L 기준선을 그으면 해석이 쉬워집니다.
# 6) 추가 시각화 D: 무작위 혈당 검사(glucose) 분포 비교
mendeley %>%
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


# ==============================================================================
# 3. Pima 데이터셋 탐색 및 시각화
# ==============================================================================
# 1) 기본 구조 및 결측치 확인
dim(pima)
colSums(is.na(pima))
prop.table(table(pima$diabetes)) * 100

# 2) 연속형 변수 요약 (당뇨 없음(0) vs 있음(1) 집단별 비교)
num_vars_pima <- c("pregnancies", "glucose_ogtt", "diastolic_bp", "skin_thickness",
                   "insulin_2h", "bmi", "diabetes_pedigree", "age_years")

#     방향: 위 32행에서 제안한 summarise_by_dm() 함수를 쓰면 이 블록은 한 줄이 됩니다.
#     pima_desc <- summarise_by_dm(pima, num_vars_pima)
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

# → 아래 [제안 2] BMI 구간별 비율: 세 데이터의 BMI 효과를 한 그림에서 비교합니다.
# 3) 시각화 A: 당뇨 여부별 BMI 분포 비교
pima %>%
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

#   참고: 60+ 구간은 당뇨 비율 28.1%(9/32명)이고 Wilson 95% 신뢰구간이 15.6~45.4%로 매우 넓습니다.
#   방향: 부제목에 n=32를 적은 것은 좋습니다. 위 wilson_ci()로 오차막대(geom_errorbar)나 띠(geom_ribbon)를 추가하면
#         "60+에서 떨어지는 것처럼 보이지만 불확실성이 크다"를 그림으로 바로 보여 줄 수 있습니다.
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

ggplot(pima_age_table, aes(x = 연령대구간, y = 당뇨비율, group = 1)) +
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

# → 아래 [제안 6] 효과크기(SMD), [제안 8] 결측 패턴: 이 패널의 변수들을 숫자 하나로 비교·점검합니다.
# 5) 시각화 C: 주요 임상·가족력 지표 분포 비교
other_vars_pima <- c("insulin_2h", "diastolic_bp", "pregnancies", "diabetes_pedigree")

#   방향: 패널 이름의 n=394, n=733도 직접 적은 숫자입니다(현재 값은 정확함). 코드로 계산하세요.
#   이유: 74행 caption과 같은 이유입니다. 결측 처리 기준이 바뀌면 n이 바뀝니다.
#   예시:
#     base_lab <- c(insulin_2h = "2시간 혈청 인슐린 (μU/mL 추정)", diastolic_bp = "이완기 혈압 (mmHg)",
#                   pregnancies = "임신 횟수 (회)", diabetes_pedigree = "당뇨 가족력 점수 (연속형)")
#     pima_n <- colSums(!is.na(pima[names(base_lab)]))     # 변수별 결측 아닌 개수
#     pima_facet_labels <- setNames(sprintf("%s, n=%d", base_lab, pima_n[names(base_lab)]), names(base_lab))
pima_facet_labels <- c(
  "insulin_2h"        = "2시간 혈청 인슐린 (μU/mL 추정, n=394)",
  "diastolic_bp"      = "이완기 혈압 (mmHg, n=733)",
  "pregnancies"       = "임신 횟수 (회, n=768)",
  "diabetes_pedigree" = "당뇨 가족력 점수 (연속형, n=768)"
)

pima %>%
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

# → 아래 [제안 7] 임상 기준선: OGTT 140·200 mg/dL 기준선을 그으면 '왜 혈당이 핵심인지'가 바로 보입니다.
# 6) 추가 시각화 D [Pima 발표용 후보]: 2시간 경구당부하 혈당 분포 비교
pima_glu_stat <- pima %>%
  filter(!is.na(glucose_ogtt)) %>%
  group_by(diabetes) %>%
  summarise(n = n(), med = median(glucose_ogtt), iqr = IQR(glucose_ogtt), .groups = "drop")

pima %>%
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

# ==============================================================================
# 정리 · 다음 할 일 (12/6 작업 기준)
# ==============================================================================
# 1. (저장, 함수화, Wilson, 숫자 자동화)를 반영한 뒤 'R 재시작 → 처음부터 실행'으로 오류가 없는지 확인하세요.
#    이유: 실행하면서 만든 객체가 남아 있으면 내 컴퓨터에서만 돌아가는 코드가 되기 쉽습니다.
#  
# 2. 발표에 쓸 그림 후보: BRFSS 덤벨 차트(시각화 C), 연령·성별 비율(B), DiaBD 지표별 비율(C), Pima 혈당(D).
#    그림마다 "한 문장 결론"을 메모해 두면 12/7 결과 취합이 빨라집니다.
#    예) "심장질환 병력이 있으면 당뇨 비율이 21.8%p 높다 (BRFSS, 단면 설문이라 인과 아님)

# ==============================================================================
# [앞으로 할 작업] 추가 시각화 · 보여 주면 좋은 지표 (12/5 작성)
# ==============================================================================
# 아래 예시 코드는 모두 실제 데이터로 실행해 확인했습니다. 결과 수치도 실행 결과입니다(12/7 검산 때 대조용).
# 예시는 이 파일에 이미 있는 패키지(dplyr, ggplot2, tidyr)만 씁니다. 다른 파일을 source()할 필요가 없습니다.
#
# ------------------------------------------------------------------------------
# [준비 0] 색 2개와 그림 폴더 — 파일 위쪽(library 아래)에 한 번만
# ------------------------------------------------------------------------------
#   이유: 색을 변수로 정해 두면 모든 그림에서 '당뇨·해당 = 빨강, 비당뇨·미해당 = 회청색'으로 의미가 통일됩니다.
#         그림 폴더가 없으면 ggsave()가 "cannot open file" 오류를 냅니다.
#   예시:
#     COL_POS <- "#C0392B"     # 당뇨 / 해당(1)
#     COL_NEG <- "#8C9BB5"     # 당뇨 아님 / 미해당(0)
#     dir.create("results/figures", recursive = TRUE, showWarnings = FALSE)
#   그림 저장은 매번 아래 한 줄입니다(bg = "white": 배경이 투명해지는 것 방지).
#     ggsave("results/figures/파일이름.png", 그림변수, width = 9, height = 5.5, dpi = 180, bg = "white")
#   ※ 저장한 PNG에서 한글이 □□로 깨지면 theme_minimal() 대신 theme_minimal(base_family = "Malgun Gothic")
#      (맥은 "AppleGothic")을 쓰세요. 화면에서는 멀쩡해도 파일 저장 때만 깨지는 경우가 있습니다.
#
# ------------------------------------------------------------------------------
# [준비 1] 공통 도구 2개: wilson_ci(), rate_table()  ← 아래 제안 대부분이 이 두 함수만으로 만들어집니다
# ------------------------------------------------------------------------------
#   이유: 지금 코드는 '집단별 당뇨 비율 + 신뢰구간' 계산을 그림마다 새로 적습니다.
#         rate_table()은 "어떤 변수로 나눠서 비율을 구할지"만 넣으면 n, 당뇨수, 비율, Wilson 95% 신뢰구간을 한 번에 돌려줍니다.
#   예시:
#     wilson_ci <- function(x, n, z = 1.96) {
#       p <- x / n
#       center <- (p + z^2 / (2 * n)) / (1 + z^2 / n)
#       half   <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / (1 + z^2 / n)
#       cbind(low = (center - half) * 100, high = (center + half) * 100)
#     }
#     rate_table <- function(data, group_var) {            # group_var: 나눌 기준 변수(따옴표 없이)
#       data %>%
#         group_by({{ group_var }}) %>%                     # {{ }}: 함수 밖에서 받은 변수 이름을 그대로 쓰는 문법
#         summarise(n = n(), 당뇨수 = sum(diabetes == 1), .groups = "drop") %>%
#         mutate(당뇨비율 = 당뇨수 / n * 100,
#                ci_low  = wilson_ci(당뇨수, n)[, "low"],
#                ci_high = wilson_ci(당뇨수, n)[, "high"])
#     }
#     rate_table(brfss, gen_hlth)        # 사용 예: 주관적 건강 단계별 당뇨 비율
#
# ------------------------------------------------------------------------------
# [제안 1] ★ 위험요인 '개수'별 당뇨 비율 (BRFSS) — 발표 핵심 후보 1순위
# ------------------------------------------------------------------------------
#   왜 좋은가: 덤벨 차트는 요인을 하나씩 따로 보여 줍니다. 실제 사람은 여러 요인을 동시에 가지고 있으므로,
#             "몇 개를 가졌는가"로 묶으면 위험이 쌓이는 모습(용량-반응 관계)이 한 장에 보입니다. 청중이 가장 이해하기 쉬운 그림입니다.
#   결과: 0개 2.3% → 1개 7.2% → 2개 17.1% → 3개 30.4% → 4개 45.9% → 5개 59.2% (0개 대비 약 26배)
#   예시:
#     risk_tbl <- brfss %>%
#       mutate(위험요인수 = high_bp + high_chol + heart_disease_or_attack + diff_walk + (bmi >= 30)) %>%   # TRUE는 1로 더해짐
#       rate_table(위험요인수)
#     p_risk <- ggplot(risk_tbl, aes(factor(위험요인수), 당뇨비율)) +
#       geom_col(fill = COL_POS, width = 0.7) +
#       geom_errorbar(aes(ymin = ci_low, ymax = ci_high), width = 0.2) +
#       geom_text(aes(label = sprintf("%.1f%%\nn=%s", 당뇨비율, format(n, big.mark = ",", trim = TRUE))), vjust = -0.8, size = 3.2) +
#       scale_y_continuous(expand = expansion(mult = c(0, 0.2))) +      # 막대 위 글자가 잘리지 않게 여백
#       labs(title = "위험요인이 많을수록 당뇨 비율이 계단식으로 증가 (BRFSS)",
#            x = "위험요인 개수 (고혈압·고콜레스테롤·심장질환·보행 어려움·비만)", y = "당뇨 비율 (%)") +
#       theme_minimal()
#     ggsave("results/figures/d10_risk_count.png", p_risk, width = 9, height = 5.5, dpi = 180, bg = "white")
#   주의: 5개 요인은 '설명용 묶음'입니다. 점수표(진단 도구)처럼 말하지 말고 "많이 가질수록 비율이 높다"까지만 해석하세요.
#
# ------------------------------------------------------------------------------
# [제안 2] ★ BMI 구간별 당뇨 비율 — BRFSS 단독 + 세 데이터 비교
# ------------------------------------------------------------------------------
#   왜 좋은가: 지금 BMI 상자그림은 "당뇨군 BMI가 높다"까지만 보여 줍니다. 구간별 비율로 바꾸면
#             "BMI가 몇 이상부터 위험이 얼마나 커지는가"라는 질문에 답할 수 있습니다.
#   결과(BRFSS, WHO 기준): 18.5-24.9 5.8% → 25-29.9 11.6% → 30-34.9 19.7% → 35-39.9 28.3% → 40+ 34.6%
#   세 데이터 비교(BMI <25 → 35+): BRFSS 5.7% → 30.8%, Pima 6.6% → 47.6%, DiaBD 5.3% → 15.7%
#     → DiaBD는 30-34.9 구간이 8.5%로 오히려 낮고 n=188로 작습니다. 방글라데시 표본이라 BMI <25가 79%(4,178/5,288)입니다.
#       아시아인은 같은 BMI에서도 위험이 높아 WHO 아시아 기준(23 / 27.5)을 쓰기도 합니다. 발표에서 '인구 차이'로 한 줄 언급하면 좋습니다.
#   예시:
#     bmi_band <- function(b) cut(b, c(0, 25, 30, 35, Inf), right = FALSE, labels = c("<25", "25-29.9", "30-34.9", "35+"))
#     bmi_cmp <- bind_rows(
#       brfss    %>% transmute(데이터 = "BRFSS", diabetes, BMI구간 = bmi_band(bmi)),
#       mendeley %>% transmute(데이터 = "DiaBD", diabetes, BMI구간 = bmi_band(bmi)),
#       pima     %>% transmute(데이터 = "Pima",  diabetes, BMI구간 = bmi_band(bmi))) %>%
#       filter(!is.na(BMI구간)) %>%
#       group_by(데이터) %>% group_modify(~ rate_table(.x, BMI구간)) %>% ungroup()   # 데이터별로 rate_table 적용
#     p_bmi_cmp <- ggplot(bmi_cmp, aes(BMI구간, 당뇨비율, color = 데이터, group = 데이터)) +
#       geom_ribbon(aes(ymin = ci_low, ymax = ci_high, fill = 데이터), alpha = 0.12, color = NA) +
#       geom_line(linewidth = 1) + geom_point(size = 2.5) +
#       labs(title = "세 데이터 모두 BMI가 높을수록 당뇨 비율 증가 (기울기는 인구마다 다름)",
#            x = "BMI 구간 (kg/m²)", y = "당뇨 비율 (%)", color = NULL, fill = NULL) +
#       theme_minimal()
#     ggsave("results/figures/d11_bmi_3datasets.png", p_bmi_cmp, width = 9, height = 5.5, dpi = 180, bg = "white")
#   왜 세 데이터를 한 그림에: 데이터 세 개를 쓴 프로젝트의 장점은 "같은 경향이 다른 인구에서도 보이는가"를 확인할 수 있다는 점입니다.
#
# ------------------------------------------------------------------------------
# [제안 3] ★ 연령 × BMI 히트맵 (BRFSS)
# ------------------------------------------------------------------------------
#   왜 좋은가: 나이와 BMI는 둘 다 강한 요인인데 따로 그리면 '둘이 겹칠 때 얼마나 커지는지'가 안 보입니다.
#             색 칸 하나하나에 비율과 n을 적으면 표와 그림을 동시에 보여 주는 효과가 있습니다.
#   결과: 18-44세·BMI<25 1.3% ↔ 65+·BMI 35+ 43.6% (약 33배). 같은 BMI 35+라도 18-44세 12.4% vs 65+ 43.6%
#   예시:
#     age3 <- function(a) cut(a, c(0, 5, 9, 13), labels = c("18-44", "45-64", "65+"))   # age_group 1-5 / 6-9 / 10-13
#     heat_tbl <- brfss %>%
#       mutate(연령 = age3(age_group),
#              BMI구간 = cut(bmi, c(0, 25, 30, 35, Inf), right = FALSE, labels = c("<25", "25-29.9", "30-34.9", "35+"))) %>%
#       group_by(연령, BMI구간) %>%
#       summarise(n = n(), 당뇨비율 = mean(diabetes) * 100, .groups = "drop")
#     p_heat <- ggplot(heat_tbl, aes(BMI구간, 연령, fill = 당뇨비율)) +
#       geom_tile(color = "white") +
#       geom_text(aes(label = sprintf("%.1f%%\n(n=%s)", 당뇨비율, format(n, big.mark = ",", trim = TRUE)))) +
#       scale_fill_gradient(low = "#FBE9E7", high = COL_POS) +
#       labs(title = "나이와 BMI가 겹치면 당뇨 비율이 크게 증가 (BRFSS)", x = "BMI 구간", y = "연령", fill = "당뇨 비율(%)") +
#       theme_minimal()
#     ggsave("results/figures/d12_age_bmi_heatmap.png", p_heat, width = 9, height = 5.5, dpi = 180, bg = "white")
#   주의: age_group 번호 10은 65-69세입니다. 구간 경계를 c(0, 5, 10, 13)으로 잘못 적으면 65-69세가 45-64에 들어가니 꼭 확인하세요.
#
# ------------------------------------------------------------------------------
# [제안 4] 주관적 건강·소득·교육 단계별 당뇨 비율 (BRFSS, 3칸 패널)
# ------------------------------------------------------------------------------
#   왜 좋은가: 순서형 변수는 평균(9.38 같은 번호 평균) 대신 '단계별 비율'로 보여 줘야 의미가 살아납니다(위 순서형 변수 주석의 해결책).
#   결과: 주관적 건강 1단계 2.5% → 5단계 39.0% / 소득 최저(1) 25.1% → 최고(8) 8.1% / 교육 2단계 30.5% → 최고(6) 9.8%
#     → 소득·교육이 낮을수록 당뇨 비율이 높습니다(사회경제적 격차). 의료 데이터 발표에서 좋은 해석 포인트입니다.
#     → 교육 1단계는 n=172뿐이라 신뢰구간이 21.2~34.4%로 넓습니다. 띠를 같이 그리면 저절로 드러납니다.
#   예시:
#     grad <- bind_rows(
#       rate_table(brfss, gen_hlth)  %>% transmute(구분 = "주관적 건강 (1=매우 좋음 → 5=나쁨)", 단계 = gen_hlth,  당뇨비율, ci_low, ci_high),
#       rate_table(brfss, income)    %>% transmute(구분 = "소득 (1=최저 → 8=최고)",            단계 = income,    당뇨비율, ci_low, ci_high),
#       rate_table(brfss, education) %>% transmute(구분 = "교육 (1=최저 → 6=최고)",            단계 = education, 당뇨비율, ci_low, ci_high))
#     p_grad <- ggplot(grad, aes(단계, 당뇨비율)) +
#       geom_ribbon(aes(ymin = ci_low, ymax = ci_high), fill = COL_POS, alpha = 0.15) +
#       geom_line(color = COL_POS, linewidth = 1) + geom_point(color = COL_POS, size = 2.5) +
#       scale_x_continuous(breaks = 1:8) +
#       facet_wrap(~ 구분, scales = "free_x") +          # 세 그림을 한 줄로, x축 범위는 각자
#       labs(title = "건강 인식과 사회경제적 수준에 따른 당뇨 비율 (BRFSS)", x = "단계", y = "당뇨 비율 (%)") +
#       theme_minimal()
#     ggsave("results/figures/d13_gradients.png", p_grad, width = 11, height = 4.5, dpi = 180, bg = "white")
#   주의: 주관적 건강은 당뇨 '때문에' 나빠졌을 수도 있습니다(역인과). "관련 있다"로만 해석하세요.
#
# ------------------------------------------------------------------------------
# [제안 5] ★ 상대위험(RR) 포레스트 그림 — 덤벨 차트의 %p를 '몇 배'로 바꿔 보기
# ------------------------------------------------------------------------------
#   왜 좋은가: %p 차이는 기준 비율이 다르면 비교가 어렵습니다. RR(상대위험) = 해당 집단 비율 ÷ 미해당 집단 비율은
#             "고혈압이 있으면 당뇨 비율이 4.1배"처럼 말하기 쉽고, 1보다 작으면 '낮은 쪽'이라 방향도 한눈에 보입니다.
#   결과: 고혈압 4.11배, 보행 어려움 2.96, 고콜레스테롤 2.80, 심장질환 2.79, 뇌졸중 2.43, 흡연 1.36
#         / 신체활동 0.55, 과음 0.40 (과음 0.40은 역인과 가능성 — 덤벨 차트 caption과 같은 주의)
#   예시:
#     rr_tbl <- brfss %>%
#       dplyr::select(diabetes, high_bp, high_chol, heart_disease_or_attack, diff_walk, stroke, smoker,
#                     phys_activity, hvy_alcohol_consump, veggies, fruits) %>%
#       pivot_longer(-diabetes, names_to = "지표", values_to = "상태") %>%
#       group_by(지표) %>%
#       summarise(a = sum(상태 == 1 & diabetes == 1), n1 = sum(상태 == 1),     # 해당 집단의 당뇨 수 / 인원
#                 c = sum(상태 == 0 & diabetes == 1), n0 = sum(상태 == 0),     # 미해당 집단의 당뇨 수 / 인원
#                 .groups = "drop") %>%
#       mutate(RR = (a / n1) / (c / n0),
#              se = sqrt(1/a - 1/n1 + 1/c - 1/n0),                           # log(RR)의 표준오차
#              RR_low = exp(log(RR) - 1.96 * se), RR_high = exp(log(RR) + 1.96 * se))
#     p_rr <- ggplot(rr_tbl, aes(RR, reorder(지표, RR))) +
#       geom_vline(xintercept = 1, linetype = 2) +                           # 1 = 차이 없음
#       geom_errorbarh(aes(xmin = RR_low, xmax = RR_high), height = 0.2) +
#       geom_point(size = 3, color = COL_POS) +
#       scale_x_log10() +                                                    # 2배와 0.5배가 같은 거리로 보이게 로그축
#       labs(title = "지표별 당뇨 상대위험 (BRFSS, 95% 신뢰구간)", x = "상대위험 RR (로그축)", y = NULL) +
#       theme_minimal()
#     ggsave("results/figures/d14_relative_risk.png", p_rr, width = 9, height = 5.5, dpi = 180, bg = "white")
#   지표 이름은 덤벨 차트의 bin_labels_brfss로 바꿔 쓰면 됩니다(stroke·smoker는 한글 이름 추가 필요).
#
# ------------------------------------------------------------------------------
# [제안 6] 효과크기(SMD) 순위 — "어떤 수치가 당뇨군을 가장 잘 가르나" (세 데이터 공통)
# ------------------------------------------------------------------------------
#   왜 좋은가: 변수마다 단위가 달라서(mg/dL, mmHg, 회) 평균 차이를 직접 비교할 수 없습니다.
#             SMD = (당뇨군 평균 − 비당뇨군 평균) ÷ 두 집단 표준편차의 평균 으로 바꾸면 단위 없이 크기를 비교할 수 있습니다.
#             기준: 0.2 작음 / 0.5 중간 / 0.8 큼.
#   결과: Pima 혈당 1.16, DiaBD 혈당 0.87 (둘만 '큼') → Pima BMI 0.69, Pima 인슐린 0.65, DiaBD 혈압 0.63, BRFSS BMI 0.62 …
#     → 세 데이터 모두 '혈당'이 압도적입니다. BRFSS에는 혈당이 없다는 점이 모델 AUC 0.83 한계의 이유이고,
#       월요일에 '새 데이터 추가'로 한계를 개선한다는 계획의 근거로 바로 쓸 수 있습니다.
#   예시:
#     smd <- function(x, y) {
#       x1 <- x[y == 1]; x0 <- x[y == 0]
#       (mean(x1, na.rm = TRUE) - mean(x0, na.rm = TRUE)) / sqrt((var(x1, na.rm = TRUE) + var(x0, na.rm = TRUE)) / 2)
#     }
#     smd_table <- function(data, vars, name) {
#       tibble(데이터 = name, 변수 = vars, SMD = sapply(vars, function(v) smd(data[[v]], data$diabetes)))
#     }
#     d_smd <- bind_rows(
#       smd_table(pima,     c("glucose_ogtt", "bmi", "insulin_2h", "age_years", "pregnancies", "diabetes_pedigree", "diastolic_bp"), "Pima"),
#       smd_table(mendeley, c("glucose", "systolic_bp", "diastolic_bp", "bmi", "age", "pulse_rate"), "DiaBD"),
#       smd_table(brfss,    c("bmi", "age_group", "phys_hlth", "ment_hlth"), "BRFSS"))
#     p_smd <- ggplot(d_smd, aes(SMD, reorder(paste0(변수, " (", 데이터, ")"), SMD), fill = 데이터)) +
#       geom_col(width = 0.7) +
#       geom_vline(xintercept = c(0.2, 0.5, 0.8), linetype = 3, color = "grey50") +
#       labs(title = "당뇨군과 비당뇨군을 가장 크게 가르는 수치 변수",
#            subtitle = "점선: 0.2 작음 · 0.5 중간 · 0.8 큼", x = "표준화 평균차 (SMD)", y = NULL) +
#       theme_minimal()
#     ggsave("results/figures/d15_effect_size.png", p_smd, width = 9, height = 6, dpi = 180, bg = "white")
#   주의: DiaBD 키·체중·맥박의 불가능값(DiaBD 요약표와 같은 기준)을 NA로 바꾼 뒤 계산하면 더 정확합니다. 순서형(age_group)은 참고용입니다.
#
# ------------------------------------------------------------------------------
# [제안 7] 임상 기준선을 그은 혈당 분포 (Pima OGTT, DiaBD 무작위 혈당)
# ------------------------------------------------------------------------------
#   왜 좋은가: 상자그림에 '진단 기준선'을 그으면 의료 데이터다운 해석이 가능합니다.
#     · OGTT 2시간 혈당: 140 mg/dL 이상 내당능장애, 200 이상 당뇨 기준
#     · 무작위 혈당: 11.1 mmol/L(=200 mg/dL) 이상이면 당뇨 의심 기준
#   결과: Pima <100 7.3% → 100-139 31.3% → 140-199 68.5%
#         (Pima 혈당 최댓값이 199라 200 이상 구간은 없습니다. 원자료가 그렇게 기록돼 있다는 점을 언급하세요.)
#         DiaBD <7.8 3.2% → 7.8-11.0 6.9% → 11.1 이상 35.8% (11.1 기준을 넘어도 64%는 당뇨 아님 → 무작위 혈당 1회만으로는 한계)
#   예시: (밀도곡선 + 기준선)
#     p_glu <- pima %>%
#       filter(!is.na(glucose_ogtt)) %>%
#       mutate(당뇨 = factor(diabetes, levels = c(0, 1), labels = c("당뇨 아님", "당뇨"))) %>%
#       ggplot(aes(glucose_ogtt, fill = 당뇨)) +
#       geom_density(alpha = 0.45, color = NA) +                  # 상자그림보다 분포가 겹치는 정도가 잘 보임
#       geom_vline(xintercept = c(140, 200), linetype = 2) +
#       annotate("text", x = c(140, 200), y = Inf, label = c("140 내당능장애", "200 당뇨 기준"), vjust = 1.5, hjust = c(-0.05, 1.05), size = 3.2) +   # 200 글자는 선 왼쪽에
#       scale_fill_manual(values = c("당뇨 아님" = COL_NEG, "당뇨" = COL_POS)) +
#       labs(title = "OGTT 2시간 혈당 분포와 임상 기준선 (Pima)", x = "2시간 혈당 (mg/dL 추정)", y = "밀도", fill = NULL) +
#       theme_minimal()
#     ggsave("results/figures/d16_glucose_cutoff.png", p_glu, width = 9, height = 5.5, dpi = 180, bg = "white")
#     # 구간별 비율 표:  pima %>% filter(!is.na(glucose_ogtt)) %>%
#     #   mutate(혈당구간 = cut(glucose_ogtt, c(0, 100, 140, 200), right = FALSE)) %>% rate_table(혈당구간)
#
# ------------------------------------------------------------------------------
# [제안 8] 결측 패턴 점검 (Pima 인슐린·피부두께)
# ------------------------------------------------------------------------------
#   왜 좋은가: 인슐린은 768명 중 374명(49%)이 결측입니다. "결측인 사람이 당뇨가 더 많은가?"를 확인해야
#             결측을 빼고 분석해도 결론이 치우치지 않는다고 말할 수 있습니다.
#   결과: 인슐린 결측 36.9% vs 측정 33.0% / 피부두께 결측 38.8% vs 측정 33.3% → 신뢰구간이 겹쳐 큰 차이 없음
#   예시:
#     pima %>% mutate(인슐린결측 = is.na(insulin_2h)) %>% rate_table(인슐린결측)
#   발표 문장 예: "인슐린 결측 여부에 따른 당뇨 비율 차이가 작아(36.9% vs 33.0%) 결측으로 인한 치우침은 크지 않다고 판단"
#
# ------------------------------------------------------------------------------
# [정리] 지표별로 '언제 무엇을 보여 줄지'
# ------------------------------------------------------------------------------
#   · n(표본 수)        : 모든 비율 옆에 항상. 작은 집단(n<100)은 해석을 보류한다는 근거
#   · 비율 + Wilson CI  : 집단별 당뇨 비율 (제안 1~4, 7, 8)
#   · %p 차이           : 덤벨 차트처럼 '얼마나 더 많은가' (절대 차이)
#   · RR(배수)          : '몇 배인가' (상대 차이, 제안 5) — %p와 RR을 같이 쓰면 설명이 탄탄해집니다
#   · SMD               : 단위가 다른 수치 변수 비교 (제안 6)
#   · 모든 그림 공통    : 단면 설문·관찰 자료라 인과 아님 / 제목은 '결론 문장'으로 (예: "위험요인이 많을수록 …")
#
# ------------------------------------------------------------------------------
# [일정] 12/6 → 12/7
# ------------------------------------------------------------------------------
#   12/6 오전 : 기존 정리(그림 저장·함수화·Wilson·숫자 자동화) → R 재시작 후 처음부터 실행 확인
#   12/6 오후 : 제안 1, 2, 3, 5 (발표 핵심 후보) → 여유가 있으면 4, 6, 7, 8
#   12/7      : 위에 적은 결과 수치와 내 실행 결과를 대조(검산), 그림마다 한 문장 결론 정리
#   발표 추천 흐름: 덤벨(요인별) → RR(몇 배) → 위험요인 개수(쌓이면) → 연령×BMI 히트맵 → 세 데이터 BMI 비교 → SMD(혈당이 핵심 → 한계와 개선 방향)