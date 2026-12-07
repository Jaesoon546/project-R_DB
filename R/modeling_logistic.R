# ==================================================
# 모델링 1. 로지스틱 회귀 (LR-01 ~ LR-05)
#   LR-01 기본 모델(임계값 0.50) → LR-02 F1 최대 임계값 → LR-03 Precision-Recall 균형 임계값
#   → LR-04-A 고정 임계값(F1 최대와 PR 균형의 중간) → LR-04-B/C 다항항 → LR-05 BMI 스플라인
# 단독 실행: READY_FROM=csv Rscript R/modeling_logistic.R   (전체 실행은 main.R)
# 결과: results/tables/lr_*.csv, results/plots/lr_*.png, results/models/lr_final.rds
# ==================================================

if (!exists("modeling_common_loaded")) source("R/modeling_common.R", encoding = "UTF-8")
library(splines)   # LR-05 자연 스플라인 ns()

# 로지스틱 학습 + Validation 예측 확률
fit_lr <- function(formula) {
  model <- glm(formula, data = fitDF, family = binomial(link = "logit"))
  stopifnot(model$converged, !anyNA(coef(model)))
  list(model = model, prob = predict(model, newdata = validDF, type = "response"))
}

# ==================================================
# LR-01. 기본 모델 (모든 설명변수, 임계값 0.50)
# ==================================================
lr_base <- fit_lr(diabetes ~ .)
logistic_model      <- lr_base$model
logistic_valid_prob <- lr_base$prob
summary(logistic_model)

# 회귀계수 → 당뇨 가능성 배수 exp(계수)와 95% 신뢰구간
coef_table <- summary(logistic_model)$coefficients
logistic_coef <- data.frame(
  Variable = rownames(coef_table),
  Estimate = coef_table[, 1], Std_Error = coef_table[, 2],
  Z_value  = coef_table[, 3], P_value   = coef_table[, 4],
  당뇨가능성_배수 = exp(coef_table[, 1]),
  CI_Lower = exp(coef_table[, 1] - 1.96 * coef_table[, 2]),
  CI_Upper = exp(coef_table[, 1] + 1.96 * coef_table[, 2]),
  row.names = NULL, check.names = FALSE
)
print(logistic_coef, digits = 3)
write.csv(logistic_coef, file.path(TABLE_DIR, "lr_coefficients.csv"), row.names = FALSE)

# BMI가 5 오를 때 당뇨 가능성 배수
bmi_b <- coef_table["bmi", 1]; bmi_se <- coef_table["bmi", 2]
bmi_5_effect <- data.frame(Variable = "BMI (+5)", 당뇨가능성_배수 = exp(5 * bmi_b),
                           CI_Lower = exp(5 * (bmi_b - 1.96 * bmi_se)),
                           CI_Upper = exp(5 * (bmi_b + 1.96 * bmi_se)), check.names = FALSE)
print(bmi_5_effect, digits = 3)

baseline_result <- evaluate_model("LR (0.50)", logistic_valid_prob, validDF$diabetes, 0.50,
                                  experiment = "LR-01", method = "Baseline")

# ==================================================
# LR-02 · LR-03. 임계값 탐색 (F1 최대 / Precision-Recall 균형)
# 양성이 14%뿐이라 0.50에서는 재현율이 낮다. Validation에서 임계값을 다시 고른다.
# ==================================================
lr_sweep <- threshold_sweep(logistic_valid_prob, validDF$diabetes)
lr_picks <- pick_thresholds(lr_sweep)
best_threshold     <- lr_picks$best_f1
balanced_threshold <- lr_picks$balanced
print(head(lr_sweep[order(-lr_sweep$F1), ], 10), row.names = FALSE, digits = 4)

optimized_result <- evaluate_model("LR (F1 max)", logistic_valid_prob, validDF$diabetes,
                                   best_threshold, experiment = "LR-02",
                                   method = "Threshold Optimization")
balanced_result  <- evaluate_model("LR (PR balance)", logistic_valid_prob, validDF$diabetes,
                                   balanced_threshold, experiment = "LR-03",
                                   method = "Precision-Recall Balance")
lr_results <- bind_rows(baseline_result, optimized_result, balanced_result)
show(lr_results)

save_plot(plot_threshold(lr_sweep, lr_picks, "Logistic Regression - Threshold Optimization"),
          "lr_threshold_curve")
save_plot(plot_metric_lines(lr_results, "Logistic Regression - Threshold Comparison",
                            label_col = "Method", metrics = METRICS[1:5]),
          "lr_threshold_compare")

# ==================================================
# LR-04-A. 고정 임계값
# F1 최대 임계값과 PR 균형 임계값의 중간값으로 고정하고,
# 이후 모델 구조 비교(LR-04-B ~ LR-05)는 모두 이 임계값으로 평가한다.
# ==================================================
fixed_threshold <- round((best_threshold + balanced_threshold) / 2, 2)
message(sprintf("고정 임계값 = (F1 최대 %.2f + PR 균형 %.2f) / 2 = %.2f",
                best_threshold, balanced_threshold, fixed_threshold))
fixed_result <- evaluate_model("LR (fixed)", logistic_valid_prob, validDF$diabetes,
                               fixed_threshold, experiment = "LR-04-A", method = "Fixed Threshold")

# ==================================================
# LR-04-B · LR-04-C · LR-05. 모델 구조 비교 (고정 임계값)
#   B: BMI 제곱항  C: BMI·정신·신체 건강일수 제곱항  LR-05: BMI 자연 스플라인(df = 4)
# BMI와 당뇨의 관계가 직선이 아닐 수 있는지 확인한다.
# ==================================================
structure_formulas <- list(
  "LR-04-B" = c("LR + BMI²",          "BMI Polynomial",    "diabetes ~ . + I(bmi^2)"),
  "LR-04-C" = c("LR + All Poly",      "All Polynomial",    "diabetes ~ . + I(bmi^2) + I(ment_hlth^2) + I(phys_hlth^2)"),
  "LR-05"   = c("LR + BMI Spline",    "BMI Spline (df=4)", "diabetes ~ . - bmi + ns(bmi, df = 4)")
)
lr_structure_fits <- list()
lr_structure <- fixed_result
for (exp_id in names(structure_formulas)) {
  f <- structure_formulas[[exp_id]]
  lr_structure_fits[[exp_id]] <- fit_lr(as.formula(f[3]))
  lr_structure <- bind_rows(lr_structure, evaluate_model(
    f[1], lr_structure_fits[[exp_id]]$prob, validDF$diabetes, fixed_threshold,
    experiment = exp_id, method = f[2]))
}
show(lr_structure)
write.csv(lr_structure, file.path(TABLE_DIR, "lr_structure_comparison.csv"), row.names = FALSE)

logistic_poly_bmi <- lr_structure_fits[["LR-04-B"]]$model
prob_poly_bmi     <- lr_structure_fits[["LR-04-B"]]$prob
poly_bmi_result   <- lr_structure[lr_structure$Experiment == "LR-04-B", ]

# ==================================================
# LR 최종 비교 (팀 선정 5개)
# ==================================================
final_compare <- bind_rows(baseline_result, optimized_result, balanced_result,
                           fixed_result, poly_bmi_result)
final_compare$Model_Label <- c(sprintf("LR (%.2f)", final_compare$Threshold[1:4]),
                               sprintf("LR + BMI² (%.2f)", final_compare$Threshold[5]))
show(final_compare, "Model_Label")
write.csv(final_compare, file.path(TABLE_DIR, "lr_final_5model_comparison.csv"), row.names = FALSE)
save_plot(plot_metric_lines(final_compare, "Logistic Regression - Final Performance Comparison",
                            "Threshold Optimization and BMI Polynomial", label_col = "Model_Label"),
          "lr_final_comparison")

# 앙상블·Test 평가에 넘길 최종 LR: BMI² 모델 + 고정 임계값
saveRDS(list(name = "LR + BMI²", model = logistic_poly_bmi, threshold = fixed_threshold,
             valid_prob = prob_poly_bmi,
             test_prob = predict(logistic_poly_bmi, newdata = test, type = "response")),
        file.path(MODEL_DIR, "lr_final.rds"))
message("LR 완료: results/models/lr_final.rds")
