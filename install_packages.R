# 프로젝트에 필요한 R 패키지 중 없는 것만 설치한다.
# RStudio 콘솔에서: source("install_packages.R")
# 전처리(R/prepare_ready.R, R/plot_ready.R)는 기본 R만 사용하므로 이 패키지가 없어도 된다.
# 분석(R/analysis_*.R)과 모델링(R/modeling.R)에는 아래 패키지가 모두 필요하다.
# 서버에서 RMariaDB 설치가 실패하면 서버 관리자에게 libmariadb-dev 설치를 요청한다.

pkgs <- c("DBI", "RMariaDB",        # 공용 MySQL 연결 (config/db_connect.R)
          "rpart", "rpart.plot",    # 의사결정트리
          "randomForest", "gbm",    # 랜덤포레스트, 그래디언트 부스팅
          "caret", "pROC",          # 그룹 분할·혼동행렬, ROC-AUC (modeling.R)
          "dplyr", "tidyr",         # 분석 데이터 처리 (analysis_*.R)
          "ggplot2",                # 시각화
          "corrplot", "pheatmap",   # 상관행렬·군집 히트맵 (analysis_correlation.R)
          "car",                    # 다중공선성 VIF (analysis_correlation.R)
          "PerformanceAnalytics",   # 산점도 행렬 chart.Correlation (analysis_correlation.R)
          "testthat")               # 단위 테스트 (Rscript tests/run_tests.R)

missing <- pkgs[!vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing)) {
  install.packages(missing, repos = "https://cloud.r-project.org")
} else {
  message("필요한 패키지가 모두 설치되어 있습니다.")
}
