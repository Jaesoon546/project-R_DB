# 평가 지표와 효과크기 함수 (analysis.R, modeling_common.R가 사용, tests/testthat/test-metrics.R에서 검증)
# 기본 R만 사용한다. y는 0/1 정수(1 = 양성), score는 양성일 확률이나 점수.

check_binary <- function(y, score = NULL) {
  y <- as.integer(as.character(y))
  stopifnot(!anyNA(y), all(y %in% 0:1), any(y == 1L), any(y == 0L))
  if (!is.null(score)) stopifnot(length(score) == length(y), !anyNA(score))
  y
}

# ROC-AUC: 양성 하나와 음성 하나를 뽑았을 때 양성 점수가 더 높을 확률.
# 순위합(Mann-Whitney U)으로 O(n log n)에 계산한다. 동점은 평균 순위로 0.5 처리.
roc_auc <- function(y, score) {
  y <- check_binary(y, score)
  r <- rank(score)
  n1 <- sum(y == 1L); n0 <- sum(y == 0L)
  (sum(r[y == 1L]) - n1 * (n1 + 1) / 2) / (n1 * n0)
}

# PR-AUC (Average Precision): 점수 내림차순으로 양성을 만날 때마다의 정밀도 평균.
# 불균형 데이터(양성 14%)에서 ROC-AUC보다 양성 탐지 성능을 잘 드러낸다.
# 무작위 모델의 기대값은 양성 비율이다. 동점은 같은 임계값으로 묶어 처리한다.
pr_auc <- function(y, score) {
  y <- check_binary(y, score)
  o <- order(score, decreasing = TRUE)
  y <- y[o]; s <- score[o]
  last <- c(s[-1] != s[-length(s)], TRUE)        # 같은 점수 묶음의 마지막 위치
  tp <- cumsum(y)[last]; fp <- cumsum(1L - y)[last]
  precision <- tp / (tp + fp)
  recall_gain <- diff(c(0, tp)) / sum(y)
  sum(precision * recall_gain)
}

# 임계값을 적용한 혼동행렬과 지표
confusion_metrics <- function(y, score, threshold = 0.5) {
  y <- check_binary(y, score)
  pred <- as.integer(score >= threshold)
  tp <- sum(pred == 1L & y == 1L); fp <- sum(pred == 1L & y == 0L)
  fn <- sum(pred == 0L & y == 1L); tn <- sum(pred == 0L & y == 0L)
  safe <- function(a, b) if (b == 0) NA_real_ else a / b
  precision <- safe(tp, tp + fp); recall <- safe(tp, tp + fn)
  data.frame(threshold = threshold, tp = tp, fp = fp, fn = fn, tn = tn,
             accuracy = (tp + tn) / length(y), precision = precision, recall = recall,
             specificity = safe(tn, tn + fp),
             f1 = if (is.na(precision) || is.na(recall) || precision + recall == 0) NA_real_
                  else 2 * precision * recall / (precision + recall),
             predicted_positive = tp + fp, actual_positive = tp + fn)
}

# F1이 가장 큰 임계값. 반드시 train(검증 폴드) 예측으로 정하고 test에는 적용만 한다.
best_f1_threshold <- function(y, score, grid = seq(0.05, 0.95, by = 0.01)) {
  f1 <- vapply(grid, function(t) {
    v <- confusion_metrics(y, score, t)$f1
    if (is.na(v)) -Inf else v
  }, numeric(1))
  grid[which.max(f1)]
}

# 두 집단 평균 차이의 효과크기 (Cohen's d, 합동 표준편차)
cohens_d <- function(x, group) {
  g <- check_binary(group)
  a <- x[g == 1L]; b <- x[g == 0L]
  na <- length(a); nb <- length(b)
  sp <- sqrt(((na - 1) * var(a) + (nb - 1) * var(b)) / (na + nb - 2))
  (mean(a) - mean(b)) / sp
}

# 교차표 연관성의 효과크기 (Cramér's V). 0 = 무관, 1 = 완전 연관.
cramers_v <- function(tab) {
  stopifnot(length(dim(tab)) == 2L, all(dim(tab) >= 2L))
  chi <- suppressWarnings(chisq.test(tab, correct = FALSE)$statistic)
  unname(sqrt(chi / (sum(tab) * (min(dim(tab)) - 1))))
}

# 층화 k-겹 폴드 번호. 라벨 비율을 각 폴드에 고르게 나눈다.
stratified_folds <- function(y, k = 5L) {
  y <- check_binary(y)
  fold <- integer(length(y))
  for (label in 0:1) {
    idx <- which(y == label)
    fold[idx] <- sample(rep_len(seq_len(k), length(idx)))
  }
  fold
}
