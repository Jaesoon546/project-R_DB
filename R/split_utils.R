# 층화 분할 함수 (R/prepare_ready.R가 사용, tests/testthat/test-split_utils.R에서 검증)
#
# 라벨(y)마다 따로 약 70%를 train에 배정한다.
# groups를 주면 같은 그룹(예: BRFSS 동일 응답 패턴)은 통째로 한쪽에만 배정해
# 같은 응답이 train과 test에 동시에 들어가는 누수를 막는다.
#
# 알고리즘
#   1. 라벨별로 그룹 크기를 센다 (tabulate, O(n)).
#   2. 그룹 순서를 무작위로 섞고 누적합을 구한다.
#   3. 누적합이 목표(0.7 × 라벨 행 수)에 가장 가까운 지점까지를 train으로 한다.
# 그룹 단위로 자르므로 정확히 70%가 아니라 "가장 가까운 경계"가 된다.
# 난수는 호출 전에 set.seed()로 고정한다.

stratified_split <- function(y, groups = seq_along(y), train_ratio = 0.7) {
  stopifnot(length(y) == length(groups), !anyNA(y), !anyNA(groups),
            is.numeric(train_ratio), train_ratio > 0, train_ratio < 1)
  out <- rep("test", length(y))
  for (label in sort(unique(y))) {
    idx <- which(y == label)
    id <- match(groups[idx], unique(groups[idx]))
    sizes <- tabulate(id)
    order <- sample.int(length(sizes))
    totals <- c(0L, cumsum(sizes[order]))
    n_groups <- which.min(abs(totals - train_ratio * length(idx))) - 1L
    out[idx[id %in% order[seq_len(n_groups)]]] <- "train"
  }
  out
}
