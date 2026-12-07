# 제출용 그림 모으기: results/plots/의 그림을 파트별 폴더로 복사한다.
# 저장소 루트에서 전체 실행 뒤에 실행한다.
#   RUN_ANALYSIS=1 RUN_MODELING=1 Rscript main.R
#   Rscript scripts/collect_figures.R              → docs/figures/<파트>/
#   Rscript scripts/collect_figures.R 다른/폴더     → 다른/폴더/<파트>/
# results/plots/에 있는 그림만 덮어쓴다. 폴더에 이미 있는 다른 그림은 지우지 않는다
# (results/plots/가 일부만 있을 때 제출용 그림이 사라지지 않도록).
# 파일 이름 규칙은 docs/figures_index.md의 장 구분과 같다.

if (!file.exists("main.R")) stop("저장소 루트에서 실행하세요.")
args <- commandArgs(trailingOnly = TRUE)
dest <- if (length(args)) args[1L] else file.path("docs", "figures")
src  <- file.path("results", "plots")
if (!dir.exists(src)) stop("results/plots/가 없습니다. 먼저 RUN_ANALYSIS=1 RUN_MODELING=1 Rscript main.R을 실행하세요.")

# 파트 폴더 이름 = 정규식 (위에서부터 먼저 맞는 파트로 간다)
parts <- c(
  "2_eda"         = "^eda_",
  "3_hypothesis"  = "^([0-9]+_|add[0-9]+_)",
  "4_correlation" = "(corrplot|pheatmap|scatter_matrix|^cor_|vif)",
  "5_modeling"    = "^(lr|dt|rf|ens|model)_"
)

files <- list.files(src, pattern = "\\.png$")
part_of <- vapply(files, function(f) {
  hit <- names(parts)[vapply(parts, grepl, logical(1), x = f)]
  if (length(hit)) hit[1L] else "9_other"
}, character(1))

# 1. 전처리 그림은 plot_ready.R이 docs/figures/에 바로 저장한다
pre <- file.path("docs", "figures", "ready_preprocessing.png")
dir.create(file.path(dest, "1_preprocessing"), recursive = TRUE, showWarnings = FALSE)
if (file.exists(pre)) invisible(file.copy(pre, file.path(dest, "1_preprocessing"), overwrite = TRUE))

for (p in c(names(parts), "9_other")) {
  out <- file.path(dest, p)
  sel <- files[part_of == p]
  if (!length(sel)) next
  dir.create(out, recursive = TRUE, showWarnings = FALSE)
  file.copy(file.path(src, sel), out, overwrite = TRUE)
}

counts <- table(factor(part_of, levels = c(names(parts), "9_other")))
message(sprintf("%-16s %3d개", "1_preprocessing", as.integer(file.exists(pre))))
for (p in names(counts)) if (counts[[p]] > 0 || p != "9_other") message(sprintf("%-16s %3d개", p, counts[[p]]))
if (counts[["9_other"]] > 0) {
  message("규칙에 없는 그림 (9_other): ", paste(files[part_of == "9_other"], collapse = ", "))
}
# docs/figures_index.md에 적힌 그림 중 results/plots/에 없는 것 (이전 그림이 그대로 남음)
index <- file.path("docs", "figures_index.md")
if (file.exists(index)) {
  listed <- unique(regmatches(readLines(index, encoding = "UTF-8"),
                              gregexpr("`[A-Za-z0-9][A-Za-z0-9_.]*\\.png", readLines(index, encoding = "UTF-8"))))
  listed <- setdiff(unique(sub("^`", "", unlist(listed))), "ready_preprocessing.png")
  absent <- setdiff(listed, files)
  if (length(absent)) message("results/plots/에 없어 복사하지 못한 그림 ", length(absent), "개: ",
                              paste(absent, collapse = ", "))
}
message("복사 완료: ", normalizePath(dest))
