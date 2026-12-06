prep <- new.env()
source(repo_path("R", "preprocessing.R"), local = prep, encoding = "UTF-8")

test_that("나이를 BRFSS 13개 연령대 코드로 바꾼다 (경계 포함)", {
  expect_equal(prep$age_codes(c(18, 24.9, 25, 29, 30, 79, 80, 95)),
               c(1L, 1L, 2L, 2L, 3L, 12L, 13L, 13L))
  expect_true(is.na(prep$age_codes(17)))     # 18세 미만은 코드 없음
})

test_that("라벨 검사는 허용되지 않은 값과 NA를 막는다", {
  expect_silent(prep$check_labels(c(0, 1, 2), c(0, 1, 2), "x.csv"))
  expect_error(prep$check_labels(c(0, 3), c(0, 1, 2), "x.csv"), "unexpected outcome labels")
  expect_error(prep$check_labels(c("No", NA), c("No", "Yes"), "x.csv"))
})

test_that("Pima 0 → NA 대상에 임신 횟수는 들어가지 않는다", {
  expect_false("pregnancies" %in% prep$PIMA_ZERO_AS_MISSING)
  expect_setequal(prep$PIMA_ZERO_AS_MISSING,
                  c("glucose_ogtt", "diastolic_bp", "skin_thickness", "insulin_2h", "bmi"))
})
