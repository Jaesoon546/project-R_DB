# 테스트는 저장소 루트를 기준으로 파일을 찾는다.
# test_dir()는 작업 폴더를 tests/testthat으로 바꾸므로 두 단계 위가 루트다.
repo_root <- normalizePath(file.path("..", ".."))
repo_path <- function(...) file.path(repo_root, ...)
