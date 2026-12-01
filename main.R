# 전처리 전체 실행: 원본 CSV 3개 → 분석본 4개 + 변수 설명서·전처리 보고서 → 전처리 그림
# 저장소 루트에서:  Rscript main.R
#   결과: data/processed/ready/*.csv, codebook.md, preprocessing_report.md
#         docs/figures/ready_preprocessing.png
# 공용 DB 적재는 DB 담당이 따로 실행한다: Rscript scripts/load_ready_mysql.R [--check]

if (!file.exists("R/prepare_ready.R")) stop("저장소 루트에서 실행하세요.")

run_step <- function(path) {
  message("== ", path)
  source(path, local = new.env(), encoding = "UTF-8")
}

run_step("R/prepare_ready.R")
run_step("R/plot_ready.R")
message("완료. 분석본은 data/processed/ready/ 에 있습니다.")
