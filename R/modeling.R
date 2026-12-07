# ==================================================
# 모델링 (모델 담당) — BRFSS 당뇨 분류   [v2: 리뷰 반영]
# 저장소 루트에서:  Rscript R/modeling.R   (개인 CSV: READY_FROM=csv Rscript R/modeling.R)
# 결과: results/tables/*.csv, results/figures/*.png (Git 제외). 전체 실행 약 6~8분.
# --------------------------------------------------
# v1 리뷰([오류]·[권장]) 반영 — 팀 정리본 (2026-12-06)
#   1. 중복 제거: 예전 로지스틱 블록 삭제, 임계값 탐색 1회, 중복 출력·저장 정리
#   2. 새 R 세션에서 처음부터 끝까지 실행: 패키지 로드, diabetes factor 변환,
#      미정의 객체(baseline_result 등) 생성, evaluate_model()을 먼저 정의
#   3. 고정 임계값을 F1 최대와 PR 균형 임계값의 중간값으로 자동 계산,
#      Fit/Validation 그룹 겹침 stopifnot 검증, 그림·비교표 파일 저장
# 정리본에 단 추가 리뷰(①~⑧) 반영
#   ① Test 최종 평가 (Validation에서 고른 모델·임계값을 Test에 한 번만 적용)
#   ② Random Forest (클래스 균형 추출)        ③ Decision Tree 불균형 보정 (prior 50:50)
#   ④ 목적 기반 임계값 (재현율 80%)           ⑤ 같은 임계값 규칙으로 모든 모델 비교표
#   ⑥ 확률 보정(Calibration) 확인              ⑦ Gradient Boosting + 순위 평균 앙상블
#   ⑧ 한계와 개선 방향은 파일 끝 주석과 README에 정리
# 그 밖의 변경
#   - 패키지 자동 설치 제거 (install_packages.R에서 설치), PRROC 대신 R/metrics.R의 pr_auc() 사용
#     (Average Precision, 단위 테스트로 검증. PRROC의 보간 적분값과 소수 셋째 자리에서 다를 수 있음)
#   - base 그래프·트리 그림을 파일로 저장 (Rscript 실행 시에도 결과가 남도록)
# ==================================================


# ==================================================
# 1. 패키지 호출 및 환경 설정
# ==================================================


# ==================================================
# 1. 패키지 호출 및 환경 설정
# ==================================================

# 설치는 install_packages.R에서 한 번만 한다 (스크립트 안에서 자동 설치하지 않음)
for (pkg in c("dplyr", "ggplot2", "caret", "pROC", "rpart", "randomForest", "gbm")) {
  if (!requireNamespace(pkg, quietly = TRUE)) {
    stop("패키지가 없습니다: ", pkg, ". source(\"install_packages.R\")를 먼저 실행하세요.")
  }
}
suppressPackageStartupMessages({
  library(dplyr)
  library(ggplot2)
  library(caret)
  library(rpart)
})
# library(randomForest)는 ggplot2::margin()을 가리므로 randomForest::로 직접 호출한다
source("R/metrics.R", encoding = "UTF-8")   # pr_auc(): PR-AUC(Average Precision), 단위 테스트로 검증

set.seed(42)

# 결과 저장 폴더
dir.create("results/tables", recursive = TRUE, showWarnings = FALSE)
dir.create("results/figures", recursive = TRUE, showWarnings = FALSE)


# ==================================================
# 2. 데이터 불러오기
# ==================================================
source("config/db_connect.R")

# 공용 DB에서 BRFSS 데이터 불러오기
brfss <- read_ready("brfss_ready", from = Sys.getenv("READY_FROM", "db"))
# CSV로 불러올 경우
# brfss <- read_ready("brfss_ready", from = "csv")

# 데이터 구조 및 결측치 확인
dim(brfss)
colSums(is.na(brfss))

# 목표 변수 분포 확인
table(brfss$diabetes)
prop.table(table(brfss$diabetes))


# ==================================================
# 3. Train / Test 분할
# ==================================================
parts <- split_ready(brfss)

train <- parts$train
test  <- parts$test

# 기존 분할 검증
stopifnot(
  nrow(train) == 174334L,
  nrow(test)  == 74715L
)

# 클래스 비율 확인
prop.table(table(train$diabetes))
prop.table(table(test$diabetes))

# 관리용 컬럼 제거 확인
colnames(train)


# ==================================================
# 4. 자료형 변환
# ==================================================

# 그룹 분할에 사용할 원본 값 보존
train_numeric <- train

# 이진형 설명 변수
binary_cols <- c(
  "high_bp",
  "high_chol",
  "chol_check",
  "smoker",
  "stroke",
  "heart_disease_or_attack",
  "phys_activity",
  "fruits",
  "veggies",
  "hvy_alcohol_consump",
  "any_healthcare",
  "no_doc_bc_cost",
  "diff_walk",
  "sex"
)

# 순서형 설명 변수
ordinal_cols <- c(
  "gen_hlth",
  "age_group",
  "education",
  "income"
)

# 수치형 설명 변수
numeric_cols <- c(
  "bmi",
  "ment_hlth",
  "phys_hlth"
)

# 범주형 변수 목록
factor_cols <- c(binary_cols, ordinal_cols)

# 필요한 변수 존재 여부 확인
stopifnot(
  all(factor_cols %in% names(train)),
  all(numeric_cols %in% names(train))
)

# 목표 변수: 0 = 당뇨 없음, 1 = 당뇨 (양성 클래스 "1")
train$diabetes <- factor(train$diabetes, levels = c(0, 1))
test$diabetes  <- factor(test$diabetes,  levels = c(0, 1))

# Train 기준 factor 변환 (Test에도 같은 수준 적용)
for (col in factor_cols) {
  train[[col]] <- factor(train[[col]])
  test[[col]]  <- factor(test[[col]], levels = levels(train[[col]]))
}

# 자료형 변환 이후 결측값 검증
stopifnot(
  sum(is.na(train)) == 0,
  sum(is.na(test))  == 0
)


# ==================================================
# 5. Train 내부 검증 데이터 구성
# ==================================================

set.seed(42)

# 원래 변수값을 이용한 완전 동일 행 그룹화
group_id <- do.call(
  paste,
  c(train_numeric, sep = "|")
)

# 그룹 정보 (동일 그룹은 한 번만)
groupDF <- data.frame(
  group_id = group_id,
  diabetes = train$diabetes
)
groupDF <- groupDF[!duplicated(groupDF$group_id), ]

# DB 조회 순서가 달라도 동일하게 분할되도록 정렬
groupDF <- groupDF[order(groupDF$group_id, method = "radix"), ]
rownames(groupDF) <- NULL

# 그룹 단위 층화 분할
idx <- caret::createDataPartition(
  groupDF$diabetes,
  p = 0.8,
  list = FALSE
)

fit_groups <- groupDF$group_id[idx]
fit_mask   <- group_id %in% fit_groups

fitDF   <- train[fit_mask, ]
validDF <- train[!fit_mask, ]

# 분할 정보 정리
fit_group_id   <- unique(group_id[fit_mask])
valid_group_id <- unique(group_id[!fit_mask])

split_summary <- data.frame(
  Dataset       = c("Fit", "Validation"),
  N             = c(nrow(fitDF), nrow(validDF)),
  Groups        = c(length(fit_group_id), length(valid_group_id)),
  Positive      = c(sum(fitDF$diabetes == "1"), sum(validDF$diabetes == "1")),
  Positive_Rate = c(mean(fitDF$diabetes == "1"), mean(validDF$diabetes == "1"))
)
print(split_summary)

# 같은 그룹이 Fit과 Validation에 동시에 들어가지 않았는지 검증
stopifnot(length(intersect(fit_group_id, valid_group_id)) == 0)


# ==================================================
# 6. 공통 모델 평가 함수
# ==================================================

evaluate_model <- function(model_name, prob, actual, threshold, dataset) {

  # 1. 입력 데이터 검증
  stopifnot(
    length(prob) == length(actual),
    all(is.finite(prob)),
    all(prob >= 0 & prob <= 1),
    length(threshold) == 1,
    threshold >= 0,
    threshold <= 1,
    all(actual %in% c("0", "1"))
  )

  actual <- factor(actual, levels = c(0, 1))
  stopifnot(all(table(actual) > 0))

  # 2. 양성 예측 확률을 클래스로 변환
  pred <- factor(
    ifelse(prob >= threshold, 1, 0),
    levels = c(0, 1)
  )

  # 3. 혼동행렬
  cm <- caret::confusionMatrix(
    data = pred,
    reference = actual,
    positive = "1"
  )

  # 4. ROC-AUC
  roc_obj <- pROC::roc(
    response = actual,
    predictor = prob,
    levels = c("0", "1"),
    direction = "<",
    quiet = TRUE
  )

  # 5. PR-AUC (Average Precision, R/metrics.R). 무작위 모델 기준값 = 양성 비율
  pr_value <- pr_auc(as.integer(actual == "1"), prob)

  # 6. 혼동행렬 구성 요소
  TP <- as.numeric(cm$table["1", "1"])
  TN <- as.numeric(cm$table["0", "0"])
  FP <- as.numeric(cm$table["1", "0"])
  FN <- as.numeric(cm$table["0", "1"])

  # 7. 평가 결과 정리
  data.frame(
    Model = model_name,
    Dataset = dataset,
    N = length(actual),
    Threshold = threshold,

    Accuracy = (TP + TN) / length(actual),
    Recall = TP / (TP + FN),
    Specificity = TN / (TN + FP),
    Precision = ifelse(TP + FP == 0, NA_real_, TP / (TP + FP)),
    F1 = 2 * TP / (2 * TP + FP + FN),

    ROC_AUC = as.numeric(pROC::auc(roc_obj)),
    PR_AUC = pr_value,

    TP = TP,
    TN = TN,
    FP = FP,
    FN = FN,

    Actual_Positive = TP + FN,
    Predicted_Positive = TP + FP
  )
}


# 트리 구조 그림 저장 (rpart.plot이 없으면 건너뜀)
plot_tree <- function(model, file, title) {
  if (!requireNamespace("rpart.plot", quietly = TRUE)) {
    message("rpart.plot 미설치: 트리 그림 건너뜀 (", file, ")"); return(invisible(NULL))
  }
  if (nrow(model$frame) < 2) {
    message("분할이 없는 뿌리 노드 트리: 그림 건너뜀 (", file, ")"); return(invisible(NULL))
  }
  png(file.path("results", "figures", file), width = 1800, height = 1100, res = 150)
  rpart.plot::rpart.plot(model, type = 2, extra = 104, fallen.leaves = TRUE, box.palette = "RdBu",
                         shadow.col = "gray", roundint = FALSE, main = title)
  invisible(dev.off())
}


# ==================================================
# 7. Logistic Regression (Baseline)
# LR-01: 개선사항 적용 X, Threshold = 0.50
# ==================================================

# 전체 설명 변수를 사용하는 로지스틱 회귀
logistic_model <- glm(
  formula = diabetes ~ .,
  data = fitDF,
  family = binomial(link = "logit")
)
summary(logistic_model)

# 수렴 여부 및 정상 학습 확인
stopifnot(
  logistic_model$converged,
  nobs(logistic_model) == nrow(fitDF),
  !anyNA(coef(logistic_model))
)

# 회귀계수와 당뇨 가능성 배수 결과표 (exp(계수): 1보다 크면 해당 변수가 1 증가할 때 당뇨 가능성이 그 배수만큼 커짐)
coef_table <- summary(logistic_model)$coefficients

logistic_coef <- data.frame(
  Variable   = rownames(coef_table),
  Estimate   = coef_table[, 1],
  Std_Error  = coef_table[, 2],
  Z_value    = coef_table[, 3],
  P_value    = coef_table[, 4],
  당뇨가능성_배수 = exp(coef_table[, 1]),
  CI_Lower   = exp(coef_table[, 1] - 1.96 * coef_table[, 2]),
  CI_Upper   = exp(coef_table[, 1] + 1.96 * coef_table[, 2])
)
rownames(logistic_coef) <- NULL
print(logistic_coef)

# BMI가 5 오를 때 당뇨 가능성 배수
bmi_coef <- coef(logistic_model)["bmi"]
bmi_se   <- coef_table["bmi", "Std. Error"]

bmi_or5 <- data.frame(
  Variable   = "BMI (+5)",
  당뇨가능성_배수 = exp(5 * bmi_coef),
  CI_Lower   = exp(5 * (bmi_coef - 1.96 * bmi_se)),
  CI_Upper   = exp(5 * (bmi_coef + 1.96 * bmi_se))
)
print(bmi_or5)

# 검증 데이터의 당뇨 예측 확률
logistic_valid_prob <- predict(
  logistic_model,
  newdata = validDF,
  type = "response"
)
summary(logistic_valid_prob)

# ROC 곡선
logistic_valid_roc <- pROC::roc(
  response = validDF$diabetes,
  predictor = logistic_valid_prob,
  levels = c("0", "1"),
  direction = "<",
  quiet = TRUE
)

png("results/figures/lr_valid_roc.png", width = 1200, height = 1000, res = 150)
plot(
  logistic_valid_roc,
  col = "blue",
  lwd = 2,
  main = "Logistic Regression - Validation ROC",
  print.auc = TRUE,
  legacy.axes = TRUE
)
invisible(dev.off())

# LR-01 성능 평가 (Threshold = 0.50)
baseline_result <- evaluate_model(
  model_name = "Logistic Regression",
  prob = logistic_valid_prob,
  actual = validDF$diabetes,
  threshold = 0.50,
  dataset = "Validation"
)
baseline_result$Experiment <- "LR-01"
baseline_result$Method     <- "Baseline"
print(baseline_result)


# ==================================================
# 7-1. Logistic Regression (Best Threshold)
# LR-02: F1-score 최대화
# ==================================================

# 임계값 후보 생성
thresholds <- round(seq(0.01, 0.99, by = 0.01), 4)

# 결과 저장용 데이터프레임
threshold_results <- data.frame()

# 실제 클래스
actual <- validDF$diabetes

for (t in thresholds) {

  # 임계값별 클래스 예측
  pred <- ifelse(logistic_valid_prob >= t, 1, 0)

  # 혼동행렬 구성 요소 계산
  TP <- sum(pred == 1 & actual == "1")
  TN <- sum(pred == 0 & actual == "0")
  FP <- sum(pred == 1 & actual == "0")
  FN <- sum(pred == 0 & actual == "1")

  # 결과 저장
  threshold_results <- rbind(
    threshold_results,
    data.frame(
      Threshold   = t,
      Accuracy    = (TP + TN) / (TP + TN + FP + FN),
      Recall      = TP / (TP + FN),
      Specificity = TN / (TN + FP),
      Precision   = ifelse(TP + FP == 0, NA, TP / (TP + FP)),
      F1          = ifelse(2 * TP + FP + FN == 0, 0, (2 * TP) / (2 * TP + FP + FN)),
      TP = TP,
      TN = TN,
      FP = FP,
      FN = FN,
      Predicted_Positive = TP + FP
    )
  )
}

# F1-score 상위 10개 임계값
threshold_results[order(-threshold_results$F1), ][1:10, ]

# F1-score가 가장 높은 임계값
best_row       <- threshold_results[which.max(threshold_results$F1), ]
best_threshold <- best_row$Threshold
print(best_row)

# LR-02 성능 평가
optimized_result <- evaluate_model(
  model_name = "Logistic Regression",
  prob = logistic_valid_prob,
  actual = validDF$diabetes,
  threshold = best_threshold,
  dataset = "Validation"
)
optimized_result$Experiment <- "LR-02"
optimized_result$Method     <- "Threshold Optimization"
print(optimized_result)

# 임계값별 지표 그래프
p_thr <- ggplot(threshold_results, aes(x = Threshold)) +
  geom_line(aes(y = Accuracy,  color = "Accuracy"),  linewidth = 1) +
  geom_line(aes(y = Recall,    color = "Recall"),    linewidth = 1) +
  geom_line(aes(y = Precision, color = "Precision"), linewidth = 1) +
  geom_line(aes(y = F1,        color = "F1-score"),  linewidth = 1.2) +

  # 기본 임계값
  geom_vline(xintercept = 0.50, linetype = "dashed", color = "gray40") +

  # 최적 임계값
  geom_vline(xintercept = best_threshold, linetype = "dashed", color = "red") +

  scale_color_manual(
    values = c(
      "Accuracy"  = "gray40",
      "Recall"    = "steelblue",
      "Precision" = "darkgreen",
      "F1-score"  = "darkorange"
    )
  ) +
  labs(
    title = "Logistic Regression - Threshold Optimization",
    subtitle = paste("Best threshold:", best_threshold),
    x = "Classification Threshold",
    y = "Score",
    color = "Metric"
  ) +
  theme_minimal()

print(p_thr)


# ==================================================
# 7-2. Logistic Regression (Precision-Recall Balance)
# LR-03: Precision과 Recall의 균형
# ==================================================

# Precision과 Recall의 절대 차이 계산
threshold_results$PR_Difference <- abs(
  threshold_results$Precision - threshold_results$Recall
)

# Precision과 Recall이 모두 0보다 큰 경우만 후보로 사용
balance_candidates <- subset(
  threshold_results,
  !is.na(Precision) & !is.na(Recall) & Precision > 0 & Recall > 0
)
stopifnot(nrow(balance_candidates) > 0)

# Precision과 Recall의 차이가 가장 작은 임계값
balanced_row       <- balance_candidates[which.min(balance_candidates$PR_Difference), ]
balanced_threshold <- balanced_row$Threshold
print(balanced_row)

# LR-03 성능 평가
balanced_result <- evaluate_model(
  model_name = "Logistic Regression",
  prob = logistic_valid_prob,
  actual = validDF$diabetes,
  threshold = balanced_threshold,
  dataset = "Validation"
)
balanced_result$Experiment <- "LR-03"
balanced_result$Method     <- "Precision-Recall Balance"
print(balanced_result)

# 기존 임계값 그래프에 PR 균형 지점 추가
p_balance <- p_thr +
  geom_vline(
    xintercept = balanced_threshold,
    linetype = "dashed",
    color = "purple",
    linewidth = 1
  ) +
  geom_point(
    data = balanced_row,
    aes(x = Threshold, y = F1),
    color = "purple",
    size = 3
  ) +
  labs(
    title = "Logistic Regression - Threshold Comparison",
    subtitle = paste(
      "Best F1:", best_threshold,
      "| PR Balance:", balanced_threshold
    )
  )

print(p_balance)
ggsave("results/figures/lr_threshold_comparison.png", p_balance,
       width = 9, height = 5.5, dpi = 150, bg = "white")

# LR-01 ~ LR-03 결과 통합
lr_results <- rbind(
  baseline_result,
  optimized_result,
  balanced_result
)
print(lr_results)

# 시각화할 평가지표
metrics <- c("Accuracy", "Recall", "Specificity", "Precision", "F1")

# 그래프용 데이터 생성
comparison_data <- data.frame(
  Method = rep(lr_results$Method, times = length(metrics)),
  Metric = rep(metrics, each = nrow(lr_results)),
  Score  = unlist(lr_results[metrics], use.names = FALSE)
)
comparison_data$Metric <- factor(comparison_data$Metric, levels = metrics)
comparison_data$Method <- factor(comparison_data$Method, levels = lr_results$Method)

# 성능 비교 그래프
p_threshold_compare <- ggplot(
  comparison_data,
  aes(x = Metric, y = Score, fill = Method)
) +
  geom_col(position = position_dodge(width = 0.8), width = 0.7) +
  geom_text(
    aes(label = round(Score, 3)),
    position = position_dodge(width = 0.8),
    vjust = -0.4,
    size = 3
  ) +
  scale_fill_manual(
    values = c(
      "Baseline" = "gray60",
      "Threshold Optimization" = "steelblue",
      "Precision-Recall Balance" = "mediumpurple"
    )
  ) +
  coord_cartesian(ylim = c(0, 1)) +
  labs(
    title = "Logistic Regression - Threshold Comparison",
    x = "Evaluation Metric",
    y = "Score",
    fill = "Method"
  ) +
  theme_minimal()

print(p_threshold_compare)
ggsave("results/figures/lr_threshold_metrics.png", p_threshold_compare,
       width = 9, height = 5.5, dpi = 150, bg = "white")


# ==================================================
# 7-3. Logistic Regression (Fixed Threshold)
# LR-04-A: 모델 구조 비교용 고정 임계값
# ==================================================
# 임계값 선정 근거
# F1 최대 임계값과 Precision-Recall 균형 임계값의 중간값
# 이후 모델 구조별 비교 실험에서는 이 임계값으로 고정
fixed_threshold <- round((best_threshold + balanced_threshold) / 2, 2)
print(fixed_threshold)

# 기준 모델 성능 평가
fixed_result <- evaluate_model(
  model_name = "Logistic Regression",
  prob = logistic_valid_prob,
  actual = validDF$diabetes,
  threshold = fixed_threshold,
  dataset = "Validation"
)
fixed_result$Experiment <- "LR-04-A"
fixed_result$Method     <- "Fixed Threshold"
print(fixed_result)


# ==================================================
# 7-4. Logistic Regression (BMI Polynomial)
# LR-04-B: BMI 제곱항 추가, 같은 고정 임계값
# ==================================================

logistic_poly_bmi <- glm(
  diabetes ~ . + I(bmi^2),
  data = fitDF,
  family = binomial(link = "logit")
)

# 기본 모델 대비 BMI² 추가 효과 (우도비검정)
anova(logistic_model, logistic_poly_bmi, test = "Chisq")

prob_poly_bmi <- predict(
  logistic_poly_bmi,
  newdata = validDF,
  type = "response"
)

poly_bmi_result <- evaluate_model(
  model_name = "Logistic Regression + BMI²",
  prob = prob_poly_bmi,
  actual = validDF$diabetes,
  threshold = fixed_threshold,
  dataset = "Validation"
)
poly_bmi_result$Experiment <- "LR-04-B"
poly_bmi_result$Method     <- "BMI Polynomial"
print(poly_bmi_result)


# ==================================================
# Final Comparison: Logistic Regression
# ==================================================

final_compare <- rbind(
  baseline_result,
  optimized_result,
  balanced_result,
  fixed_result,
  poly_bmi_result
)

# 실제 적용된 임계값으로 모델명 지정
final_compare$Model_Label <- c(
  sprintf("LR (%.2f)", final_compare$Threshold[1:4]),
  sprintf("LR + BMI² (%.2f)", final_compare$Threshold[5])
)
print(final_compare)

# 최종 성능 비교표 저장
write.csv(
  final_compare,
  "results/tables/lr_final_5model_comparison.csv",
  row.names = FALSE
)
saveRDS(final_compare, "results/lr_final_comparison.rds")

# 비교할 평가지표
metrics <- c("Accuracy", "Recall", "Specificity", "Precision", "F1", "ROC_AUC", "PR_AUC")

# 시각화용 Long Format 변환
plot_data <- data.frame(
  Model  = rep(final_compare$Model_Label, times = length(metrics)),
  Metric = rep(metrics, each = nrow(final_compare)),
  Score  = unlist(final_compare[metrics], use.names = FALSE)
)
plot_data$Model  <- factor(plot_data$Model,  levels = final_compare$Model_Label)
plot_data$Metric <- factor(plot_data$Metric, levels = metrics)

# Line Plot
p_final_compare <- ggplot(
  plot_data,
  aes(x = Metric, y = Score, color = Model, group = Model)
) +
  geom_line(linewidth = 1.2) +
  geom_point(size = 3) +
  scale_color_manual(
    values = c("gray50", "steelblue3", "mediumpurple", "seagreen3", "red")
  ) +
  scale_y_continuous(breaks = seq(0, 1, by = 0.1)) +
  coord_cartesian(ylim = c(0, 1)) +
  labs(
    title = "Logistic Regression - Final Performance Comparison",
    subtitle = "Threshold Optimization and BMI Polynomial",
    x = "Evaluation Metric",
    y = "Score",
    color = "Experiment"
  ) +
  theme_minimal(base_size = 12) +
  theme(
    plot.title = element_text(face = "bold", size = 17),
    plot.subtitle = element_text(size = 12),
    axis.text.x = element_text(face = "bold", size = 11),
    legend.position = "bottom",
    panel.grid.minor = element_blank()
  )

print(p_final_compare)
ggsave("results/figures/lr_final_comparison.png", p_final_compare,
       width = 10, height = 6, dpi = 150, bg = "white")


# ==================================================
# 8. Decision Tree (Baseline)
# DT-01: 기본 모델 (cp = 0.01), Threshold = 0.50
# ==================================================

# 데이터 유효성 검증
stopifnot(
  ncol(fitDF) == 22,
  ncol(validDF) == 22,
  identical(levels(fitDF$diabetes), c("0", "1")),
  identical(levels(validDF$diabetes), c("0", "1"))
)

set.seed(42)

# 기본 의사결정트리 학습
dt_model <- rpart(
  formula = diabetes ~ .,
  data = fitDF,
  method = "class"
)
print(dt_model)

# 의사결정트리 구조 시각화
plot_tree(dt_model, "dt_baseline.png", "Decision Tree - Baseline Model")


# ==================================================
# 8-1. Decision Tree (CP Adjustment)
# DT-02: cp = 0.001
# ==================================================

set.seed(42)

dt_model_cp <- rpart(
  formula = diabetes ~ .,
  data = fitDF,
  method = "class",
  control = rpart.control(cp = 0.001)
)

# 복잡도 테이블 및 노드 수
printcp(dt_model_cp)
nrow(dt_model_cp$frame)
sum(dt_model_cp$frame$var != "<leaf>")

# 트리 시각화
plot_tree(dt_model_cp, "dt_cp_001.png", "Decision Tree - CP 0.001")

# Validation 예측 확률
dt_cp_prob <- predict(
  dt_model_cp,
  newdata = validDF,
  type = "prob"
)[, "1"]

# DT-02 성능 평가
dt_cp_result <- evaluate_model(
  model_name = "Decision Tree",
  prob = dt_cp_prob,
  actual = validDF$diabetes,
  threshold = 0.50,
  dataset = "Validation"
)
dt_cp_result$Experiment <- "DT-02"
dt_cp_result$Method     <- "CP Adjustment (0.001)"
print(dt_cp_result)


# ==================================================
# 8-2. Decision Tree (CP Adjustment)
# DT-03: cp = 0.0001
# ==================================================

set.seed(42)

dt_model_cp2 <- rpart(
  formula = diabetes ~ .,
  data = fitDF,
  method = "class",
  control = rpart.control(cp = 0.0001)
)
printcp(dt_model_cp2)

# Validation 예측 확률
dt_cp2_prob <- predict(
  dt_model_cp2,
  newdata = validDF,
  type = "prob"
)[, "1"]

# 서로 다른 예측 확률 개수 비교 (트리가 깊을수록 확률 값이 다양해짐)
length(unique(dt_cp_prob))
length(unique(dt_cp2_prob))

# DT-03 성능 평가
dt_cp2_result <- evaluate_model(
  model_name = "Decision Tree",
  prob = dt_cp2_prob,
  actual = validDF$diabetes,
  threshold = 0.50,
  dataset = "Validation"
)
dt_cp2_result$Experiment <- "DT-03"
dt_cp2_result$Method     <- "CP Adjustment (0.0001)"
print(dt_cp2_result)

# DT-02, DT-03 비교
dt_metrics <- c("Accuracy", "Specificity", "Recall", "Precision", "F1", "ROC_AUC", "PR_AUC")

dt_cp_comparison <- data.frame(
  Metric  = dt_metrics,
  CP_001  = unlist(dt_cp_result[dt_metrics],  use.names = FALSE),
  CP_0001 = unlist(dt_cp2_result[dt_metrics], use.names = FALSE)
)
dt_cp_comparison$Difference <- dt_cp_comparison$CP_0001 - dt_cp_comparison$CP_001
print(dt_cp_comparison)


# ==================================================
# 8-3. Decision Tree (Maxdepth Adjustment)
# DT-04: maxdepth 조정
# ==================================================

# PR-AUC 기준 CP 선정
if (dt_cp2_result$PR_AUC > dt_cp_result$PR_AUC) {
  best_cp        <- 0.0001
  dt_base_model  <- dt_model_cp2
  dt_base_result <- dt_cp2_result
} else {
  best_cp        <- 0.001
  dt_base_model  <- dt_model_cp
  dt_base_result <- dt_cp_result
}
print(best_cp)

# 트리 깊이 계산 함수 (노드 번호로 깊이 계산)
tree_depth <- function(model) {
  max(floor(log2(as.numeric(rownames(model$frame)))))
}

dt_base_depth <- tree_depth(dt_base_model)
print(dt_base_depth)

# 최대 깊이 후보 (실제 깊이보다 작은 값만 사용)
depth_candidates <- c(5, 10, 15, 20)
depth_candidates <- depth_candidates[depth_candidates < dt_base_depth]

if (length(depth_candidates) == 0) {
  depth_candidates <- seq_len(dt_base_depth - 1)
}
print(depth_candidates)

# 결과 저장용
dt_depth_models  <- list()
dt_depth_probs   <- list()
dt_depth_results <- data.frame()

# 깊이별 모델 학습
for (d in depth_candidates) {

  set.seed(42)

  model <- rpart(
    formula = diabetes ~ .,
    data = fitDF,
    method = "class",
    control = rpart.control(
      cp = best_cp,
      maxdepth = d,
      minsplit = 20,
      minbucket = 7,
      xval = 10
    )
  )

  prob <- predict(model, newdata = validDF, type = "prob")[, "1"]

  result <- evaluate_model(
    model_name = paste0("DT Depth ", d),
    prob = prob,
    actual = validDF$diabetes,
    threshold = 0.50,
    dataset = "Validation"
  )

  # 실험 정보 및 트리 구조 기록
  result$Experiment   <- paste0("DT-04-Depth", d)
  result$Method       <- paste0("Maxdepth ", d)
  result$CP           <- best_cp
  result$Maxdepth     <- d
  result$Actual_Depth <- tree_depth(model)
  result$Total_Nodes  <- nrow(model$frame)
  result$Leaf_Nodes   <- sum(model$frame$var == "<leaf>")

  dt_depth_models[[as.character(d)]] <- model
  dt_depth_probs[[as.character(d)]]  <- prob
  dt_depth_results <- rbind(dt_depth_results, result)
}

# 기준 모델(깊이 제한 없음) 정보 추가
dt_depth_baseline <- dt_base_result
dt_depth_baseline$CP           <- best_cp
dt_depth_baseline$Maxdepth     <- 30
dt_depth_baseline$Actual_Depth <- dt_base_depth
dt_depth_baseline$Total_Nodes  <- nrow(dt_base_model$frame)
dt_depth_baseline$Leaf_Nodes   <- sum(dt_base_model$frame$var == "<leaf>")

# 전체 결과 통합
dt_depth_compare <- rbind(dt_depth_baseline, dt_depth_results)

print(
  dt_depth_compare[
    c("Maxdepth", "Actual_Depth", "Total_Nodes", "Leaf_Nodes",
      "Accuracy", "Recall", "Specificity", "Precision", "F1", "ROC_AUC", "PR_AUC")
  ]
)

# PR-AUC → ROC-AUC → 노드 수(적을수록) 순으로 순위
dt_depth_rank <- dt_depth_compare[
  order(
    -dt_depth_compare$PR_AUC,
    -dt_depth_compare$ROC_AUC,
    dt_depth_compare$Total_Nodes
  ),
]
print(dt_depth_rank)

write.csv(
  dt_depth_compare,
  "results/tables/dt_depth_comparison.csv",
  row.names = FALSE
)

# 시각화용 데이터
depth_labels <- paste0("Depth ", dt_depth_compare$Maxdepth)

dt_depth_plot_data <- data.frame(
  Model  = rep(depth_labels, times = length(dt_metrics)),
  Metric = rep(dt_metrics, each = nrow(dt_depth_compare)),
  Score  = unlist(dt_depth_compare[dt_metrics], use.names = FALSE)
)
dt_depth_plot_data$Metric <- factor(dt_depth_plot_data$Metric, levels = dt_metrics)
dt_depth_plot_data$Model  <- factor(dt_depth_plot_data$Model,  levels = depth_labels)

# 선그래프
p_dt_depth_compare <- ggplot(
  dt_depth_plot_data,
  aes(x = Metric, y = Score, color = Model, group = Model)
) +
  geom_line(linewidth = 1.2) +
  geom_point(size = 3) +
  scale_y_continuous(breaks = seq(0, 1, by = 0.1)) +
  coord_cartesian(ylim = c(0, 1)) +
  labs(
    title = "Decision Tree - Maxdepth Comparison",
    subtitle = paste("CP =", best_cp, "| Threshold = 0.50"),
    x = "Evaluation Metric",
    y = "Score",
    color = "Maxdepth"
  ) +
  theme_minimal(base_size = 12) +
  theme(
    plot.title = element_text(face = "bold", size = 16),
    axis.text.x = element_text(face = "bold"),
    legend.position = "bottom",
    panel.grid.minor = element_blank()
  )

print(p_dt_depth_compare)
ggsave("results/figures/dt_depth_comparison.png", p_dt_depth_compare,
       width = 10, height = 6, dpi = 150, bg = "white")


# ==================================================
# 9. Random Forest  (리뷰 ②)
# 당뇨 14% 불균형 → 나무마다 당뇨·비당뇨를 같은 수로 뽑는 균형 추출(strata + sampsize)
# ==================================================
set.seed(42)
n_pos <- sum(fitDF$diabetes == "1")
rf_model <- randomForest::randomForest(
  diabetes ~ ., data = fitDF, ntree = 200, mtry = 4, nodesize = 20,
  sampsize = c(n_pos, n_pos), strata = fitDF$diabetes, importance = TRUE
)
rf_prob   <- predict(rf_model, newdata = validDF, type = "prob")[, "1"]
rf_result <- evaluate_model("Random Forest", rf_prob, validDF$diabetes, 0.50, "Validation")
rf_result$Experiment <- "RF-01"
rf_result$Method     <- "Balanced Sampling"
print(rf_result)

rf_importance <- randomForest::importance(rf_model, type = 1)
rf_importance <- data.frame(Variable = rownames(rf_importance),
                            MeanDecreaseAccuracy = rf_importance[, 1], row.names = NULL)
rf_importance <- rf_importance[order(-rf_importance$MeanDecreaseAccuracy), ]
write.csv(rf_importance, "results/tables/rf_importance.csv", row.names = FALSE)


# ==================================================
# 8-4. Decision Tree (Class Prior)  (리뷰 ③)
# DT-01(cp 0.01)은 분할이 없는 뿌리 노드 1개 트리 → prior 50:50으로 당뇨 쪽 분할을 찾게 함
# ==================================================
set.seed(42)
dt_prior <- rpart(
  diabetes ~ ., data = fitDF, method = "class",
  parms = list(prior = c(0.5, 0.5)),
  control = rpart.control(cp = 0.001, maxdepth = 8)
)
dt_prior_prob   <- predict(dt_prior, newdata = validDF, type = "prob")[, "1"]
dt_prior_result <- evaluate_model("Decision Tree (prior 50:50)", dt_prior_prob, validDF$diabetes, 0.50, "Validation")
dt_prior_result$Experiment <- "DT-05"
dt_prior_result$Method     <- "Class Prior 50:50"
cat("DT-05 노드 수:", nrow(dt_prior$frame), "\n")
print(dt_prior_result)
plot_tree(dt_prior, "dt_prior.png", "Decision Tree - Prior 50:50")
# ※ 노드가 적은 트리는 예측 확률 값이 몇 개뿐이라 PR-AUC가 불안정하다. 트리끼리는 ROC-AUC·F1도 같이 본다.


# ==================================================
# 10. Gradient Boosting + 앙상블  (리뷰 ⑦)
# 앞 트리가 틀린 부분을 다음 트리가 고쳐 나가는 방식. gbm은 목표 변수를 숫자 0/1로 받는다.
# ==================================================
fit_gbm <- fitDF
fit_gbm$diabetes <- as.numeric(fit_gbm$diabetes == "1")
set.seed(42)
gbm_model <- gbm::gbm(
  diabetes ~ ., data = fit_gbm, distribution = "bernoulli",
  n.trees = 400, interaction.depth = 4, shrinkage = 0.05,
  n.minobsinnode = 50, bag.fraction = 0.8, verbose = FALSE
)
gbm_prob <- predict(gbm_model, newdata = validDF, n.trees = 400, type = "response")

# RF는 균형 추출로 확률이 부풀려져 있어(평균 예측이 실제 14%보다 큼) 확률 대신 0~1 순위로 바꿔 평균
to_rank <- function(p) rank(p) / length(p)
ens_score <- (to_rank(prob_poly_bmi) + to_rank(rf_prob) + to_rank(gbm_prob)) / 3


# ==================================================
# 11. 같은 임계값 규칙으로 모든 모델 비교  (리뷰 ④ ⑤)
# F1 최대는 통계적 기준일 뿐이므로, 선별검사 목적에 맞게 '재현율 80%'를 공통 규칙으로 둔다.
# 임계값은 모두 Validation에서 정한다.
# ==================================================
recall_threshold <- function(prob, actual, target = 0.80) {
  pos <- sort(prob[actual == "1"], decreasing = TRUE)
  pos[ceiling(target * length(pos))]
}
f1_threshold <- function(prob, actual) {
  cand <- unique(quantile(prob, seq(0.01, 0.99, by = 0.01), names = FALSE))
  f1 <- vapply(cand, function(t) {
    tp <- sum(prob >= t & actual == "1"); fp <- sum(prob >= t & actual == "0")
    fn <- sum(prob < t & actual == "1"); 2 * tp / (2 * tp + fp + fn)
  }, numeric(1))
  cand[which.max(f1)]
}

valid_scores <- list(
  "LR"                  = logistic_valid_prob,
  "LR + BMI²"           = prob_poly_bmi,
  "Decision Tree (DT-02)"      = dt_cp_prob,
  "Decision Tree (prior 50:50)" = dt_prior_prob,
  "Random Forest"       = rf_prob,
  "GBM"                 = gbm_prob,
  "Ensemble (LR+RF+GBM)" = ens_score
)
compare_rule <- function(rule_name, rule_fun) {
  do.call(rbind, lapply(names(valid_scores), function(m) {
    p <- valid_scores[[m]]
    r <- evaluate_model(m, p, validDF$diabetes, rule_fun(p, validDF$diabetes), "Validation")
    r$Rule <- rule_name
    r
  }))
}
all_models <- rbind(compare_rule("Recall 80%", recall_threshold),
                    compare_rule("F1 max", f1_threshold))
all_models <- all_models[order(all_models$Rule, -all_models$PR_AUC), ]
print(all_models[c("Rule", "Model", "Threshold", "Recall", "Precision", "F1", "ROC_AUC", "PR_AUC", "FN", "FP")],
      row.names = FALSE)
write.csv(all_models, "results/tables/model_comparison_validation.csv", row.names = FALSE)

p_all <- ggplot(subset(all_models, Rule == "Recall 80%"),
                aes(x = reorder(Model, PR_AUC), y = PR_AUC)) +
  geom_col(fill = "steelblue", width = 0.65) +
  geom_hline(yintercept = mean(validDF$diabetes == "1"), linetype = "dashed", color = "gray40") +
  geom_text(aes(label = sprintf("PR %.3f | ROC %.3f | Precision %.1f%%", PR_AUC, ROC_AUC, 100 * Precision)),
            hjust = -0.05, size = 3.3) +
  coord_flip(ylim = c(0, 0.75)) +
  labs(title = "Validation 모델 비교 (재현율 80% 기준 임계값)",
       subtitle = "점선 = 양성 비율(무작위 모델의 PR-AUC). 모델을 바꿔도 ROC-AUC 0.83~0.84 근처에서 멈춤",
       x = NULL, y = "PR-AUC") +
  theme_minimal(base_size = 12)
ggsave("results/figures/model_comparison_validation.png", p_all, width = 10, height = 5.5, dpi = 150, bg = "white")


# ==================================================
# 12. 확률 보정(Calibration) 확인  (리뷰 ⑥)
# "당뇨 확률 30%"라고 말하려면 예측 확률이 실제 비율과 맞아야 한다. 10구간으로 비교한다.
# ==================================================
calibration <- data.frame(p = prob_poly_bmi, y = as.numeric(validDF$diabetes == "1")) %>%
  mutate(구간 = ntile(p, 10)) %>%
  group_by(구간) %>%
  summarise(예측 = mean(p), 실제 = mean(y), n = n(), .groups = "drop")
print(calibration)
write.csv(calibration, "results/tables/lr_calibration.csv", row.names = FALSE)
p_cal <- ggplot(calibration, aes(예측, 실제)) +
  geom_abline(linetype = "dashed", color = "gray50") +
  geom_line(color = "steelblue", linewidth = 1) + geom_point(color = "steelblue", size = 2.5) +
  coord_equal(xlim = c(0, 0.6), ylim = c(0, 0.6)) +
  labs(title = "LR + BMI² 확률 보정 (Validation, 10구간)", subtitle = "대각선에 가까울수록 예측 확률 = 실제 비율",
       x = "평균 예측 확률", y = "실제 당뇨 비율") +
  theme_minimal(base_size = 12)
ggsave("results/figures/lr_calibration.png", p_cal, width = 6, height = 6, dpi = 150, bg = "white")


# ==================================================
# 13. Test 최종 평가  (리뷰 ①)
# Validation에서 고른 모델과 임계값을 Test(74,715명)에 '한 번만' 적용한다.
# Test 결과를 보고 다시 모델이나 임계값을 바꾸지 않는다.
#   최종 모델: LR + BMI² — Validation에서 앙상블·GBM과 AUC 차이가 0.003 이내이고, 해석(변수가 늘 때 당뇨 가능성이 몇 배가 되는지)이 쉬움
#   임계값 : 고정 임계값(F1 최대와 PR 균형의 중간) / 재현율 80% 임계값 두 가지를 미리 정해 둠
# ==================================================
final_model      <- logistic_poly_bmi
final_threshold  <- fixed_threshold
recall80_threshold <- recall_threshold(prob_poly_bmi, validDF$diabetes)

test_prob <- predict(final_model, newdata = test, type = "response")
final_test <- rbind(
  evaluate_model("LR + BMI²", test_prob, test$diabetes, final_threshold, "Test"),
  evaluate_model("LR + BMI²", test_prob, test$diabetes, recall80_threshold, "Test")
)
final_test$Rule <- c("Fixed (F1·PR 균형 중간)", "Recall 80% (Validation 기준)")

# 참고용: 앙상블도 같은 방식으로 Test에 적용 (모델 선택에는 쓰지 않음)
rf_test  <- predict(rf_model, newdata = test, type = "prob")[, "1"]
gbm_test <- predict(gbm_model, newdata = test, n.trees = 400, type = "response")
ens_test <- (to_rank(test_prob) + to_rank(rf_test) + to_rank(gbm_test)) / 3
ens_ref  <- evaluate_model("Ensemble (참고)", ens_test, test$diabetes,
                           recall_threshold(ens_score, validDF$diabetes), "Test")
ens_ref$Rule <- "Recall 80% (Validation 기준, 순위 점수)"
final_test <- rbind(final_test, ens_ref)

# Validation 대비 과적합 확인
valid_final <- evaluate_model("LR + BMI²", prob_poly_bmi, validDF$diabetes, final_threshold, "Validation")
valid_final$Rule <- "Fixed (F1·PR 균형 중간)"
final_test <- rbind(valid_final, final_test)
print(final_test[c("Dataset", "Model", "Rule", "Threshold", "Recall", "Precision", "F1",
                   "ROC_AUC", "PR_AUC", "TP", "FP", "FN", "TN")], row.names = FALSE)
write.csv(final_test, "results/tables/final_test_result.csv", row.names = FALSE)


# ==================================================
# ⑧ 한계와 개선 방향 (발표 마무리용)
# --------------------------------------------------
# - LR, BMI², 트리, RF, GBM, 앙상블 모두 ROC-AUC 0.83~0.84 근처에서 멈춘다.
#   모델을 바꿔도 크게 오르지 않는 것은 BRFSS 설문 변수의 정보량 한계다.
# - 혈당 같은 검사 수치가 들어가면 성능이 크게 오른다 (Pima: 혈당 제외 AUC 0.742 → 포함 0.861).
#   → 검사 수치가 있는 새 데이터 추가가 다음 단계라는 근거.
# - BRFSS는 단면 설문이라 예측 확률은 '기록된 당뇨 분류'에 대한 것이며 미래 발병 예측이 아니다.
# ==================================================
