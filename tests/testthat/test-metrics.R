source(repo_path("R", "metrics.R"), local = TRUE, encoding = "UTF-8")

y <- c(0, 0, 1, 1)

test_that("ROC-AUC: 완벽 1, 반대 0, 손으로 계산한 값과 일치", {
  expect_equal(roc_auc(y, c(0.1, 0.2, 0.8, 0.9)), 1)
  expect_equal(roc_auc(y, c(0.9, 0.8, 0.2, 0.1)), 0)
  # 양성(0.35, 0.8) vs 음성(0.1, 0.4): 4쌍 중 3쌍에서 양성이 높음
  expect_equal(roc_auc(y, c(0.1, 0.4, 0.35, 0.8)), 0.75)
  expect_equal(roc_auc(y, rep(0.5, 4)), 0.5)          # 모두 동점이면 0.5
})

test_that("PR-AUC(Average Precision)를 손으로 계산한 값과 일치", {
  expect_equal(pr_auc(y, c(0.1, 0.2, 0.8, 0.9)), 1)
  # 순서: 0.8(양) 0.4(음) 0.35(양) 0.1(음) → (1/1 + 2/3) / 2
  expect_equal(pr_auc(y, c(0.1, 0.4, 0.35, 0.8)), (1 + 2 / 3) / 2)
  expect_equal(pr_auc(y, rep(0.5, 4)), 0.5)           # 동점이면 양성 비율
})

test_that("혼동행렬과 지표", {
  m <- confusion_metrics(c(1, 1, 1, 0, 0, 0), c(0.9, 0.6, 0.2, 0.7, 0.1, 0.3), 0.5)
  expect_equal(c(m$tp, m$fp, m$fn, m$tn), c(2, 1, 1, 2))
  expect_equal(m$precision, 2 / 3); expect_equal(m$recall, 2 / 3)
  expect_equal(m$f1, 2 / 3); expect_equal(m$specificity, 2 / 3)
  none <- confusion_metrics(c(1, 0), c(0.1, 0.2), 0.5)  # 양성 예측이 없으면 정밀도 NA
  expect_true(is.na(none$precision)); expect_true(is.na(none$f1))
})

test_that("F1 최대 임계값은 두 집단 사이에서 고른다", {
  t <- best_f1_threshold(c(0, 0, 1, 1), c(0.1, 0.2, 0.7, 0.8))
  expect_gt(t, 0.2); expect_lte(t, 0.7)
})

test_that("Cohen's d와 Cramér's V", {
  expect_equal(cohens_d(c(1, 2, 3, 3, 4, 5), c(0, 0, 0, 1, 1, 1)), 2)
  expect_equal(cramers_v(matrix(c(10, 0, 0, 10), 2)), 1)
  expect_equal(cramers_v(matrix(c(10, 10, 10, 10), 2)), 0)
})

test_that("층화 폴드는 각 폴드에 양성을 고르게 나눈다", {
  set.seed(3)
  yy <- rep(0:1, c(80, 20))
  f <- stratified_folds(yy, k = 5)
  expect_equal(as.vector(table(f[yy == 1])), rep(4L, 5))
})

test_that("라벨이 한쪽뿐이거나 NA면 멈춘다", {
  expect_error(roc_auc(c(1, 1), c(0.2, 0.3)))
  expect_error(pr_auc(c(0, NA), c(0.2, 0.3)))
})
