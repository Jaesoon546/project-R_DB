# 실행 환경(R·패키지 버전)을 docs/session_info.txt에 기록한다.
# 결과를 낸 환경이 바뀌면 저장소 루트에서 다시 실행한다:  Rscript scripts/session_info.R
# 패키지 목록은 requirements.txt와 같게 유지한다 (# 뒤 설명과 빈 줄 제외)
pkgs <- trimws(sub("#.*$", "", readLines("requirements.txt", encoding = "UTF-8")))
pkgs <- pkgs[nzchar(pkgs)]
version_of <- function(p) if (requireNamespace(p, quietly = TRUE)) as.character(packageVersion(p)) else "미설치"
lines <- c(
  paste("기록 일시:", format(Sys.time(), "%Y-%m-%d %H:%M %Z")),
  paste("R:", R.version.string),
  paste("플랫폼:", R.version$platform),
  paste("로캘(문자 인코딩):", Sys.getlocale("LC_CTYPE")),
  "",
  "패키지 버전",
  sprintf("  %-21s %s", pkgs, vapply(pkgs, version_of, character(1))),
  "",
  "난수: set.seed(42, kind = \"Mersenne-Twister\", normal.kind = \"Inversion\", sample.kind = \"Rejection\")"
)
writeLines(enc2utf8(lines), file.path("docs", "session_info.txt"), useBytes = TRUE)
cat(lines, sep = "\n")
