source(repo_path("R", "split_utils.R"), local = TRUE, encoding = "UTF-8")

test_that("라벨별로 약 70%를 train에 배정한다", {
  set.seed(1)
  y <- rep(c(0L, 1L), c(1000L, 200L))
  s <- stratified_split(y)
  expect_setequal(unique(s), c("train", "test"))
  expect_equal(sum(s[y == 0] == "train"), 700L)
  expect_equal(sum(s[y == 1] == "train"), 140L)
})

test_that("같은 그룹은 train과 test로 갈라지지 않는다", {
  set.seed(2)
  groups <- rep(1:300, times = sample(1:5, 300, replace = TRUE))
  y <- as.integer(groups %% 4 == 0)          # 라벨은 그룹 안에서 같다
  s <- stratified_split(y, groups)
  per_group <- tapply(s, groups, function(v) length(unique(v)))
  expect_true(all(per_group == 1L))
  # 그룹 단위라 정확히 70%는 아니지만 가까워야 한다
  expect_lt(abs(mean(s == "train") - 0.7), 0.05)
})

test_that("같은 시드면 같은 분할이 나온다 (재현성)", {
  y <- rep(0:1, 50)
  set.seed(42); a <- stratified_split(y)
  set.seed(42); b <- stratified_split(y)
  expect_identical(a, b)
})

test_that("잘못된 입력은 멈춘다", {
  expect_error(stratified_split(c(0, 1, NA)))
  expect_error(stratified_split(c(0, 1), groups = 1:3))
  expect_error(stratified_split(c(0, 1), train_ratio = 1.5))
})
