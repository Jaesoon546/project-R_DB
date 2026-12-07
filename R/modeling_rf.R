# ==================================================
# 모델링 3. 랜덤포레스트 (RF-01 ~ RF-06)
#   RF-01 기본(ntree 300) → RF-02 ntree → RF-03 mtry → RF-04 nodesize → RF-05 maxnodes
#   → RF-06 임계값(F1 최대·PR 균형)
# 하이퍼파라미터는 이전 단계 선정값을 이어받는다 (팀 선정값: ntree 200, mtry 4, nodesize 20).
# 단독 실행: READY_FROM=csv Rscript R/modeling_rf.R   (전체 실행은 main.R)
# 결과: results/tables/rf_*.csv, results/plots/rf_*.png, results/models/rf_final.rds
#
# 실행 시간: 처음 약 6~8분 (Fit 13.9만 행). 학습 결과(예측 확률)는 results/models/cache/에 저장해
#            다음 실행부터는 몇 초 만에 끝난다. 다시 학습하려면 MODEL_CACHE=0 을 붙인다.
#            나무 수백 그루짜리 모델 객체는 수백 MB라 기본으로 저장하지 않는다(SAVE_RF_MODEL=1이면 저장).
# ==================================================

if (!exists("modeling_common_loaded")) source("R/modeling_common.R", encoding = "UTF-8")

# 랜덤포레스트 학습 → Validation(필요하면 Test) 양성 확률. 모델 객체는 바로 버려 메모리를 아낀다.
fit_rf <- function(ntree = 200, mtry = 4, nodesize = 1, maxnodes = NULL, with_test = FALSE) {
  set.seed(42)
  model <- randomForest::randomForest(diabetes ~ ., data = fitDF, ntree = ntree, mtry = mtry,
                                      nodesize = nodesize, maxnodes = maxnodes)
  out <- list(valid_prob  = predict(model, newdata = validDF, type = "prob")[, "1"],
              leaf_counts = randomForest::treesize(model, terminal = TRUE))   # 나무별 리프 수
  if (with_test) out$test_prob <- predict(model, newdata = test, type = "prob")[, "1"]
  if (with_test && Sys.getenv("SAVE_RF_MODEL") == "1") {
    saveRDS(model, file.path(MODEL_DIR, "rf_final_model.rds"))
  }
  out
}

eval_rf <- function(prob, experiment, method, ...) {
  evaluate_model(paste("RF", method), prob, validDF$diabetes, 0.50,
                 experiment = experiment, method = method, ...)
}
rf_cols <- c("Ntree", "Mtry", "Nodesize", "Maxnodes")

# ==================================================
# RF-01 · RF-02. 기본 모델(ntree 300)과 나무 수 비교
# 300그루를 한 번 학습하고 앞쪽 100·150·…·300그루의 투표 비율로 나무 수 효과를 본다.
# (randomForest 기본값: mtry = floor(sqrt(21)) = 4, nodesize = 1)
# ==================================================
ntree_candidates <- seq(100, 300, by = 50)
rf_01 <- cached("rf_01_ntree300", {
  set.seed(42)
  model <- randomForest::randomForest(diabetes ~ ., data = fitDF, ntree = 300)
  votes <- predict(model, newdata = validDF, predict.all = TRUE)$individual   # 행 × 나무
  list(valid_prob = predict(model, newdata = validDF, type = "prob")[, "1"],
       ntree_probs = lapply(setNames(ntree_candidates, ntree_candidates),
                            function(n) rowMeans(votes[, 1:n, drop = FALSE] == "1")))
})
rf_prob <- rf_01$valid_prob
stopifnot(isTRUE(all.equal(unname(rf_01$ntree_probs[["300"]]), unname(rf_prob))))  # 300그루 = 기본 모델

rf_result <- eval_rf(rf_prob, "RF-01", "Baseline", Ntree = 300, Mtry = 4, Nodesize = 1)
rf_ntree_compare <- bind_rows(lapply(ntree_candidates, function(n)
  eval_rf(rf_01$ntree_probs[[as.character(n)]], "RF-02", paste0("Ntree ", n),
          Ntree = n, Mtry = 4, Nodesize = 1)))
show(rf_ntree_compare, rf_cols)
save_plot(plot_param(rf_ntree_compare, "Ntree", "Random Forest - Performance by Ntree"), "rf_02_ntree")

best_ntree <- 200   # 팀 선정: 200그루 이후 성능 변화가 거의 없음

# ==================================================
# RF-03. mtry (분할마다 고려하는 변수 수): 2, 4, 6
# mtry 4는 RF-02의 200그루 결과를 그대로 쓴다.
# ==================================================
rf_mtry_probs <- list("4" = rf_01$ntree_probs[[as.character(best_ntree)]])
for (m in c(2, 6)) {
  rf_mtry_probs[[as.character(m)]] <- cached(paste0("rf_03_mtry", m),
                                             fit_rf(best_ntree, mtry = m))$valid_prob
}
rf_mtry_compare <- bind_rows(lapply(c(2, 4, 6), function(m)
  eval_rf(rf_mtry_probs[[as.character(m)]], "RF-03", paste0("Mtry ", m),
          Ntree = best_ntree, Mtry = m, Nodesize = 1)))
show(rf_mtry_compare, rf_cols)

best_mtry <- 4   # 팀 선정

# ==================================================
# RF-04. nodesize (리프 노드 최소 표본 수): 1, 10, 20
# 값이 클수록 나무가 덜 자라 과적합이 줄고 확률이 매끄러워진다.
# ==================================================
rf_nodesize_probs <- list("1" = rf_mtry_probs[[as.character(best_mtry)]])
rf_nodesize_probs[["10"]] <- cached("rf_04_nodesize10",
                                    fit_rf(best_ntree, best_mtry, nodesize = 10))$valid_prob
rf_04_final <- cached("rf_04_nodesize20_v2",   # 최종 모델 후보라 Test 확률도 함께 계산
                      fit_rf(best_ntree, best_mtry, nodesize = 20, with_test = TRUE))
rf_nodesize_probs[["20"]] <- rf_04_final$valid_prob
rf_nodesize_compare <- bind_rows(lapply(c(1, 10, 20), function(s)
  eval_rf(rf_nodesize_probs[[as.character(s)]], "RF-04", paste0("Nodesize ", s),
          Ntree = best_ntree, Mtry = best_mtry, Nodesize = s)))
show(rf_nodesize_compare, rf_cols)
save_plot(plot_param(rf_nodesize_compare, "Nodesize", "Random Forest - Performance by Nodesize"),
          "rf_04_nodesize")

best_nodesize <- 20   # 팀 선정

# ==================================================
# RF-05. maxnodes (나무 하나의 최대 리프 수) 제한
# 팀 정의: RF-04 최종 모델(nodesize 20)의 나무별 리프 수 중앙값의 25%, 50%로 제한해 효과를 본다.
# ==================================================
# rf_leaf_counts는 업로드본에 정의가 없어 nodesize 20 모델의 treesize(terminal = TRUE)로 계산했다.
rf_leaf_counts <- rf_04_final$leaf_counts
maxnodes_candidates <- sort(unique(pmax(
  2,
  round(median(rf_leaf_counts) * c(0.25, 0.50))
)))
print(summary(rf_leaf_counts))
print(maxnodes_candidates)
rf_maxnodes_compare <- bind_rows(c(
  list(eval_rf(rf_04_final$valid_prob, "RF-05", "Maxnodes Default",
               Ntree = best_ntree, Mtry = best_mtry, Nodesize = best_nodesize, Maxnodes = NA)),
  lapply(maxnodes_candidates, function(n) {
    prob <- cached(paste0("rf_05_maxnodes", n),
                   fit_rf(best_ntree, best_mtry, best_nodesize, maxnodes = n))$valid_prob
    eval_rf(prob, "RF-05", paste0("Maxnodes ", n), Ntree = best_ntree, Mtry = best_mtry,
            Nodesize = best_nodesize, Maxnodes = n)
  })))
show(rf_maxnodes_compare, rf_cols)

rf_tuning <- bind_rows(rf_result, rf_ntree_compare, rf_mtry_compare, rf_nodesize_compare, rf_maxnodes_compare)
write.csv(rf_tuning, file.path(TABLE_DIR, "rf_tuning_comparison.csv"), row.names = FALSE)

# ==================================================
# RF-06. 임계값 조정 (최종 구조: ntree 200, mtry 4, nodesize 20, maxnodes 제한 없음)
# ==================================================
rf_final_prob <- rf_04_final$valid_prob
rf_sweep <- threshold_sweep(rf_final_prob, validDF$diabetes)
rf_picks <- pick_thresholds(rf_sweep)
rf_best_threshold     <- rf_picks$best_f1
rf_balanced_threshold <- rf_picks$balanced
save_plot(plot_threshold(rf_sweep, rf_picks, "Random Forest - Threshold Optimization"),
          "rf_06_threshold_curve")

rf_threshold_compare <- bind_rows(lapply(
  list(c("RF (0.50)", 0.50, "Final Structure"),
       c(sprintf("RF (F1 max %.2f)", rf_best_threshold), rf_best_threshold, "Best Threshold"),
       c(sprintf("RF (PR balance %.2f)", rf_balanced_threshold), rf_balanced_threshold, "PR Balance")),
  function(x) evaluate_model(x[1], rf_final_prob, validDF$diabetes, as.numeric(x[2]),
                             experiment = "RF-06", method = x[3])))
show(rf_threshold_compare)
write.csv(rf_threshold_compare, file.path(TABLE_DIR, "rf_final_comparison.csv"), row.names = FALSE)
save_plot(plot_metric_lines(rf_threshold_compare, "Random Forest - Threshold Comparison"),
          "rf_06_final_comparison")

# 앙상블·Test 평가에 넘길 최종 RF: F1 최대 임계값
saveRDS(list(name = "Random Forest", threshold = rf_best_threshold,
             valid_prob = rf_final_prob, test_prob = rf_04_final$test_prob),
        file.path(MODEL_DIR, "rf_final.rds"))
message("RF 완료: results/models/rf_final.rds (임계값 ", rf_best_threshold, ")")
