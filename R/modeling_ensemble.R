# ==================================================
# 모델링 4. 앙상블과 최종 평가 (ENS-01 ~ ENS-03, Test)
#   ENS-01 LR + DT + RF 확률 단순 평균 → ENS-02 모델 조합별 비교 → ENS-03 앙상블 임계값
#   → 최종 비교: Validation에서 고른 모델·임계값을 Test에 한 번만 적용
# 앞의 세 파일이 저장한 results/models/{lr,dt,rf}_final.rds를 읽는다 (main.R은 순서대로 실행).
# 단독 실행: READY_FROM=csv Rscript R/modeling_ensemble.R
# 결과: results/tables/ens_*.csv, final_*.csv, results/plots/ens_*.png, final_*.png
# ==================================================

if (!exists("modeling_common_loaded")) source("R/modeling_common.R", encoding = "UTF-8")

# 각 모델의 최종 결과: 모델명, 임계값, Validation·Test 예측 확률
final_files <- setNames(file.path(MODEL_DIR, c("lr_final.rds", "dt_final.rds", "rf_final.rds")),
                        c("LR", "DT", "RF"))
missing <- final_files[!file.exists(final_files)]
if (length(missing)) {
  stop("먼저 실행할 파일이 있습니다: ", paste(missing, collapse = ", "),
       "\n  → R/modeling_logistic.R, R/modeling_tree.R, R/modeling_rf.R 순서로 실행하거나 main.R을 쓰세요.")
}
finals <- lapply(final_files, readRDS)
stopifnot(length(finals) == 3)
for (m in finals) stopifnot(length(m$valid_prob) == nrow(validDF), length(m$test_prob) == nrow(test))

lr_valid <- finals$LR$valid_prob     # LR + BMI²
dt_valid <- finals$DT$valid_prob     # DT 최종 구조 (minbucket 50)
rf_valid <- finals$RF$valid_prob     # RF 최종 구조 (nodesize 20)

# ==================================================
# ENS-01 · ENS-02. 확률 단순 평균 앙상블과 모델 조합 비교 (임계값 0.50)
# 서로 다른 방식의 모델은 틀리는 사람이 달라서 평균을 내면 순위(AUC)가 안정된다.
# ==================================================
ensemble_prob <- (lr_valid + dt_valid + rf_valid) / 3
ensemble_combination_probs <- list(
  "LR + DT"      = (lr_valid + dt_valid) / 2,
  "LR + RF"      = (lr_valid + rf_valid) / 2,
  "DT + RF"      = (dt_valid + rf_valid) / 2,
  "LR + DT + RF" = ensemble_prob
)
ensemble_combination_compare <- bind_rows(lapply(names(ensemble_combination_probs), function(m)
  evaluate_model(m, ensemble_combination_probs[[m]], validDF$diabetes, 0.50,
                 experiment = if (m == "LR + DT + RF") "ENS-01" else "ENS-02", method = m)))
show(ensemble_combination_compare)
write.csv(ensemble_combination_compare, file.path(TABLE_DIR, "ens_combination_comparison.csv"),
          row.names = FALSE)

combination_long <- to_long(ensemble_combination_compare, "Model", KEY_METRICS)
save_plot(ggplot(combination_long, aes(Label, Score, color = Metric, group = Metric)) +
            geom_line(linewidth = 1.1) + geom_point(size = 2.5) +
            scale_color_manual(values = c(F1 = "darkorange", ROC_AUC = "steelblue", PR_AUC = "seagreen")) +
            labs(title = "Ensemble - Model Combination", subtitle = "Equal Weight | Threshold = 0.50",
                 x = "Model Combination", y = "Score", color = NULL) +
            theme_minimal(base_size = 12) + theme(legend.position = "bottom"),
          "ens_02_combination")

# ==================================================
# ENS-03. 앙상블 임계값 (F1 최대·PR 균형)
# ==================================================
ens_sweep <- threshold_sweep(ensemble_prob, validDF$diabetes)
ens_picks <- pick_thresholds(ens_sweep)
ens_threshold <- ens_picks$best_f1
save_plot(plot_threshold(ens_sweep, ens_picks, "Ensemble (LR + DT + RF) - Threshold Optimization"),
          "ens_03_threshold_curve")

# ==================================================
# 최종 비교: Validation에서 고른 임계값을 Test(74,715명)에 한 번만 적용
# Test 결과를 보고 모델이나 임계값을 다시 바꾸지 않는다.
#   LR + BMI² : 고정 임계값(F1 최대와 PR 균형의 중간)  DT·RF·앙상블: F1 최대 임계값
# ==================================================
final_models <- c(finals, list(ENS = list(
  name = "Ensemble (LR + DT + RF)", threshold = ens_threshold, valid_prob = ensemble_prob,
  test_prob = (finals$LR$test_prob + finals$DT$test_prob + finals$RF$test_prob) / 3)))

final_compare_all <- bind_rows(lapply(final_models, function(m) bind_rows(
  evaluate_model(m$name, m$valid_prob, validDF$diabetes, m$threshold, "Validation", "FINAL", "Validation"),
  evaluate_model(m$name, m$test_prob,  test$diabetes,    m$threshold, "Test",       "FINAL", "Test"))))
print(final_compare_all[c("Dataset", "Model", "Threshold", METRICS, "TP", "FP", "FN", "TN")],
      row.names = FALSE, digits = 4)
write.csv(final_compare_all, file.path(TABLE_DIR, "final_model_comparison.csv"), row.names = FALSE)

final_test <- subset(final_compare_all, Dataset == "Test")
final_test$Model_Label <- sprintf("%s (%.2f)", final_test$Model, final_test$Threshold)
save_plot(plot_metric_lines(final_test, "Final Model Comparison - Test Set",
                            "Thresholds chosen on Validation, applied once to Test",
                            label_col = "Model_Label"),
          "final_model_comparison_test")

# Validation → Test 성능 차이 (클수록 Validation에 맞춰진 것)
gap <- merge(subset(final_compare_all, Dataset == "Validation")[c("Model", KEY_METRICS)],
             final_test[c("Model", KEY_METRICS)], by = "Model", suffixes = c("_Valid", "_Test"))
print(gap, row.names = FALSE, digits = 4)
message("모델링 완료. 결과는 results/tables/, results/plots/ 에 있습니다.")
