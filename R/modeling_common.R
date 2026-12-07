# ==================================================
# 모델링 공통 준비 (LR·DT·RF·앙상블 파일이 함께 쓰는 부분)
#   1. 패키지·폴더 준비        2. 데이터 불러오기·Train/Test 분할 확인
#   3. 자료형(factor) 변환     4. Train 안에서 Fit/Validation 그룹 분할
#   5. 공통 함수: 평가(evaluate_model), 임계값 탐색, 비교 그림, 결과 캐시
# 각 모델 파일 맨 위에서 source()한다. main.R처럼 이미 불러온 환경에서는 다시 읽지 않는다.
# 평가 지표 계산은 R/metrics.R(단위 테스트로 검증한 ROC-AUC·PR-AUC)을 쓴다.
# ==================================================

if (!file.exists("R/metrics.R")) stop("저장소 루트에서 실행하세요.")
if (!isTRUE(l10n_info()[["UTF-8"]])) suppressWarnings(Sys.setlocale("LC_CTYPE", "C.UTF-8"))
options(width = 140)   # 결과표가 줄바꿈 없이 보이도록

# --------------------------------------------------
# 1. 패키지·폴더
# --------------------------------------------------
# 없는 패키지는 install_packages.R이 설치한다 (requirements.txt 기준)
for (pkg in c("ggplot2", "dplyr", "caret", "rpart", "randomForest")) {
  if (!requireNamespace(pkg, quietly = TRUE)) {
    stop("패키지가 없습니다: ", pkg, ". source(\"install_packages.R\")를 먼저 실행하세요.")
  }
}
suppressPackageStartupMessages({
  library(ggplot2)
  library(dplyr)
})
source("R/metrics.R", encoding = "UTF-8")
source("config/db_connect.R", encoding = "UTF-8")

PLOT_DIR  <- "results/plots"
TABLE_DIR <- "results/tables"
MODEL_DIR <- "results/models"

METRICS     <- c("Accuracy", "Recall", "Specificity", "Precision", "F1", "ROC_AUC", "PR_AUC")
KEY_METRICS <- c("F1", "ROC_AUC", "PR_AUC")
THRESHOLDS  <- round(seq(0.01, 0.99, by = 0.01), 2)

# --------------------------------------------------
# 2. 공통 함수
# --------------------------------------------------

# 확률 → 성능표 한 행. 임계값 이상이면 양성(1)으로 분류한다.
# ROC-AUC·PR-AUC는 임계값과 무관한 순위 지표, 나머지는 임계값에 따라 바뀐다.
# experiment, method 외의 추가 정보(CP, Mtry 등)는 ...로 열을 붙인다.
evaluate_model <- function(model_name, prob, actual, threshold = 0.50,
                           dataset = "Validation", experiment = NA_character_,
                           method = NA_character_, ...) {
  stopifnot(length(prob) == length(actual), all(is.finite(prob)),
            all(prob >= 0 & prob <= 1), length(threshold) == 1,
            threshold >= 0, threshold <= 1)
  y  <- check_binary(actual, prob)           # "0"/"1" factor → 0/1 정수, 두 클래스 모두 있어야 함
  cm <- confusion_metrics(y, prob, threshold)
  data.frame(
    Model = model_name, Dataset = dataset, N = length(y), Threshold = threshold,
    Accuracy = cm$accuracy, Recall = cm$recall, Specificity = cm$specificity,
    Precision = cm$precision, F1 = ifelse(is.na(cm$f1), 0, cm$f1),
    ROC_AUC = roc_auc(y, prob), PR_AUC = pr_auc(y, prob),
    TP = cm$tp, TN = cm$tn, FP = cm$fp, FN = cm$fn,
    Actual_Positive = cm$actual_positive, Predicted_Positive = cm$predicted_positive,
    Experiment = experiment, Method = method, ...,
    check.names = FALSE, stringsAsFactors = FALSE
  )
}

# 임계값 0.01~0.99 전체에서 지표 계산 (반복문 대신 정렬·누적합 한 번으로 처리)
threshold_sweep <- function(prob, actual, thresholds = THRESHOLDS) {
  y <- check_binary(actual, prob)
  # 임계값 t 이상인 확률 개수 = 정렬 후 위치 계산
  pos <- sort(prob[y == 1L]); neg <- sort(prob[y == 0L])
  TP <- length(pos) - findInterval(thresholds, pos, left.open = TRUE)
  FP <- length(neg) - findInterval(thresholds, neg, left.open = TRUE)
  FN <- length(pos) - TP; TN <- length(neg) - FP
  data.frame(
    Threshold = thresholds,
    Accuracy = (TP + TN) / length(y),
    Recall = TP / (TP + FN),
    Specificity = TN / (TN + FP),
    Precision = ifelse(TP + FP == 0, NA_real_, TP / (TP + FP)),
    F1 = ifelse(2 * TP + FP + FN == 0, 0, 2 * TP / (2 * TP + FP + FN)),
    TP = TP, TN = TN, FP = FP, FN = FN, Predicted_Positive = TP + FP
  )
}

# 두 가지 임계값 선정 규칙
#   best_f1  : F1-score가 가장 큰 임계값
#   balanced : Precision과 Recall 차이가 가장 작은 임계값 (둘 다 0보다 큰 경우만)
pick_thresholds <- function(sweep) {
  ok <- !is.na(sweep$Precision) & sweep$Precision > 0 & sweep$Recall > 0
  stopifnot(any(ok))
  gap <- abs(sweep$Precision - sweep$Recall)
  gap[!ok] <- Inf
  list(best_f1  = sweep$Threshold[which.max(sweep$F1)],
       balanced = sweep$Threshold[which.min(gap)])
}

# 결정트리 실제 깊이: rpart 노드 번호 n의 깊이는 floor(log2(n))
tree_depth <- function(model) max(floor(log2(as.numeric(rownames(model$frame)))))

# 트리 구조 요약 (결과표에 붙일 열)
tree_info <- function(model) {
  list(Actual_Depth = tree_depth(model), Total_Nodes = nrow(model$frame),
       Leaf_Nodes = sum(model$frame$var == "<leaf>"))
}

# 트리 구조 그림을 results/plots/에 저장 (rpart.plot이 없으면 기본 plot으로 대신 그림)
save_tree_plot <- function(model, name, title) {
  png(file.path(PLOT_DIR, paste0(name, ".png")), width = 1800, height = 1100, res = 150)
  on.exit(dev.off())
  if (requireNamespace("rpart.plot", quietly = TRUE)) {
    rpart.plot::rpart.plot(model, type = 2, extra = 104, fallen.leaves = TRUE,
                           box.palette = "RdBu", roundint = FALSE, main = title)
  } else if (nrow(model$frame) > 1) {
    plot(model, uniform = TRUE, margin = 0.05, main = title)
    text(model, use.n = FALSE, cex = 0.6)
  } else {
    plot.new(); title(main = paste(title, "(no split: root only)"))
  }
}

# rpart 예측 확률 (양성 = "1" 열)
dt_prob <- function(model, newdata) predict(model, newdata = newdata, type = "prob")[, "1"]

# 오래 걸리는 계산 결과를 results/models/cache/에 저장하고 다음 실행 때 다시 쓴다.
# 다시 학습하려면 MODEL_CACHE=0 으로 실행하거나 cache 폴더를 지운다.
cached <- function(name, expr) {
  path <- file.path(MODEL_DIR, "cache", paste0(name, ".rds"))
  if (file.exists(path) && Sys.getenv("MODEL_CACHE", "1") != "0") {
    message("  캐시 사용: ", path)
    return(readRDS(path))
  }
  value <- force(expr)
  saveRDS(value, path)
  value
}

# 그림을 results/plots/에 저장하고 화면에도 출력
save_plot <- function(plot, name, width = 10, height = 6) {
  ggsave(file.path(PLOT_DIR, paste0(name, ".png")), plot,
         width = width, height = height, dpi = 150, bg = "white")
  print(plot)
  invisible(plot)
}

# 성능표를 그림용 긴 형식(모델 × 지표)으로 바꾼다
to_long <- function(results, label_col = "Model", metrics = METRICS) {
  long <- data.frame(
    Label  = rep(results[[label_col]], times = length(metrics)),
    Metric = rep(metrics, each = nrow(results)),
    Score  = unlist(results[metrics], use.names = FALSE)
  )
  long$Label  <- factor(long$Label, levels = unique(results[[label_col]]))
  long$Metric <- factor(long$Metric, levels = metrics)
  long
}

# 모델별 지표 비교 선그래프 (x = 지표, 색 = 모델)
plot_metric_lines <- function(results, title, subtitle = NULL,
                              label_col = "Model", metrics = METRICS) {
  ggplot(to_long(results, label_col, metrics),
         aes(Metric, Score, color = Label, group = Label)) +
    geom_line(linewidth = 1.1) + geom_point(size = 2.5) +
    scale_y_continuous(breaks = seq(0, 1, by = 0.1)) +
    coord_cartesian(ylim = c(0, 1)) +
    labs(title = title, subtitle = subtitle, x = "Evaluation Metric",
         y = "Score", color = NULL) +
    theme_minimal(base_size = 12) +
    theme(plot.title = element_text(face = "bold"), legend.position = "bottom",
          panel.grid.minor = element_blank())
}

# 하이퍼파라미터 값에 따른 F1·ROC-AUC·PR-AUC 변화 (x = 파라미터)
plot_param <- function(results, param, title, x_label = param) {
  long <- to_long(results, param, KEY_METRICS)
  long$Label <- as.numeric(as.character(long$Label))
  ggplot(long, aes(Label, Score, color = Metric, group = Metric)) +
    geom_line(linewidth = 1.1) + geom_point(size = 2.5) +
    scale_x_continuous(breaks = sort(unique(long$Label))) +
    scale_color_manual(values = c(F1 = "darkorange", ROC_AUC = "steelblue", PR_AUC = "seagreen")) +
    labs(title = title, x = x_label, y = "Score", color = NULL) +
    theme_minimal(base_size = 12) + theme(legend.position = "bottom")
}

# 임계값별 Accuracy·Recall·Precision·F1 곡선 + 0.50 / F1 최대 / PR 균형 표시
plot_threshold <- function(sweep, picks, title) {
  long <- to_long(cbind(Model = sweep$Threshold, sweep), "Model",
                  c("Accuracy", "Recall", "Precision", "F1"))
  long$Label <- as.numeric(as.character(long$Label))
  ggplot(long, aes(Label, Score, color = Metric)) +
    geom_line(linewidth = 1, na.rm = TRUE) +
    geom_vline(xintercept = 0.50, linetype = "dashed", color = "gray50") +
    geom_vline(xintercept = picks$best_f1, linetype = "dashed", color = "red") +
    geom_vline(xintercept = picks$balanced, linetype = "dashed", color = "purple") +
    scale_color_manual(values = c(Accuracy = "gray40", Recall = "steelblue",
                                  Precision = "darkgreen", F1 = "darkorange")) +
    labs(title = title,
         subtitle = sprintf("gray 0.50 | red Best F1 %.2f | purple PR Balance %.2f",
                            picks$best_f1, picks$balanced),
         x = "Classification Threshold", y = "Score", color = NULL) +
    theme_minimal(base_size = 12) + theme(legend.position = "bottom")
}

# 모델 단계별 비교 선그래프 (x = 모델·단계, 색 = 지표). plot_metric_lines와 축이 반대인 그림
plot_model_steps <- function(results, title, subtitle = NULL,
                             metrics = c("ROC_AUC", "PR_AUC", "F1", "Recall", "Precision")) {
  ggplot(to_long(results, "Model", metrics), aes(Label, Score, color = Metric, group = Metric)) +
    geom_line(linewidth = 1.1) + geom_point(size = 2.5) +
    scale_color_manual(values = c(ROC_AUC = "#4682B4", PR_AUC = "#2E8B57", F1 = "#FF8C00",
                                  Recall = "#DC143C", Precision = "#9370DB")) +
    scale_y_continuous(breaks = seq(0, 1, by = 0.1)) +
    coord_cartesian(ylim = c(0, 1)) +
    labs(title = title, subtitle = subtitle, x = NULL, y = "Score", color = NULL) +
    theme_minimal(base_size = 12) +
    theme(plot.title = element_text(face = "bold"), axis.text.x = element_text(face = "bold"),
          legend.position = "bottom", panel.grid.minor = element_blank())
}

# 각 모델 파일이 저장한 최종 결과(results/models/<이름>_final.rds) 불러오기
# 목록: name(모델명), threshold(선정 임계값), valid_prob, test_prob
load_finals <- function(keys) {
  files <- setNames(file.path(MODEL_DIR, paste0(tolower(keys), "_final.rds")), keys)
  missing <- files[!file.exists(files)]
  if (length(missing)) {
    stop("먼저 실행할 파일이 있습니다: ", paste(missing, collapse = ", "),
         "\n  → main.R(RUN_MODELING=1)이나 앞 단계 모델 파일을 먼저 실행하세요.")
  }
  finals <- lapply(files, readRDS)
  for (m in finals) stopifnot(length(m$valid_prob) == nrow(validDF), length(m$test_prob) == nrow(test))
  finals
}

# 주요 열만 골라 출력
show <- function(results, extra = NULL) {
  print(results[intersect(c("Experiment", "Model", extra, "Threshold", METRICS), names(results))],
        row.names = FALSE, digits = 4)
  invisible(results)
}

# testthat에서 함수만 불러올 때(TESTTHAT=true)는 데이터를 읽지 않는다
if (!identical(Sys.getenv("TESTTHAT"), "true")) {
  for (d in c(PLOT_DIR, TABLE_DIR, file.path(MODEL_DIR, "cache"))) {
    dir.create(d, recursive = TRUE, showWarnings = FALSE)
  }

  # --------------------------------------------------
  # 3. 데이터 불러오기 · Train/Test 분할 확인
  # --------------------------------------------------
  set.seed(42)
  brfss <- read_ready("brfss_ready")     # 공용 DB (READY_FROM=csv 이면 개인 CSV)
  parts <- split_ready(brfss)            # 고정 split 열로 나누고 관리용 열 제거
  train <- parts$train
  test  <- parts$test
  rm(brfss, parts)

  stopifnot(nrow(train) == 174334L, nrow(test) == 74715L,
            !anyNA(train), !anyNA(test))
  message(sprintf("Train %d행 (당뇨 %.1f%%) | Test %d행 (당뇨 %.1f%%)",
                  nrow(train), 100 * mean(train$diabetes == 1),
                  nrow(test), 100 * mean(test$diabetes == 1)))

  # --------------------------------------------------
  # 4. 자료형 변환
  # --------------------------------------------------
  binary_cols  <- c("high_bp", "high_chol", "chol_check", "smoker", "stroke",
                    "heart_disease_or_attack", "phys_activity", "fruits", "veggies",
                    "hvy_alcohol_consump", "any_healthcare", "no_doc_bc_cost",
                    "diff_walk", "sex")
  ordinal_cols <- c("gen_hlth", "age_group", "education", "income")
  numeric_cols <- c("bmi", "ment_hlth", "phys_hlth")             # 수치형은 그대로 사용
  factor_cols  <- c(binary_cols, ordinal_cols)
  stopifnot(setequal(names(train), c("diabetes", factor_cols, numeric_cols)))

  train_numeric <- train                  # 그룹 키는 변환 전 원래 값으로 만든다

  # 목표 변수: 수준 "0","1" 고정 (rpart·randomForest 분류용)
  train$diabetes <- factor(train$diabetes, levels = c(0, 1))
  test$diabetes  <- factor(test$diabetes,  levels = c(0, 1))
  # 설명 변수: Train 기준 수준을 Test에도 같게 적용
  for (col in factor_cols) {
    train[[col]] <- factor(train[[col]])
    test[[col]]  <- factor(test[[col]], levels = levels(train[[col]]))
  }
  stopifnot(!anyNA(train), !anyNA(test))

  # --------------------------------------------------
  # 5. Train 내부 Fit / Validation 분할 (그룹 단위 80:20)
  # BRFSS에는 모든 응답이 같은 행이 많다. 같은 응답이 Fit과 Validation에 나뉘면
  # 외운 답을 맞히는 셈이므로 동일 응답 묶음(그룹)을 통째로 한쪽에 배정한다.
  # --------------------------------------------------
  set.seed(42)
  group_id <- do.call(paste, c(train_numeric, sep = "|"))
  groupDF  <- data.frame(group_id = group_id, diabetes = train$diabetes)
  groupDF  <- groupDF[!duplicated(groupDF$group_id), ]
  groupDF  <- groupDF[order(groupDF$group_id, method = "radix"), ]   # DB 조회 순서와 무관하게 같은 분할
  idx      <- caret::createDataPartition(groupDF$diabetes, p = 0.8, list = FALSE)
  fit_mask <- group_id %in% groupDF$group_id[idx]

  fitDF   <- train[fit_mask, ]
  validDF <- train[!fit_mask, ]
  stopifnot(length(intersect(group_id[fit_mask], group_id[!fit_mask])) == 0)   # 그룹 겹침 없음

  split_summary <- data.frame(
    Dataset = c("Fit", "Validation"),
    N = c(nrow(fitDF), nrow(validDF)),
    Groups = c(length(unique(group_id[fit_mask])), length(unique(group_id[!fit_mask]))),
    Positive_Rate = c(mean(fitDF$diabetes == "1"), mean(validDF$diabetes == "1"))
  )
  print(split_summary, row.names = FALSE)
  rm(groupDF, idx, train_numeric)

  modeling_common_loaded <- TRUE
}
