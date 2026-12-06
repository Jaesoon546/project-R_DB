suppressPackageStartupMessages({ library(dplyr) })
source(repo_path("R", "stats_utils.R"), local = TRUE, encoding = "UTF-8")

test_that("Wilson CI: 리뷰에 적힌 값과 일치하고 0~100% 안에 머문다", {
  ci <- wilson_ci(4, 20)                        # 뇌졸중 병력 n=20, 당뇨 4명
  expect_equal(round(unname(ci[, "low"]), 1), 8.1)
  expect_equal(round(unname(ci[, "high"]), 1), 41.6)
  edge <- wilson_ci(c(0, 5), c(5, 5))           # 0%, 100%
  expect_true(all(edge >= 0 & edge <= 100))
  expect_gt(edge[1, "high"], 0)                 # Wald와 달리 0%여도 폭이 있음
  expect_error(wilson_ci(6, 5))
})

test_that("rate_table: 집단별 n·당뇨 수·비율", {
  d <- data.frame(g = c("a", "a", "a", "b"), diabetes = c(1, 0, 0, 1))
  r <- rate_table(d, g)
  expect_equal(r$n, c(3L, 1L)); expect_equal(r$당뇨수, c(1, 1))
  expect_equal(r$당뇨비율, c(100 / 3, 100))
  expect_true(all(r$ci_low <= r$당뇨비율 & r$당뇨비율 <= r$ci_high))
})

test_that("summarise_by_dm: 당뇨 여부 × 변수별 요약", {
  d <- data.frame(diabetes = c(0, 0, 1, 1), x = c(1, 3, 5, NA))
  s <- summarise_by_dm(d, "x")
  expect_equal(s$n, c(2L, 1L)); expect_equal(s$결측수, c(0L, 1L))
  expect_equal(s$평균, c(2, 5)); expect_equal(s$중앙값, c(2, 5))
})

test_that("SMD와 상대위험", {
  expect_equal(smd(c(1, 2, 3, 3, 4, 5), c(0, 0, 0, 1, 1, 1)), 2)
  rr <- relative_risk(a = 20, n1 = 100, c = 10, n0 = 100)
  expect_equal(rr$RR, 2)
  expect_lt(rr$RR_low, 2); expect_gt(rr$RR_high, 2)
})

test_that("윌콕슨 효과크기: U는 wilcox.test와 같고, r_rb는 방향을 가진다", {
  set.seed(1)
  g1 <- c(5, 6, 6, 7, 8); g0 <- c(1, 2, 2, 3, 6)
  es <- rank_effect_sizes(g1, g0)
  expect_equal(es[["U"]], unname(suppressWarnings(wilcox.test(g1, g0, exact = FALSE))$statistic))
  expect_gt(es[["r_rb"]], 0)                           # 당뇨군(g1)이 높음
  expect_lt(rank_effect_sizes(g0, g1)[["r_rb"]], 0)    # 반대면 음수
  expect_equal(rank_effect_sizes(1:3, 4:6)[["r_rb"]], -1)
  # 동점 보정 r은 보정 없는 r 이상 (동점이 있으면 분산이 줄어듦)
  n0 <- 5; n1 <- 5; N <- 10
  r_plain <- abs((es[["U"]] - n0 * n1 / 2) / sqrt(n0 * n1 * (N + 1) / 12)) / sqrt(N)
  expect_gte(es[["r"]], r_plain)
})

test_that("p값 표기와 효과크기 해석", {
  expect_equal(fmt_p(c(0.0001, 0.12345, NA)), c("< 0.001", "0.1235", "-"))
  expect_equal(effect_label(c(0.05, 0.2, 0.35, 0.6)), c("미미함", "작음", "중간", "큼"))
})
