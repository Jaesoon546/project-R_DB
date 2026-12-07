# R/modeling_common.R의 공통 함수 검증 (TESTTHAT=true라 데이터는 읽지 않고 함수만 불러온다)
old_wd <- setwd(repo_root)   # 공통 파일이 R/metrics.R 등을 저장소 루트 기준으로 읽는다
source("R/modeling_common.R", local = TRUE, encoding = "UTF-8")
setwd(old_wd)

set.seed(1)
y    <- factor(rep(c(0, 1), c(80, 20)), levels = c(0, 1))
prob <- round(plogis(rnorm(100, ifelse(y == "1", 1, -1))), 3)

test_that("threshold_sweep은 임계값마다 confusion_metrics와 같은 값을 낸다", {
  sweep <- threshold_sweep(prob, y, thresholds = c(0.2, 0.5, 0.8))
  for (i in seq_len(nrow(sweep))) {
    cm <- confusion_metrics(y, prob, sweep$Threshold[i])
    expect_equal(c(sweep$TP[i], sweep$FP[i], sweep$FN[i], sweep$TN[i]),
                 c(cm$tp, cm$fp, cm$fn, cm$tn))
    expect_equal(sweep$F1[i], cm$f1)
  }
  # 확률이 임계값과 정확히 같으면 양성 (>=)
  edge <- threshold_sweep(c(0.5, 0.4, 0.5, 0.6), factor(c(0, 0, 1, 1)), thresholds = 0.5)
  expect_equal(c(edge$TP, edge$FP), c(2, 1))
})

test_that("pick_thresholds: F1 최대와 Precision-Recall 균형 임계값", {
  sweep <- threshold_sweep(prob, y)
  picks <- pick_thresholds(sweep)
  expect_equal(picks$best_f1, sweep$Threshold[which.max(sweep$F1)])
  ok <- !is.na(sweep$Precision) & sweep$Precision > 0 & sweep$Recall > 0
  gap <- abs(sweep$Precision - sweep$Recall)[ok]
  expect_equal(picks$balanced, sweep$Threshold[ok][which.min(gap)])
})

test_that("evaluate_model은 지표와 추가 정보 열을 한 행으로 돌려준다", {
  r <- evaluate_model("m", prob, y, 0.5, experiment = "X-01", method = "test", CP = 0.01)
  expect_equal(nrow(r), 1)
  expect_equal(r$TP + r$FN, 20)
  expect_equal(r$ROC_AUC, roc_auc(y, prob))
  expect_equal(r$PR_AUC, pr_auc(y, prob))
  expect_equal(r$CP, 0.01)
  expect_error(evaluate_model("m", prob[-1], y, 0.5))     # 길이 불일치
  expect_error(evaluate_model("m", prob, y, 1.5))         # 임계값 범위
})

test_that("cached는 저장한 값을 다시 쓰고 MODEL_CACHE=0이면 새로 계산한다", {
  MODEL_DIR <<- tempfile(); dir.create(file.path(MODEL_DIR, "cache"), recursive = TRUE)
  calls <- 0
  f <- function() { calls <<- calls + 1; calls }
  expect_equal(suppressMessages(cached("x", f())), 1)
  expect_equal(suppressMessages(cached("x", f())), 1)     # 캐시 사용, 다시 계산하지 않음
  withr_env <- Sys.getenv("MODEL_CACHE"); Sys.setenv(MODEL_CACHE = "0")
  on.exit(Sys.setenv(MODEL_CACHE = withr_env))
  expect_equal(cached("x", f()), 2)
})

test_that("tree_depth: rpart 노드 번호로 깊이를 계산한다", {
  fake <- list(frame = data.frame(var = c("a", "<leaf>", "b", "<leaf>", "<leaf>"),
                                  row.names = c(1, 2, 3, 6, 7)))
  expect_equal(tree_depth(fake), 2)
  expect_equal(tree_info(fake)$Leaf_Nodes, 3)
})
