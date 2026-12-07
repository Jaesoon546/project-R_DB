# ==================================================
# 모델링 4. 앙상블 (ENS-01 ~ ENS-02, 최종 앙상블 선정)
#   ENS-01 개별 모델(0.50)과 LR + DT + RF 소프트 보팅 → ENS-02 두 모델 조합 비교
#   → 최종 앙상블: LR + RF, 임계값은 Validation F1 최대
# 앞의 세 파일이 저장한 results/models/{lr,dt,rf}_final.rds를 읽는다 (main.R은 순서대로 실행).
# Test 평가와 발표용 그림은 다음 파일 R/modeling_visualization.R에서 한다.
# 단독 실행: READY_FROM=csv Rscript R/modeling_ensemble.R
# 결과: results/tables/ens_combination_comparison.csv, results/plots/ens_*.png, results/models/ens_final.rds
# ==================================================

if (!exists("modeling_common_loaded")) source("R/modeling_common.R", encoding = "UTF-8")

finals <- load_finals(c("LR", "DT", "RF"))
lr_prob <- finals$LR$valid_prob     # LR + BMI²
dt_prob <- finals$DT$valid_prob     # DT 최종 구조 (minbucket 50)
rf_prob <- finals$RF$valid_prob     # RF 최종 구조 (nodesize 20)

# ==================================================
# ENS-01 · ENS-02. 소프트 보팅(확률 평균)과 모델 조합 비교 (임계값 0.50)
# 서로 다른 방식의 모델은 틀리는 사람이 달라서 평균을 내면 순위(AUC)가 안정된다.
# ==================================================
ensemble_probs <- list(
  "LR" = lr_prob, "DT" = dt_prob, "RF" = rf_prob,                   # 비교 기준 (개별 모델)
  "LR+DT+RF" = (lr_prob + dt_prob + rf_prob) / 3,                   # ENS-01
  "LR+DT" = (lr_prob + dt_prob) / 2,                                # ENS-02
  "LR+RF" = (lr_prob + rf_prob) / 2,
  "DT+RF" = (dt_prob + rf_prob) / 2
)
ensemble_experiment <- c(rep("ENS-01", 4), rep("ENS-02", 3))
ensemble_combination_compare <- bind_rows(Map(function(m, e)
  evaluate_model(m, ensemble_probs[[m]], validDF$diabetes, 0.50, experiment = e, method = m),
  names(ensemble_probs), ensemble_experiment))
show(ensemble_combination_compare)
write.csv(ensemble_combination_compare, file.path(TABLE_DIR, "ens_combination_comparison.csv"),
          row.names = FALSE)

# ==================================================
# 최종 앙상블: LR + RF (팀 선정), 임계값 = Validation F1 최대
# ==================================================
ensemble_final_prob <- ensemble_probs[["LR+RF"]]
ens_sweep <- threshold_sweep(ensemble_final_prob, validDF$diabetes)
ens_picks <- pick_thresholds(ens_sweep)
ensemble_final_threshold <- ens_picks$best_f1
save_plot(plot_threshold(ens_sweep, ens_picks, "Ensemble (LR + RF) - Threshold Optimization"),
          "ens_threshold_curve")

saveRDS(list(name = "Ensemble (LR + RF)", threshold = ensemble_final_threshold,
             valid_prob = ensemble_final_prob,
             test_prob = (finals$LR$test_prob + finals$RF$test_prob) / 2),
        file.path(MODEL_DIR, "ens_final.rds"))
message("앙상블 완료: results/models/ens_final.rds (LR + RF, 임계값 ", ensemble_final_threshold, ")")
