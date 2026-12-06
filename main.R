# 전처리 전체 실행: 원본 CSV 3개 → 분석본 4개 + 변수 설명서·전처리 보고서 → 전처리 그림
# 저장소 루트에서:  Rscript main.R
#   결과: data/processed/ready/*.csv, codebook.md, preprocessing_report.md
#         docs/figures/ready_preprocessing.png
# 공용 DB 적재는 DB 담당이 따로 실행한다: Rscript scripts/load_ready_mysql.R [--check]

if (!file.exists("R/prepare_ready.R")) stop("저장소 루트에서 실행하세요.")

# 한글 주석·문자열이 있는 파일을 읽으려면 UTF-8 로캘이 필요하다.
# C 로캘(일부 서버·Docker 기본값)에서는 source()가 "invalid input" 오류로 멈추므로 먼저 바꿔 본다.
if (!isTRUE(l10n_info()[["UTF-8"]])) {
  for (loc in c("C.UTF-8", "en_US.UTF-8", "ko_KR.UTF-8")) {
    if (nzchar(suppressWarnings(Sys.setlocale("LC_CTYPE", loc)))) break
  }
  if (!isTRUE(l10n_info()[["UTF-8"]])) {
    stop("UTF-8 로캘이 필요합니다. 예: LC_ALL=C.UTF-8 Rscript main.R")
  }
}

run_step <- function(path) {
  message("== ", path)
  source(path, local = new.env(), encoding = "UTF-8")
}

run_step("R/prepare_ready.R")
run_step("R/plot_ready.R")
message("완료. 분석본은 data/processed/ready/ 에 있습니다.")
