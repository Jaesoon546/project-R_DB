# 프로젝트에 필요한 R 패키지 중 없는 것만 설치한다.
# RStudio 콘솔에서: source("install_packages.R")
# 전처리(R/prepare_ready.R, R/plot_ready.R)는 기본 R만 사용하므로 이 패키지가 없어도 된다.
# 서버에서 RMariaDB 설치가 실패하면 서버 관리자에게 libmariadb-dev 설치를 요청한다.

pkgs <- c("DBI", "RMariaDB",        # 공용 MySQL 연결 (config/db_connect.R)
          "rpart", "rpart.plot",    # 의사결정트리
          "randomForest",           # 랜덤포레스트
          "ggplot2",                # 시각화
          "testthat")               # 단위 테스트 (Rscript tests/run_tests.R)

missing <- pkgs[!vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing)) {
  install.packages(missing, repos = "https://cloud.r-project.org")
} else {
  message("필요한 패키지가 모두 설치되어 있습니다.")
}
