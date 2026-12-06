source(repo_path("config", "db_connect.R"), local = TRUE, encoding = "UTF-8")

toy <- data.frame(x = 1:6, diabetes = c(0, 1, 0, 1, 0, 1),
                  is_duplicate = 0L, source = "brfss2015",
                  split = c("train", "train", "train", "train", "test", "test"))

test_that("split_ready는 고정 split으로 나누고 감사용 열을 뺀다", {
  parts <- split_ready(toy)
  expect_named(parts, c("train", "test"))
  expect_equal(nrow(parts$train), 4L)
  expect_equal(nrow(parts$test), 2L)
  expect_false(any(c("split", "is_duplicate", "source") %in% names(parts$train)))
})

test_that("split 열이 없거나 값이 이상하면 멈춘다", {
  expect_error(split_ready(toy[setdiff(names(toy), "split")]))
  bad <- toy; bad$split[1] <- "valid"
  expect_error(split_ready(bad))
})

test_that("read_ready는 정해진 테이블 이름만 받고, 없는 CSV는 안내한다", {
  expect_error(read_ready("users", from = "csv"))
  expect_error(read_ready("brfss_ready", from = "csv", csv_dir = tempfile()), "CSV가 없습니다")
})

test_that("DB 접속 정보가 없거나 포트가 잘못되면 접속 전에 멈춘다", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("RMariaDB")
  withr_env <- function(vars, code) {
    old <- Sys.getenv(names(vars), unset = NA)
    on.exit(for (n in names(old)) if (is.na(old[[n]])) Sys.unsetenv(n) else
      do.call(Sys.setenv, setNames(list(old[[n]]), n)))
    do.call(Sys.setenv, as.list(vars)); force(code)
  }
  withr_env(c(DB_USER = ""), expect_error(connect_db(), "DB_USER"))
  withr_env(c(DB_USER = "u", DB_PORT = "99999"), expect_error(connect_db(), "DB_PORT"))
})
