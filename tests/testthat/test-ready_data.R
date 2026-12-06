# Rscript main.R로 만든 분석본이 문서에 적힌 규칙을 지키는지 확인한다.
ready_dir <- repo_path("data", "processed", "ready")
skip_if_not(file.exists(file.path(ready_dir, "brfss_ready.csv")),
            "분석본 CSV가 없음: Rscript main.R 실행 후 다시 테스트")

read_r <- function(name) read.csv(file.path(ready_dir, paste0(name, ".csv")), na.strings = "NA")
brfss <- read_r("brfss_ready"); mend <- read_r("mendeley_ready")
pima <- read_r("pima_ready"); common <- read_r("common_ready")

test_that("행·열 수가 README 표와 같다", {
  expect_equal(dim(brfss), c(249049L, 24L))
  expect_equal(dim(mend), c(5288L, 16L))
  expect_equal(dim(pima), c(768L, 10L))
  expect_equal(dim(common), c(255105L, 6L))
})

test_that("타깃은 0/1, split은 train/test만 있다", {
  for (x in list(brfss, mend, pima, common)) {
    expect_true(all(x$diabetes %in% 0:1))
    expect_true(all(x$split %in% c("train", "test")))
  }
})

test_that("출처별로 train 비율이 약 70%이고 양성률 차이가 작다", {
  for (x in list(brfss, mend, pima)) {
    expect_lt(abs(mean(x$split == "train") - 0.7), 0.01)
    rate <- tapply(x$diabetes, x$split, mean)
    expect_lt(abs(rate[["train"]] - rate[["test"]]), 0.01)
  }
})

test_that("BRFSS 동일 응답 패턴은 train과 test에 나뉘어 있지 않다 (누수 방지)", {
  key <- do.call(paste, c(brfss[setdiff(names(brfss), c("is_duplicate", "split"))], sep = ":"))
  dup <- brfss$is_duplicate == 1L
  n_split <- tapply(brfss$split[dup], key[dup], function(v) length(unique(v)))
  expect_true(all(n_split == 1L))
})

test_that("Pima 측정값 0은 남아 있지 않다 (NA로 변환됨)", {
  for (v in c("glucose_ogtt", "diastolic_bp", "skin_thickness", "insulin_2h", "bmi")) {
    expect_false(any(pima[[v]] == 0, na.rm = TRUE))
  }
})

test_that("공통본은 출처별 분할을 그대로 이어 붙였다", {
  expect_identical(common$split, c(brfss$split, mend$split, pima$split))
})
