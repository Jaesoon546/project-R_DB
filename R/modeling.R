#   기본 LR: ROC-AUC 0.826, PR 0.428 | 0.50 → 재현율 17.3%, 정밀도 56.7%, F1 0.265
#   F1 최대 임계값 0.21 → 재현율 62.8%, 정밀도 37.6%, F1 0.470
#   0.30 고정 비교: Baseline F1 0.446 → BMI² 0.458 → 건강일수²까지 0.457 (AUC 0.826 → 0.830 → 0.830)
#   우선 고칠 것: (1) 새 세션 실행 오류 2건(패키지 로드, baseline_result) (2) 검증 분할 재현성 (3) test 최종 평가 추가
source("config/db_connect.R")

brfss <- read_ready("brfss_ready")        # DB 대신 CSV: read_ready("brfss_ready", from = "csv")
parts <- split_ready(brfss)               # split, is_duplicate 열 제거
train <- parts$train
test  <- parts$test
# [확인] 고정 split 사용 좋습니다. train 174,334 + test 74,715 = 249,049행, 두 세트 모두 22열(입력 21 + diabetes)이고
#   split·is_duplicate는 제거되었습니다. 양성 비율 train 14.192%, test 14.193%. test는 마지막 평가 전까지 쓰지 않는 현재 흐름을 유지하세요.
stopifnot(nrow(train) == 174334L, nrow(test) == 74715L)

# [참고] 현재 diabetes는 결측 없이 0/1뿐이라 NA로 바뀌는 행은 없습니다. 새 데이터를 붙일 때는 변환 전후 table()로 확인하세요.
train$diabetes <- factor(train$diabetes, levels = c(0, 1))
test$diabetes  <- factor(test$diabetes,  levels = c(0, 1))

dir.create("results", showWarnings = FALSE)



# ==================================================
# 6. Train 내부 검증 데이터 구성
# ==================================================

set.seed(42)

# 동일한 설명 변수와 타깃을 가진 행을 그룹화
# [확인] paste에 train 전체가 들어가 diabetes도 키에 포함됩니다. 즉 지금 그룹 = '완전히 같은 행' 묶음입니다.
#   고유 그룹 157,650개, 2행 이상 그룹 7,767개가 24,451행(= train의 is_duplicate=1 행 수와 동일), 최대 59행.
#   타깃이 키에 있어 그룹 안의 타깃이 모두 같으므로, 아래에서 그룹 첫 행으로 층화하는 것은 올바릅니다.
#   타깃을 뺀 설명변수 키로 보면 755개 조합(2,577행)에 0/1이 섞여 있고, fit/valid 양쪽에 걸친 valid 행은 374행(1.1%)입니다.
#   영향은 작으니 현재 정의를 유지하되 '완전 중복 격리'라고 기록하세요. (train/test 사이 같은 설명변수 조합: test 1,048행, 1.4%)
group_id <- do.call(
  paste,
  c(train, sep = "|")
)

# 중복을 제외한 그룹 정보 생성
groupDF <- data.frame(
  group_id = group_id,
  diabetes = train$diabetes
)

groupDF <- groupDF[!duplicated(groupDF$group_id), ]

# 그룹 단위 층화 추출 (80:20)
# [오류] 이 파일에 library(caret)이 없어 새 R 세션에서는 여기서 "could not find function"으로 멈춥니다.
#   파일 맨 위에 library(caret); library(ggplot2)를 추가하세요. 저장소 install_packages.R에도 caret, pROC, PRROC가 빠져 있습니다.
#   p=0.8은 그룹 기준이지만 실제 행 비율도 79.996%(fit 139,460 / valid 34,874)로 거의 80:20입니다.
idx <- createDataPartition(
  groupDF$diabetes,
  p = 0.8,
  list = FALSE
)

# 학습용 그룹 추출
fit_groups <- groupDF$group_id[idx]

# 동일 그룹은 반드시 같은 데이터에 배정
fitDF <- train[group_id %in% fit_groups, ]
validDF <- train[!group_id %in% fit_groups, ]

# 데이터 크기 확인
dim(fitDF)
dim(validDF)

# 클래스 분포 확인
table(fitDF$diabetes)
table(validDF$diabetes)

prop.table(table(fitDF$diabetes))
prop.table(table(validDF$diabetes))

# 검증
# [권장] 행 수 합 확인과 함께 fit/valid별 행 수·그룹 수·양성 수·양성 비율을 한 표로 저장하세요(현재 valid 양성률 14.20%).
stopifnot(
  nrow(fitDF) + nrow(validDF) == nrow(train)
)


# ==================================================
# 7. Logistic Regression
# ==================================================

# 7-1. 모델 학습
# [권장] 점(.)은 diabetes 외 21개 열을 모두 넣습니다. gen_hlth(5단계)·age_group(13)·education(6)·income(8)은
#   정수로 들어가 '한 단계마다 같은 오즈비'를 가정합니다. factor() 버전과 anova(..., test="LRT")로 비교해 보세요.
formula <- diabetes ~ .

logistic_model <- glm(
  formula = formula,
  data = fitDF,
  family = binomial(link = "logit")
)

summary(logistic_model)

# 수렴 여부 확인
# [확인] converged=TRUE, nobs 139,460(=nrow(fitDF)), NA 계수 없음.
logistic_model$converged


# 7-2. 회귀계수 및 Odds Ratio
coef_table <- summary(logistic_model)$coefficients

logistic_coef <- data.frame(
  Variable = rownames(coef_table),
  Estimate = coef_table[, 1],
  Std_Error = coef_table[, 2],
  Z_value = coef_table[, 3],
  P_value = coef_table[, 4],
# [확인] Wald 95% CI로 confint.default()와 같은 계산입니다. 발표 그림은 절편 제외, 로그축, 기준선 OR=1로 그리고
#   BMI 1단위처럼 작은 단위는 'BMI 5 증가'(exp(5*계수))처럼 의미 있는 단위로 환산하세요.
  Odds_Ratio = exp(coef_table[, 1]),
  CI_Lower = exp(coef_table[, 1] - 1.96 * coef_table[, 2]),
  CI_Upper = exp(coef_table[, 1] + 1.96 * coef_table[, 2])
)

rownames(logistic_coef) <- NULL

print(logistic_coef)


# 7-3. 검증 데이터 확률 예측
logistic_valid_prob <- predict(
  logistic_model,
  newdata = validDF,
  type = "response"
)

head(logistic_valid_prob)
summary(logistic_valid_prob)


# 7-4. 기본 임계값 적용
# [참고] 전원 음성으로 찍어도 valid 정확도가 85.80%입니다. 0.50에서 모델 정확도 86.38%는 0.6%p 높을 뿐이고
#   재현율은 17.3%(양성 4,953명 중 858명)입니다. 정확도로 평가하면 안 된다는 근거로 발표에 쓰기 좋습니다.
threshold <- 0.5

logistic_valid_pred <- factor(
  ifelse(logistic_valid_prob >= threshold, 1, 0),
  levels = c(0, 1)
)

table(logistic_valid_pred)
table(validDF$diabetes)


# 7-5. 혼동행렬
# [확인] caret 혼동행렬은 행=예측, 열=실제입니다. 0.50 결과: TN 29,266 / FP 655 / FN 4,095 / TP 858.
#   발표에서는 FN(놓친 환자)과 FP(오탐)를 명수로 함께 제시하세요.
logistic_valid_cm <- confusionMatrix(
  data = logistic_valid_pred,
  reference = validDF$diabetes,
  positive = "1"
)

print(logistic_valid_cm)


# 7-6. ROC-AUC
logistic_valid_roc <- pROC::roc(
  response = validDF$diabetes,
  predictor = logistic_valid_prob,
  levels = c("0", "1"),
  direction = "<",
  quiet = TRUE
)

logistic_valid_auc <- pROC::auc(
  logistic_valid_roc
)

print(logistic_valid_auc)

plot(
  logistic_valid_roc,
  col = "blue",
  lwd = 2,
  main = "Logistic Regression - Validation ROC",
  print.auc = TRUE,
  legacy.axes = TRUE
)

# 7-7. PR-AUC
# [확인] scores.class0에 당뇨(1) 점수를 넣는 방향이 맞습니다. PR 그림에 기준선(valid 양성률 0.142)을 표시하세요.
#   기본 모델 PR 0.428은 무작위 대비 약 3배입니다. ROC·PR은 확률 순위 기준이라 임계값을 바꿔도 변하지 않습니다.
logistic_valid_pr <- PRROC::pr.curve(
  scores.class0 =
    logistic_valid_prob[validDF$diabetes == "1"],
  scores.class1 =
    logistic_valid_prob[validDF$diabetes == "0"],
  curve = TRUE
)

logistic_valid_prauc <- logistic_valid_pr$auc.integral

print(logistic_valid_prauc)

plot(
  logistic_valid_pr,
  main = "Logistic Regression - Validation PR Curve"
)

# 7-8. 기본 모델 성능 정리
logistic_result <- data.frame(
  Model = "Logistic Regression",
  Dataset = "Validation",
  Threshold = threshold,
  
  Accuracy = unname(
    logistic_valid_cm$overall["Accuracy"]
  ),
  
  Recall = unname(
    logistic_valid_cm$byClass["Sensitivity"]
  ),
  
  Specificity = unname(
    logistic_valid_cm$byClass["Specificity"]
  ),
  
  Precision = unname(
    logistic_valid_cm$byClass["Precision"]
  ),
  
  F1 = unname(
    logistic_valid_cm$byClass["F1"]
  ),
  
  ROC_AUC = as.numeric(logistic_valid_auc),
  
  PR_AUC = logistic_valid_prauc,
  
  Actual_Positive = sum(validDF$diabetes == "1"),
  
  Predicted_Positive = sum(logistic_valid_pred == "1")
)

print(logistic_result)

# 임계값 후보 생성
# [권장] seq()의 부동소수점 오차로 선택값이 0.21000000000000002로 저장됩니다. == 비교가 실패하니 round(seq(...), 2)로 만드세요.
#   놓치는 환자를 줄이는 것이 목표라면 F1 최대와 별도로 '재현율 80% 이상' 같은 기준을 미리 정해 정밀도·FP를 함께 보고하세요.
thresholds <- seq(0.01, 0.99, by = 0.01)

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
  
  # 성능지표 계산
  accuracy <- (TP + TN) / (TP + TN + FP + FN)
  recall <- TP / (TP + FN)
  specificity <- TN / (TN + FP)
# [확인] 0.50 행의 네 칸과 재현율·정밀도·F1이 confusionMatrix와 일치합니다. 현재 데이터에서는 정밀도가 NA가 되는 임계값이 없습니다.
  precision <- ifelse(TP + FP == 0, NA, TP / (TP + FP))
  f1 <- ifelse(2 * TP + FP + FN == 0, 0, (2 * TP) / (2 * TP + FP + FN))
  
  # 결과 저장
  threshold_results <- rbind(
    threshold_results,
    data.frame(
      Threshold = t,
      Accuracy = accuracy,
      Recall = recall,
      Specificity = specificity,
      Precision = precision,
      F1 = f1,
      TP = TP,
      TN = TN,
      FP = FP,
      FN = FN,
      Predicted_Positive = TP + FP
    )
  )
}

head(threshold_results)

# F1-score 기준 내림차순 정렬
threshold_results[
  order(-threshold_results$F1),
][1:10, ]

# F1-score가 가장 높은 행 추출
# [확인] F1 최대는 동률 없이 0.21(F1 0.470) 하나입니다. 0.50 → 0.21: TP +2,251명, FP +4,513명(655 → 5,168).
#   재현율 +45.4%p, 정밀도 −19.1%p, 정확도 −6.5%p. 같은 valid에서 고른 값이라 낙관적이므로 최종 성능은 test로 보고하세요.
best_row <- threshold_results[
  which.max(threshold_results$F1),
]

# 최적 임계값
best_threshold <- best_row$Threshold

print(best_threshold)
print(best_row)

# [권장] source()로 실행하면 이 그림은 출력되지 않습니다. p_thr <- ggplot(...)로 저장하고
#   ggsave("results/figures/lr_threshold.png", p_thr, width = 8, height = 5, dpi = 150)로 파일을 남기세요.
#   0.50과 0.21 지점에 재현율·정밀도·TP/FP를 직접 표시하면 기준 변경의 대가가 잘 보입니다.
ggplot(threshold_results, aes(x = Threshold)) +
  
  geom_line(
    aes(y = Accuracy, color = "Accuracy"),
    linewidth = 1
  ) +
  
  geom_line(
    aes(y = Recall, color = "Recall"),
    linewidth = 1
  ) +
  
  geom_line(
    aes(y = Precision, color = "Precision"),
    linewidth = 1
  ) +
  
  geom_line(
    aes(y = F1, color = "F1-score"),
    linewidth = 1.2
  ) +
  
  # 기존 임계값
  geom_vline(
    xintercept = 0.5,
    linetype = "dashed",
    color = "gray40"
  ) +
  
  # 최적 임계값
  geom_vline(
    xintercept = best_threshold,
    linetype = "dashed",
    color = "red"
  ) +
  
  scale_color_manual(
    values = c(
      "Accuracy" = "gray40",
      "Recall" = "steelblue",
      "Precision" = "darkgreen",
      "F1-score" = "darkorange"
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

# 최적 임계값 적용
logistic_optimized_pred <- factor(
  ifelse(
    logistic_valid_prob >= best_threshold,
    1,
    0
  ),
  levels = c(0, 1)
)

# 혼동행렬
logistic_optimized_cm <- confusionMatrix(
  data = logistic_optimized_pred,
  reference = validDF$diabetes,
  positive = "1"
)
print(logistic_optimized_cm)

# LR-02 결과표 생성
optimized_result <- data.frame(
  Model = "Logistic Regression",
  Dataset = "Validation",
  Threshold = best_threshold,
  Accuracy = unname(logistic_optimized_cm$overall["Accuracy"]),
  Recall = unname(logistic_optimized_cm$byClass["Sensitivity"]),
  Specificity = unname(logistic_optimized_cm$byClass["Specificity"]),
  Precision = unname(logistic_optimized_cm$byClass["Precision"]),
  F1 = unname(logistic_optimized_cm$byClass["F1"]),
  ROC_AUC = as.numeric(logistic_valid_auc),
  PR_AUC = logistic_valid_prauc,
  Actual_Positive = sum(validDF$diabetes == "1"),
  Predicted_Positive = sum(logistic_optimized_pred == "1"),
  Experiment = "LR-02",
  Method = "Threshold Optimization"
)

# 기존 결과와 비교
# [오류] baseline_result가 어디에도 정의되지 않아 새 세션에서 "object not found"로 멈춥니다(아래 improvement도 동일).
#   logistic_result(12열)를 그대로 넣어도 optimized_result(14열)와 열 수가 달라 rbind가 실패합니다. 아래 한 줄로 해결됩니다(실행 확인).
#     baseline_result <- cbind(logistic_result, Experiment = "LR-01", Method = "Baseline")
#   이전 세션 객체로 뽑은 수치가 있다면 새 세션에서 다시 뽑으세요.
lr_results <- rbind(
  baseline_result,
  optimized_result
)
print(lr_results)


# 개선량 비교
improvement <- data.frame(
  
  Metric = c(
    "Accuracy",
    "Recall",
    "Specificity",
    "Precision",
    "F1"
  ),
  
  Baseline = c(
    baseline_result$Accuracy,
    baseline_result$Recall,
    baseline_result$Specificity,
    baseline_result$Precision,
    baseline_result$F1
  ),
  
  Optimized = c(
    optimized_result$Accuracy,
    optimized_result$Recall,
    optimized_result$Specificity,
    optimized_result$Precision,
    optimized_result$F1
  )
)

# [참고] Difference는 0~1 척도 차이입니다. 정확도·재현율 등은 ×100 해서 %p로, F1은 원척도로 표기하세요.
improvement$Difference <-
  improvement$Optimized -
  improvement$Baseline

print(improvement)

# ==================================================
# 공통 모델 평가 함수
# ==================================================

# [권장] 공통 평가 함수 구조가 좋습니다. 165·399행도 caret::를 붙여 통일하고, threshold 기본값(0.30)은 없애서
#   호출할 때마다 명시하게 하세요. 결과에 Dataset·평가 인원 열을 넣으면 표를 합칠 때 헷갈리지 않습니다.
#   (확인: TP/TN/FP/FN 칸 읽는 방향이 맞고, 세 모델 모두 TP+FN=4,953, 합계 34,874)
evaluate_model <- function(model_name, prob, actual, threshold = 0.30) {
  
  # 양성 예측 확률을 클래스로 변환
  pred <- factor(
    ifelse(prob >= threshold, 1, 0),
    levels = c(0, 1)
  )
  
  # 혼동행렬
  cm <- caret::confusionMatrix(
    data = pred,
    reference = actual,
    positive = "1"
  )
  
  # ROC-AUC
  roc_obj <- pROC::roc(
    response = actual,
    predictor = prob,
    levels = c("0", "1"),
    direction = "<",
    quiet = TRUE
  )
  
  # PR-AUC
  pr_obj <- PRROC::pr.curve(
    scores.class0 = prob[actual == "1"],
    scores.class1 = prob[actual == "0"],
    curve = FALSE
  )
  
  # 평가 결과 정리
  result <- data.frame(
    Model = model_name,
    Threshold = threshold,
    
    Accuracy = unname(cm$overall["Accuracy"]),
    Recall = unname(cm$byClass["Sensitivity"]),
    Specificity = unname(cm$byClass["Specificity"]),
    Precision = unname(cm$byClass["Precision"]),
    F1 = unname(cm$byClass["F1"]),
    
    ROC_AUC = as.numeric(pROC::auc(roc_obj)),
    PR_AUC = pr_obj$auc.integral,
    
    TP = as.numeric(cm$table["1", "1"]),
    TN = as.numeric(cm$table["0", "0"]),
    FP = as.numeric(cm$table["1", "0"]),
    FN = as.numeric(cm$table["0", "1"]),
    
    Actual_Positive = sum(actual == "1"),
    Predicted_Positive = sum(pred == "1")
  )
  
  return(result)
}

# ==================================================
# LR-04-A. Baseline (Threshold = 0.30)
# ==================================================

# [권장] 0.30은 best_threshold(0.21)와 연결되지 않은 고정값입니다. 정한 근거를 기록하세요.
#   입력항 비교는 임계값과 무관한 ROC-AUC·PR로 먼저 판단하고 0.30 지표는 보조로 쓰세요(Baseline 0.30: 재현율 45.4%, F1 0.446).
fixed_threshold <- 0.30

baseline_030 <- evaluate_model(
  model_name = "Baseline",
  prob = logistic_valid_prob,
  actual = validDF$diabetes,
  threshold = fixed_threshold
)

print(baseline_030)

# ==================================================
# LR-04-B. BMI Polynomial
# ==================================================

# [결과] BMI² 효과는 분명합니다: 우도비검정 이탈도 감소 972.5(df 1, p<2e-16), AIC 89,474 → 88,504,
#   ROC-AUC 0.826 → 0.830, PR 0.428 → 0.446. 꼭짓점이 BMI ≈ 53이라 그 이후 위험이 내려가는 모양입니다.
#   BMI 53 초과는 train의 0.58%(1,008명)뿐이고 2차식은 대칭 곡선을 강제하므로, BMI별 예측확률 곡선에 구간별 실제 양성률을 겹쳐 보여 주고
#   splines::ns(bmi, 4)도 비교해 보세요. 실험 ID가 아래 모델과 같은 LR-04-B라 구분이 필요합니다.
logistic_poly_bmi <- glm(
  diabetes ~ . + I(bmi^2),
  data = fitDF,
  family = binomial(link = "logit")
)

summary(logistic_poly_bmi)

# 검증 데이터 예측
prob_poly_bmi <- predict(
  logistic_poly_bmi,
  newdata = validDF,
  type = "response"
)

# 성능 평가
result_poly_bmi <- evaluate_model(
  model_name = "BMI Polynomial",
  prob = prob_poly_bmi,
  actual = validDF$diabetes,
  threshold = fixed_threshold
)

print(result_poly_bmi)



# ==================================================
# LR-04-B. All Polynomial Terms
# ==================================================

# [결과] 건강 일수 제곱항은 추가 효과가 없습니다: BMI² 모델 대비 이탈도 감소 4.33(df 2, p=0.115), AIC 거의 동일,
#   0.30 기준 F1 0.458 → 0.457. → BMI² 모델 채택, 이 모델은 '시도했으나 개선 없음'으로 보고하세요.
#   세 모델 비교는 anova(logistic_model, logistic_poly_bmi, logistic_poly_all, test = "LRT")가 수업 범위에 맞습니다.
logistic_poly_all <- glm(
  diabetes ~ . +
    I(bmi^2) +
    I(ment_hlth^2) +
    I(phys_hlth^2),
  
  data = fitDF,
  family = binomial(link = "logit")
)

summary(logistic_poly_all)

prob_poly_all <- predict(
  logistic_poly_all,
  newdata = validDF,
  type = "response"
)

result_poly_all <- evaluate_model(
  model_name = "All Polynomial",
  prob = prob_poly_all,
  actual = validDF$diabetes,
  threshold = fixed_threshold
)

print(result_poly_all)
#  비교표·혼동행렬·계수표는 CSV로, 임계값 곡선·ROC/PR은 그림 파일로 저장하고 모델 식·임계값·패키지 버전을 남기세요.