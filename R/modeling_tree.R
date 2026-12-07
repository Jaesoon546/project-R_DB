# ==================================================
# 모델링 2. 의사결정트리 (DT-01 ~ DT-08)
#   DT-01 기본(cp 0.01) → DT-02/03 cp 0.001/0.0001 → DT-04 maxdepth → DT-05 minsplit
#   → DT-06 minbucket → DT-07 임계값(F1 최대·PR 균형) → DT-08 사전확률 50:50
# 하이퍼파라미터는 이전 단계에서 고른 값을 이어받는다 (팀 선정값: depth 10, minsplit 200, minbucket 50).
# 단독 실행: READY_FROM=csv Rscript R/modeling_tree.R   (전체 실행은 main.R)
# 결과: results/tables/dt_*.csv, results/plots/dt_*.png, results/models/dt_final.rds
# ==================================================

if (!exists("modeling_common_loaded")) source("R/modeling_common.R", encoding = "UTF-8")
library(rpart)

# 트리 학습 → Validation 예측 → 평가 + 구조 정보를 한 번에.
# xval = 0: 교차검증 오차(xerror)는 쓰지 않으므로 끈다. 만들어지는 트리는 같고 실행만 빨라진다.
run_dt <- function(name, experiment, method, cp = 0.01, maxdepth = 30, minsplit = 20,
                   minbucket = 7, prior = NULL, threshold = 0.50) {
  set.seed(42)
  args <- list(diabetes ~ ., data = fitDF, method = "class")
  if (!is.null(prior)) args$parms <- list(prior = prior)
  model <- do.call(rpart, c(args, list(
                 control = rpart.control(cp = cp, maxdepth = maxdepth, minsplit = minsplit,
                                         minbucket = minbucket, xval = 0))))
  prob <- dt_prob(model, validDF)
  info <- tree_info(model)
  result <- evaluate_model(name, prob, validDF$diabetes, threshold,
                           experiment = experiment, method = method,
                           CP = cp, Maxdepth = maxdepth, Minsplit = minsplit, Minbucket = minbucket,
                           Actual_Depth = info$Actual_Depth, Total_Nodes = info$Total_Nodes,
                           Leaf_Nodes = info$Leaf_Nodes)
  list(model = model, prob = prob, result = result)
}
dt_cols <- c("CP", "Maxdepth", "Minsplit", "Minbucket", "Actual_Depth", "Total_Nodes")

# ==================================================
# DT-01 ~ DT-03. 기본 모델과 cp(복잡도) 조정
# cp가 작을수록 더 잘게 나눈다. 기본값 0.01에서는 양성 14%를 나누지 못해 뿌리 노드만 남는다.
# ==================================================
dt_01 <- run_dt("DT Baseline", "DT-01", "Baseline (cp 0.01)", cp = 0.01)
dt_02 <- run_dt("DT CP 0.001", "DT-02", "CP Adjustment (0.001)", cp = 0.001)
dt_03 <- run_dt("DT CP 0.0001", "DT-03", "CP Adjustment (0.0001)", cp = 0.0001)
dt_cp_compare <- bind_rows(dt_01$result, dt_02$result, dt_03$result)
show(dt_cp_compare, dt_cols)
save_tree_plot(dt_01$model, "dt_01_baseline_tree", "Decision Tree - Baseline")
save_tree_plot(dt_02$model, "dt_02_cp0.001_tree", "Decision Tree - CP 0.001")

# PR-AUC가 더 높은 cp를 기준 모델로
dt_base  <- if (dt_03$result$PR_AUC > dt_02$result$PR_AUC) dt_03 else dt_02
best_cp  <- dt_base$result$CP
message("선정 cp = ", best_cp, " (실제 깊이 ", dt_base$result$Actual_Depth, ")")

# ==================================================
# DT-04. maxdepth (최대 깊이) 조정 — 기준 모델 깊이보다 얕은 후보만
# ==================================================
depth_candidates <- c(5, 10, 15, 20)
depth_candidates <- depth_candidates[depth_candidates < dt_base$result$Actual_Depth]
if (length(depth_candidates) == 0) depth_candidates <- seq_len(dt_base$result$Actual_Depth - 1)

dt_depth_runs <- lapply(depth_candidates, function(d)
  run_dt(paste0("DT Depth ", d), "DT-04", paste0("Maxdepth ", d), cp = best_cp, maxdepth = d))
names(dt_depth_runs) <- depth_candidates
dt_depth_compare <- bind_rows(c(list(dt_base$result), lapply(dt_depth_runs, `[[`, "result")))
dt_depth_compare <- dt_depth_compare[order(dt_depth_compare$Maxdepth), ]
show(dt_depth_compare, dt_cols)
save_plot(plot_param(dt_depth_compare, "Maxdepth", "Decision Tree - Performance by Maxdepth"),
          "dt_04_maxdepth")

best_depth <- 10   # 팀 선정: PR-AUC가 높은 축에 들면서 노드 수가 적은 깊이

# ==================================================
# DT-05. minsplit (분할에 필요한 최소 표본 수) 조정
# ==================================================
dt_depth_best <- dt_depth_runs[[as.character(best_depth)]]
dt_minsplit_runs <- lapply(c(50, 100, 200), function(s)
  run_dt(paste0("DT Minsplit ", s), "DT-05", paste0("Minsplit ", s),
         cp = best_cp, maxdepth = best_depth, minsplit = s))
names(dt_minsplit_runs) <- c(50, 100, 200)
dt_minsplit_compare <- bind_rows(c(list(dt_depth_best$result), lapply(dt_minsplit_runs, `[[`, "result")))
show(dt_minsplit_compare, dt_cols)
save_plot(plot_param(dt_minsplit_compare, "Minsplit", "Decision Tree - Performance by Minsplit"),
          "dt_05_minsplit")

best_minsplit <- 200   # 팀 선정: 성능은 비슷하고 노드 수가 가장 적음

# ==================================================
# DT-06. minbucket (리프 노드 최소 표본 수) 조정
# ==================================================
dt_minsplit_best <- dt_minsplit_runs[[as.character(best_minsplit)]]
dt_minbucket_runs <- lapply(c(20, 50, 100), function(b)
  run_dt(paste0("DT Minbucket ", b), "DT-06", paste0("Minbucket ", b),
         cp = best_cp, maxdepth = best_depth, minsplit = best_minsplit, minbucket = b))
names(dt_minbucket_runs) <- c(20, 50, 100)
dt_minbucket_compare <- bind_rows(c(list(dt_minsplit_best$result), lapply(dt_minbucket_runs, `[[`, "result")))
show(dt_minbucket_compare, dt_cols)
write.csv(dt_minbucket_compare, file.path(TABLE_DIR, "dt_minbucket_comparison.csv"), row.names = FALSE)
save_plot(plot_param(dt_minbucket_compare, "Minbucket", "Decision Tree - Performance by Minbucket"),
          "dt_06_minbucket")

best_minbucket <- 50   # 팀 선정 최종 구조
dt_final <- dt_minbucket_runs[[as.character(best_minbucket)]]
dt_final_model <- dt_final$model
dt_final_prob  <- dt_final$prob

# 하이퍼파라미터 단계별 요약 (DT-01 → 최종 구조)
dt_tuning_path <- bind_rows(dt_cp_compare, dt_depth_compare, dt_minsplit_compare, dt_minbucket_compare)
dt_tuning_path <- dt_tuning_path[!duplicated(dt_tuning_path$Model), ]
write.csv(dt_tuning_path, file.path(TABLE_DIR, "dt_tuning_path.csv"), row.names = FALSE)

# ==================================================
# DT-07. 임계값 조정 (최종 구조 모델)
# ==================================================
dt_sweep <- threshold_sweep(dt_final_prob, validDF$diabetes)
dt_picks <- pick_thresholds(dt_sweep)
dt_best_threshold     <- dt_picks$best_f1
dt_balanced_threshold <- dt_picks$balanced
save_plot(plot_threshold(dt_sweep, dt_picks, "Decision Tree - Threshold Optimization"),
          "dt_07_threshold_curve")

dt_threshold_compare <- bind_rows(
  evaluate_model("DT (0.50)", dt_final_prob, validDF$diabetes, 0.50,
                 experiment = "DT-07", method = "Final Structure"),
  evaluate_model(sprintf("DT (F1 max %.2f)", dt_best_threshold), dt_final_prob, validDF$diabetes,
                 dt_best_threshold, experiment = "DT-07", method = "Best Threshold"),
  evaluate_model(sprintf("DT (PR balance %.2f)", dt_balanced_threshold), dt_final_prob,
                 validDF$diabetes, dt_balanced_threshold, experiment = "DT-07", method = "PR Balance")
)

# ==================================================
# DT-08. 사전확률 50:50 (클래스 불균형 보정)
# 당뇨(14%)를 놓치는 비용을 키워 트리가 당뇨 쪽 분할을 더 찾도록 한다.
# ==================================================
dt_prior <- run_dt("DT Prior 50:50", "DT-08", "Prior 50:50", cp = best_cp, maxdepth = best_depth,
                   minsplit = best_minsplit, minbucket = best_minbucket, prior = c(0.5, 0.5))
dt_prior_compare <- bind_rows(dt_threshold_compare, dt_prior$result)
show(dt_prior_compare)
write.csv(dt_prior_compare, file.path(TABLE_DIR, "dt_final_comparison.csv"), row.names = FALSE)
save_plot(plot_metric_lines(dt_prior_compare, "Decision Tree - Threshold & Prior Comparison"),
          "dt_08_final_comparison")
save_tree_plot(dt_final_model, "dt_final_tree", "Decision Tree - Final (depth 10, minbucket 50)")

# 앙상블·Test 평가에 넘길 최종 DT: minbucket 50 구조 + F1 최대 임계값
saveRDS(list(name = "Decision Tree", model = dt_final_model, threshold = dt_best_threshold,
             valid_prob = dt_final_prob, test_prob = dt_prob(dt_final_model, test)),
        file.path(MODEL_DIR, "dt_final.rds"))
message("DT 완료: results/models/dt_final.rds (임계값 ", dt_best_threshold, ")")
