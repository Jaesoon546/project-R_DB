# requirements.txt에 적힌 R 패키지를 한 번에 설치하고 불러온다.
#   RStudio 콘솔:  source("install_packages.R")   → 없는 패키지 설치 + 모두 library()
#   터미널:        Rscript install_packages.R      → 설치 확인만 (새 R 세션이라 불러오기는 의미 없음)
# 패키지를 추가할 때는 이 파일이 아니라 requirements.txt에 한 줄 추가한다.
# 서버에서 RMariaDB 설치가 실패하면 서버 관리자에게 libmariadb-dev 설치를 요청한다.

read_requirements <- function(path = "requirements.txt") {
  if (!file.exists(path)) stop(path, "가 없습니다. 저장소 루트에서 실행하세요.")
  lines <- readLines(path, encoding = "UTF-8", warn = FALSE)
  pkgs  <- trimws(sub("#.*$", "", lines))   # 주석 제거
  unique(pkgs[nzchar(pkgs)])
}

install_requirements <- function(path = "requirements.txt", load = TRUE,
                                 repos = "https://cloud.r-project.org") {
  pkgs    <- read_requirements(path)
  missing <- pkgs[!vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)]
  if (length(missing)) {
    message("설치할 패키지 ", length(missing), "개: ", paste(missing, collapse = ", "))
    install.packages(missing, repos = repos)
    still <- missing[!vapply(missing, requireNamespace, logical(1), quietly = TRUE)]
    if (length(still)) stop("설치 실패: ", paste(still, collapse = ", "), " (위 오류 메시지를 확인하세요)")
  } else {
    message(basename(path), "의 패키지 ", length(pkgs), "개가 모두 설치되어 있습니다.")
  }
  if (load) {
    # 파일 순서대로 불러온다. 마지막에 불러온 패키지의 함수가 이름 충돌 시 우선한다.
    for (p in pkgs) suppressPackageStartupMessages(library(p, character.only = TRUE))
    message("불러온 패키지: ", paste(pkgs, collapse = ", "))
  }
  invisible(pkgs)
}

# testthat에서 함수만 불러올 때는 실행하지 않는다.
# RStudio에서 source()하면 불러오기까지, Rscript로 실행하면 설치 확인만 한다.
# main.R처럼 다른 스크립트에서 불러오기까지 원하면 options(load_requirements = TRUE) 후 source()한다.
if (!identical(Sys.getenv("TESTTHAT"), "true")) {
  install_requirements(load = interactive() || isTRUE(getOption("load_requirements")))
}
