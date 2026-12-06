# 단위 테스트 실행 (저장소 루트에서):  Rscript tests/run_tests.R
# testthat 패키지가 필요하다: source("install_packages.R")
# 분석본 CSV가 있으면(Rscript main.R 실행 후) 데이터 검증 테스트도 함께 돈다.
if (!file.exists("R/split_utils.R")) stop("저장소 루트에서 실행하세요.")
if (!requireNamespace("testthat", quietly = TRUE)) {
  stop("testthat 패키지가 없습니다. source(\"install_packages.R\")를 먼저 실행하세요.")
}
if (!isTRUE(l10n_info()[["UTF-8"]])) suppressWarnings(Sys.setlocale("LC_CTYPE", "C.UTF-8"))
result <- testthat::test_dir("tests/testthat", reporter = "summary", stop_on_failure = TRUE)
