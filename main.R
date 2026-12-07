# 전처리 전체 실행: 원본 CSV 3개 → 분석본 4개 + 변수 설명서·전처리 보고서 → 전처리 그림
# 저장소 루트에서:  Rscript main.R
#   결과: data/processed/ready/*.csv, codebook.md, preprocessing_report.md
#         docs/figures/ready_preprocessing.png
# 공용 DB 적재는 DB 담당이 따로 실행한다: Rscript scripts/load_ready_mysql.R [--check]
#
# 통계분석(v1 EDA → v2 가설검정 → v3 상관분석)까지 이어서 실행하려면 RUN_ANALYSIS=1을 붙인다.
# (main.R 인수는 prepare_ready.R가 원본 CSV 경로로 읽으므로 옵션은 환경변수로 받는다)
#   RUN_ANALYSIS=1 Rscript main.R                  분석은 공용 DB에서 읽음
#   RUN_ANALYSIS=1 READY_FROM=csv Rscript main.R   방금 만든 개인 CSV로 분석
#   결과: results/tables/*.csv, results/plots/*.png (Git 제외)
#
# 모델링(LR → 의사결정트리 → 랜덤포레스트 → 앙상블 → 그림·Test 최종 평가)은 RUN_MODELING=1을 붙인다.
#   RUN_MODELING=1 READY_FROM=csv Rscript main.R                  전처리 → 모델링
#   RUN_ANALYSIS=1 RUN_MODELING=1 READY_FROM=csv Rscript main.R   전처리 → 통계 → 모델링
#   처음 약 8분(랜덤포레스트 학습), 이후 results/models/cache/를 재사용해 약 1분. 다시 학습: MODEL_CACHE=0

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

run_analysis <- identical(Sys.getenv("RUN_ANALYSIS"), "1")
run_modeling <- identical(Sys.getenv("RUN_MODELING"), "1")
if (run_analysis || run_modeling) {
  # Rscript로 실행하면 화면에 그리는 그림(print)은 작업 폴더의 Rplots.pdf에 모인다.
  # requirements.txt의 패키지를 확인(없으면 설치)하고 모두 불러온다
  options(load_requirements = TRUE)
  source("install_packages.R", encoding = "UTF-8")
}

if (run_analysis) {
  analysis_steps <- c("R/analysis_descriptive.R",   # v1 EDA
                      "R/analysis_hypothesis.R",    # v2 가설검정
                      "R/analysis_correlation.R")   # v3 상관분석·다중공선성
  for (path in analysis_steps) run_step(path)
  message("통계분석 완료. 결과는 results/tables/, results/plots/ 에 있습니다.")
}

if (run_modeling) {
  # 공통 준비(데이터·분할·함수)를 한 번만 읽고, 네 모델 파일이 같은 환경을 이어서 쓴다
  modeling_env <- new.env()
  modeling_steps <- c("R/modeling_common.R",     # 공통: 데이터·Fit/Validation 분할·평가 함수
                      "R/modeling_logistic.R",   # LR-01 ~ LR-05
                      "R/modeling_tree.R",       # DT-01 ~ DT-08
                      "R/modeling_rf.R",         # RF-01 ~ RF-06
                      "R/modeling_ensemble.R",   # ENS-01 ~ ENS-02, 최종 앙상블(LR + RF)
                      "R/modeling_visualization.R")  # 단계별 그림, Test 최종 평가
  for (path in modeling_steps) {
    message("== ", path)
    source(path, local = modeling_env, encoding = "UTF-8")
  }
}

if (run_analysis || run_modeling) {
  # results/는 Git에 올리지 않으므로 저장소에는 없고, 실행할 때 저장소 루트 아래에 만들어진다
  for (d in c("results/plots", "results/tables", "results/models")) {
    if (dir.exists(d)) message(sprintf("%-15s %3d개  %s", d, length(list.files(d, pattern = "\\.(png|csv|rds)$")),
                                       normalizePath(d)))
  }
}
