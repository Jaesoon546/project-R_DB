# requirements.txt가 코드에서 쓰는 패키지를 빠짐없이 담고 있는지 확인한다.
root <- testthat::test_path("..", "..")
source(file.path(root, "install_packages.R"), local = TRUE, encoding = "UTF-8")  # TESTTHAT=true라 설치는 하지 않음

test_that("read_requirements는 주석과 빈 줄을 빼고 패키지 이름만 읽는다", {
  tf <- tempfile(fileext = ".txt")
  writeLines(c("# 설명", "", "car   # VIF", "  dplyr", "car"), tf)
  expect_identical(read_requirements(tf), c("car", "dplyr"))
  expect_error(read_requirements(tempfile()), "없습니다")
})

test_that("R 코드에서 library()·::로 쓰는 패키지가 모두 requirements.txt에 있다", {
  req   <- read_requirements(file.path(root, "requirements.txt"))
  files <- c(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE),
             file.path(root, "config", "db_connect.R"), file.path(root, "main.R"))
  code  <- unlist(lapply(files, readLines, encoding = "UTF-8", warn = FALSE))
  code  <- sub("#.*$", "", code)                                   # 주석 속 예시는 제외
  used  <- c(regmatches(code, gregexpr("(?<=library\\()[A-Za-z][A-Za-z0-9.]*", code, perl = TRUE)),
             regmatches(code, gregexpr("[A-Za-z][A-Za-z0-9.]*(?=::)", code, perl = TRUE)))
  used  <- setdiff(unique(unlist(used)), c(rownames(installed.packages(priority = "base")), "pkg"))
  expect_equal(setdiff(used, req), character(0))
})
