# ==================================================
# 모델링 5. 단계별 성능 그림과 Test 최종 평가
#   11. 모델별 개발 과정 그림 (LR · DT · RF · 앙상블)
#   12. Test 최종 평가: 선정 임계값 / 0.50 / 재현율 80% 임계값
#   13. 최종 모델 비교와 Validation vs Test 그림
# 앞 단계가 저장한 results/tables/*.csv와 results/models/*_final.rds만 읽으므로 단독 실행도 된다.
# 단독 실행: READY_FROM=csv Rscript R/modeling_visualization.R   (전체 실행은 main.R)
# 결과: results/tables/model_*.csv, test_*.csv, results/plots/model_*.png
# ==================================================

if (!exists("modeling_common_loaded")) source("R/modeling_common.R", encoding = "UTF-8")

read_table <- function(name) read.csv(file.path(TABLE_DIR, name), check.names = FALSE)
pick <- function(df, models) df[match(models, df$Model), ]          # Model 이름 순서대로 행 선택
relabel <- function(df, labels) { df$Model <- labels; rownames(df) <- NULL; df }

# ==================================================
# 11. 모델별 개발 과정 (Validation)
# 같은 표로 두 가지 그림: 단계별(x = 단계, 색 = 지표) / 지표별(x = 지표, 색 = 단계)
# ==================================================
lr_dev <- read_table("lr_final_5model_comparison.csv")
lr_dev <- relabel(lr_dev, sprintf("%s\n(%.2f)", c("Baseline", "Best", "Balanced", "Fixed", "BMI²"),
                                  lr_dev$Threshold))

dt_path  <- read_table("dt_tuning_path.csv")
dt_thr   <- read_table("dt_final_comparison.csv")
dt_dev <- bind_rows(
  pick(dt_path, c("DT CP 0.001", "DT CP 0.0001", "DT Depth 10", "DT Minsplit 200", "DT Minbucket 50")),
  dt_thr[dt_thr$Method %in% c("Best Threshold", "PR Balance"), ])
dt_dev <- relabel(dt_dev, c("CP\n0.001", "CP\n0.0001", "Depth\n10", "Minsplit\n200", "Minbucket\n50",
                            sprintf("Best\n%.2f", dt_dev$Threshold[6]),
                            sprintf("Balanced\n%.2f", dt_dev$Threshold[7])))

rf_tune <- read_table("rf_tuning_comparison.csv")
rf_thr  <- read_table("rf_final_comparison.csv")
rf_dev <- bind_rows(
  pick(rf_tune, c("RF Ntree 300", "RF Ntree 200", "RF Mtry 4", "RF Nodesize 20", "RF Maxnodes Default")),
  rf_thr[rf_thr$Method %in% c("Best Threshold", "PR Balance"), ])
rf_dev <- relabel(rf_dev, c("Baseline\n300 Trees", "Ntree\n200", "Mtry\n4", "Nodesize\n20",
                            "Maxnodes\nDefault", sprintf("Best\n%.2f", rf_dev$Threshold[6]),
                            sprintf("Balanced\n%.2f", rf_dev$Threshold[7])))

ens_dev <- read_table("ens_combination_comparison.csv")    # LR, DT, RF, LR+DT+RF, LR+DT, LR+RF, DT+RF

development <- list(
  lr  = list(lr_dev,  "Logistic Regression", "Threshold Optimization & Polynomial Feature"),
  dt  = list(dt_dev,  "Decision Tree",       "Tree Growth & Threshold Optimization"),
  rf  = list(rf_dev,  "Random Forest",       "Hyperparameter & Threshold Optimization"),
  ensemble = list(ens_dev, "Ensemble",       "Soft Voting & Model Combination | Threshold = 0.50")
)
for (key in names(development)) {
  d <- development[[key]]
  write.csv(d[[1]], file.path(TABLE_DIR, paste0("model_", key, "_development.csv")), row.names = FALSE)
  save_plot(plot_model_steps(d[[1]], paste(d[[2]], "- Model Development"), d[[3]]),
            paste0("model_", key, "_development"), width = 12)
  save_plot(plot_metric_lines(d[[1]], paste(d[[2]], "- Model Comparison"), d[[3]]) +
              guides(color = guide_legend(nrow = 2)),
            paste0("model_", key, "_development_v2"), width = 12)
}

# ==================================================
# 12. Test 최종 평가
# 모델과 임계값은 모두 Validation에서 정했다. Test에는 한 번만 적용하고 결과를 보고 바꾸지 않는다.
#   Selected : 각 모델 선정 임계값 (LR 고정 0.27, DT·RF·앙상블 F1 최대)
#   Default  : 0.50
#   Recall80 : Validation에서 당뇨 환자의 80%를 찾는 임계값 (선별검사 목적)
# ==================================================
finals <- load_finals(c("LR", "DT", "RF", "ENS"))
names(finals) <- c("LR", "DT", "RF", "Ensemble")

# 양성 확률을 높은 순으로 줄 세웠을 때 양성의 target 비율째 값 → 그 이상을 양성으로 보면 재현율 ≥ target
recall_threshold <- function(prob, actual, target = 0.80) {
  pos <- sort(prob[actual == "1"], decreasing = TRUE)
  pos[ceiling(target * length(pos))]
}
threshold_compare <- data.frame(
  Model    = names(finals),
  Default  = 0.50,
  Selected = vapply(finals, `[[`, numeric(1), "threshold"),
  Recall80 = vapply(finals, function(m) recall_threshold(m$valid_prob, validDF$diabetes), numeric(1)),
  row.names = NULL
)
print(threshold_compare, digits = 3)

evaluate_rule <- function(rule, dataset = "Test") {
  bind_rows(lapply(names(finals), function(m) {
    prob   <- if (dataset == "Test") finals[[m]]$test_prob else finals[[m]]$valid_prob
    actual <- if (dataset == "Test") test$diabetes else validDF$diabetes
    evaluate_model(m, prob, actual, threshold_compare[[rule]][threshold_compare$Model == m],
                   dataset, experiment = c(Selected = "TEST-01", Default = "TEST-02", Recall80 = "TEST-03")[[rule]], method = rule)
  }))
}
test_final_compare    <- evaluate_rule("Selected")    # TEST-01
test_default_compare  <- evaluate_rule("Default")     # TEST-02
test_recall80_compare <- evaluate_rule("Recall80")    # TEST-03
test_all <- bind_rows(test_final_compare, test_default_compare, test_recall80_compare)
show(test_all, "Method")
write.csv(test_all, file.path(TABLE_DIR, "test_final_evaluation.csv"), row.names = FALSE)

# ==================================================
# 13. 최종 모델 비교 (Test, 선정 임계값)와 Validation vs Test
# ==================================================
save_plot(plot_model_steps(test_final_compare, "Final Model Performance - Test",
                           "Selected Threshold | Test Dataset"), "model_test_final", width = 12)
save_plot(plot_metric_lines(test_final_compare, "Final Model Performance - Test",
                            "Selected Threshold | Test Dataset"), "model_test_final_v2", width = 12)

validation_test_compare <- bind_rows(evaluate_rule("Selected", "Validation"), test_final_compare)
write.csv(validation_test_compare, file.path(TABLE_DIR, "model_validation_vs_test.csv"), row.names = FALSE)

vt_metrics <- c("Recall", "Precision", "F1", "ROC_AUC", "PR_AUC")
vt_long <- to_long(validation_test_compare, "Model", vt_metrics)
vt_long$Dataset <- factor(rep(validation_test_compare$Dataset, length(vt_metrics)),
                          levels = c("Validation", "Test"))
save_plot(ggplot(vt_long, aes(Metric, Score, fill = Dataset)) +
            geom_col(position = "dodge", width = 0.7) +
            facet_wrap(~ Label, ncol = 2) +
            scale_fill_manual(values = c(Validation = "#4682B4", Test = "#2E8B57")) +
            scale_y_continuous(breaks = seq(0, 1, 0.2)) +
            coord_cartesian(ylim = c(0, 1)) +
            labs(title = "Validation vs. Test Performance", subtitle = "Generalization Performance Comparison",
                 x = "Evaluation Metric", y = "Score", fill = NULL) +
            theme_minimal(base_size = 14) +
            theme(plot.title = element_text(face = "bold"), strip.text = element_text(face = "bold"),
                  legend.position = "bottom"),
          "model_validation_vs_test", width = 12, height = 8)
message("모델링 완료. 결과는 results/tables/, results/plots/ 에 있습니다.")
