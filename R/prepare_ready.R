# Usage: Rscript R/prepare_ready.R [PREVIOUS_MERGED_ALL]
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) stop("Usage: Rscript R/prepare_ready.R [PREVIOUS_MERGED_ALL]")
if (!file.exists("R/preprocessing.R")) stop("Run this command from the repository root.")
prep <- new.env()
source("R/preprocessing.R", local = prep)
audit <- tempfile("ready-audit-")
prep$clean_sources("data/raw", audit_dir = audit)
before <- prep$build_merged(audit_dir = audit)$all
if (length(args) == 1L) {
  previous <- read.csv(args[1L], na.strings = c("", "NA"))
  stopifnot(isTRUE(all.equal(before, previous, check.attributes = FALSE)))
}
read_clean <- function(name) read.csv(file.path(audit, paste0(name, "_clean.csv")),
                                      na.strings = c("", "NA"))
b <- read_clean("brfss2015")
m <- read_clean("mendeley")
p <- read_clean("pima")
m_raw <- read.csv(file.path("data", "raw", "mendeley-data.csv"))

b_map <- c(HighBP="high_bp", HighChol="high_chol", CholCheck="chol_check", BMI="bmi",
           Smoker="smoker", Stroke="stroke", HeartDiseaseorAttack="heart_disease_or_attack",
           PhysActivity="phys_activity", Fruits="fruits", Veggies="veggies",
           HvyAlcoholConsump="hvy_alcohol_consump", AnyHealthcare="any_healthcare",
           NoDocbcCost="no_doc_bc_cost", GenHlth="gen_hlth", MentHlth="ment_hlth",
           PhysHlth="phys_hlth", DiffWalk="diff_walk", Sex="sex", age_group="age_group",
           Education="education", Income="income")
brfss_all <- b[names(b_map)]
names(brfss_all) <- unname(b_map)
stopifnot(ncol(brfss_all) == 21L, all(vapply(brfss_all, is.integer, logical(1))))
b_binary <- c("high_bp", "high_chol", "chol_check", "smoker", "stroke",
              "heart_disease_or_attack", "phys_activity", "fruits", "veggies",
              "hvy_alcohol_consump", "any_healthcare", "no_doc_bc_cost", "diff_walk", "sex")
stopifnot(all(vapply(brfss_all[b_binary], function(x) all(x %in% 0:1), logical(1))),
          all(brfss_all$gen_hlth %in% 1:5), all(brfss_all$age_group %in% 1:13),
          all(brfss_all$education %in% 1:6), all(brfss_all$income %in% 1:8))
b_keep <- b$diabetes_status != 1L
brfss <- brfss_all[b_keep, ]
brfss$diabetes <- as.integer(b$diabetes_status[b_keep] == 2L)
brfss$is_duplicate <- as.integer(duplicated(brfss) | duplicated(brfss, fromLast = TRUE))
group_cols <- setdiff(names(brfss), "is_duplicate")
b_keys <- do.call(paste, c(brfss[group_cols], sep = ":"))
b_groups <- match(b_keys, unique(b_keys))

mendeley <- m[setdiff(names(m), "source_row")]
names(mendeley)[names(mendeley) == "gender"] <- "sex"
names(mendeley)[names(mendeley) == "diabetes_status"] <- "diabetes"
mendeley$sex <- as.integer(mendeley$sex == "Male")
m_bmi <- is.na(before$bmi[before$source == "mendeley"])
mendeley$bmi[m_bmi] <- NA_real_
low_glucose <- !is.na(m_raw$glucose) & m_raw$glucose < 2
mendeley$glucose[low_glucose] <- NA_real_

pima <- p[setdiff(names(p), "source_row")]
names(pima)[names(pima) == "diabetes_status"] <- "diabetes"

# Randomize units inside each label stratum. BRFSS units are whole identical-record
# groups, so repeated records cannot cross splits. Choose the nearest 70% boundary.
stratified_split <- function(y, groups = seq_along(y)) {
  out <- rep("test", length(y))
  for (label in sort(unique(y))) {
    idx <- which(y == label)
    id <- match(groups[idx], unique(groups[idx]))
    sizes <- tabulate(id)
    order <- sample.int(length(sizes))
    totals <- c(0L, cumsum(sizes[order]))
    n_groups <- which.min(abs(totals - 0.7 * length(idx))) - 1L
    out[idx[id %in% order[seq_len(n_groups)]]] <- "train"
  }
  out
}
set.seed(42, kind = "Mersenne-Twister", normal.kind = "Inversion", sample.kind = "Rejection")
brfss$split <- stratified_split(brfss$diabetes, b_groups)
mendeley$split <- stratified_split(mendeley$diabetes)
pima$split <- stratified_split(pima$diabetes)
stopifnot(!anyDuplicated(unique(data.frame(group = b_groups, split = brfss$split))$group))

# Reuse the same per-source split, so each observation stays in the same partition.
common <- before[!is.na(before$diabetes), c("age_group", "sex", "bmi", "diabetes", "source")]
stopifnot(identical(common$source, rep(c("brfss2015","mendeley","pima"),
        c(nrow(brfss), nrow(mendeley), nrow(pima)))))
common$sex <- as.integer(common$sex == "Male")
common$split <- c(brfss$split, mendeley$split, pima$split)
stopifnot(identical(common$diabetes, c(brfss$diabetes, mendeley$diabetes, pima$diabetes)),
          isTRUE(all.equal(common$bmi, c(brfss$bmi, mendeley$bmi, pima$bmi))))
exports <- list(brfss_ready=brfss, mendeley_ready=mendeley, pima_ready=pima, common_ready=common)
out <- file.path("data", "processed", "ready")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
for (name in names(exports)) {
  x <- exports[[name]]
  stopifnot(all(grepl("^[a-z][a-z0-9_]*$", names(x))),
            all(x$diabetes %in% 0:1), !anyNA(x$split))
  path <- file.path(out, paste0(name, ".csv"))
  write.csv(x, path, row.names = FALSE, na = "NA", fileEncoding = "UTF-8")
  check <- read.csv(path, na.strings = "NA", fileEncoding = "UTF-8")
  stopifnot(isTRUE(all.equal(check, x, check.attributes = FALSE)))
}

format_n <- function(x) formatC(x, format = "d", big.mark = ",")
pct <- function(x, n) sprintf("%.2f%%", 100 * x / n)
md_row <- function(...) paste0("| ", paste(..., sep = " | "), " |")
md_table <- function(headers, rows) {
  c(do.call(md_row, as.list(headers)), do.call(md_row, as.list(rep("---", length(headers)))), rows)
}
definitions <- read.delim(file.path("docs", "variable_definitions.tsv"),
                          fileEncoding = "UTF-8", quote = "", stringsAsFactors = FALSE)
book <- c("# 분석용 자료 변수 설명서", "",
          "CSV는 UTF-8이며 결측값은 `NA`다. 결측률의 분모는 해당 파일의 전체 행 수다.",
          "정수 이진 코드는 R에서 검정과 범주형 모델링에 맞게 factor로 변환할 수 있다.", "")
for (file in names(exports)) {
  x <- exports[[file]]
  field <- vapply(names(x), function(key) {
    def <- definitions[definitions$file == file & definitions$column == key, ]
    if (!nrow(def)) def <- definitions[definitions$file == "shared" & definitions$column == key, ]
    stopifnot(nrow(def) == 1L)
    n_na <- sum(is.na(x[[key]]))
    md_row(paste0("`", key, "`"), def$description, def$type, def$unit, def$codes,
           sprintf("%s (%s)%s", format_n(n_na), pct(n_na, nrow(x)),
                   if (file == "pima_ready" && n_na / nrow(x) >= 0.30) " · 모델 제외 권장" else ""))
  }, character(1))
  book <- c(book, paste0("## ", file, ".csv"), "",
             md_table(c("변수", "설명", "자료형", "단위", "코드·역할", "결측 건수 (비율)"), field), "")
}
book <- c(book, "## 원본 정의 출처", "",
          "- [BRFSS 가공본 데이터 사전](https://gedeck.github.io/DS-6030/datasets/diabetes.html) 및 [CDC 2015 코드북](https://www.cdc.gov/brfss/annual_data/2015/pdf/codebook15_llcp.pdf)",
          "- [DiaBD 원 논문 표 1·2 및 §4.3](https://pmc.ncbi.nlm.nih.gov/articles/PMC12221696/)",
          "- [Pima 및 mlbench 보정 정의](https://search.r-project.org/CRAN/refmans/mlbench/help/PimaIndiansDiabetes.html)")
writeLines(enc2utf8(book), file.path(out, "codebook.md"), useBytes = TRUE)

distribution <- function(x, title) {
  do.call(c, lapply(c("전체", "train", "test"), function(part) {
    y <- if (part == "전체") x else x[x$split == part, ]
    n1 <- sum(y$diabetes == 1L)
    n0 <- nrow(y) - n1
    md_row(title, part, format_n(nrow(y)), format_n(n0), format_n(n1),
           pct(n0, nrow(y)), pct(n1, nrow(y)), pct(nrow(y), nrow(x)))
  }))
}
dup_extra <- sum(duplicated(b_keys))
dup_marked <- sum(brfss$is_duplicate)
dup_groups <- length(unique(b_keys[brfss$is_duplicate == 1L]))
z <- vapply(prep$PIMA_ZERO_AS_MISSING, function(key) sum(is.na(pima[[key]])), integer(1))
report <- c("# 분석용 데이터 전처리 보고서", "",
 "원본 세 CSV를 각각 정제했다. 기존 18열 병합 규칙을 재사용해 공통본을 만들었다. 기존 merged_all.csv와 대조하려면 실행 명령에 해당 파일 경로를 추가한다. CSV는 data/processed/ready에 출력한다.", "",
 "## 원본에서 최종 파일까지", "",
 md_table(c("파일", "입력 행", "최종 행", "변경과 제외"), c(
   md_row("brfss_ready.csv", format_n(nrow(b)), format_n(nrow(brfss)),
          sprintf("전당뇨 %s행 제외. 원본 설명변수 21개, 이진 타깃, 중복 표시, split을 보존.", format_n(sum(!b_keep)))),
   md_row("mendeley_ready.csv", format_n(nrow(m)), format_n(nrow(mendeley)),
          sprintf("행 제외 0. BMI 검토 %d행과 혈당 2.0 미만 %d행의 해당 값만 NA.", sum(m_bmi), sum(low_glucose))),
   md_row("pima_ready.csv", format_n(nrow(p)), format_n(nrow(pima)),
          "행 제외 0. 5개 측정 열의 0을 NA로 변환. 임신 횟수와 혈통 점수 유지."),
   md_row("common_ready.csv", format_n(nrow(before)), format_n(nrow(common)),
          "BRFSS 전당뇨만 제외. BMI NA 17행 보존. 공통 5개 열과 split."))), "",
 "## BRFSS 품질 점검", "",
 sprintf("- BMI > 70은 원본 %d행, 전당뇨 제외 후 %d행이다. BMI는 모두 유지했다.",
         sum(brfss_all$bmi > 70), sum(brfss$bmi > 70)),
 sprintf("- 이진 분석본에서 21개 설명변수와 타깃이 같은 패턴은 %s개 그룹, 포함 행은 %s행, 그룹별 첫 행 이후 반복은 %s행이다. 모든 그룹 구성원을 is_duplicate=1로 표시했으며 제거한 행은 없다.",
         format_n(dup_groups), format_n(dup_marked), format_n(dup_extra)),
 sprintf("- 원본 3분류 기준으로는 그룹별 첫 행 이후 반복이 %s행이다.", format_n(sum(duplicated(b[c(names(b_map), "diabetes_status")])))),
 "- 동일 패턴은 동일 응답자라는 증거가 없으므로 그대로 유지했다. is_duplicate는 감사용이며 모델 입력에서 제외한다. 분할에서 동일 패턴의 모든 행을 같은 쪽에 배정했다.", "",
 "## DiaBD 혈당과 라벨 근거", "",
 "- 확인된 내용. 원 논문 표 2는 혈당을 mmol/L로 표기한다. §4.3은 방문 때 임의 시점에 혈당을 측정했다고 설명하며, 표 1은 Diabetic을 No/Yes 분류로 정의한다.",
 "- 확인되지 않은 내용. 공개 설명에서 각 행의 Diabetic 라벨을 해당 glucose 값이나 특정 혈당 임계값으로 만드는 규칙은 확인되지 않았다. 측정과 진단 순서도 확정할 수 없다. 따라서 라벨 누수가 확인됐다고 단정할 수 없다.",
 "- 분석 기준. 같은 혈당값이 진단 라벨 생성에 사용됐다면 이를 설명변수로 넣을 때 타깃 누수가 생긴다. 라벨 생성 과정과 예측 시점의 혈당 가용성을 확인하기 전에는 혈당 없는 기준 모델을 우선 사용한다.",
 sprintf("- 프로젝트 규칙으로 2.0 mmol/L 미만 %d행의 혈당을 NA로 바꿨다. 기존 0값 %d행과 새로 NA 처리한 %d행을 포함한다. 해당 행의 타깃은 음성 %d행, 양성 %d행이다. 임상 진단 기준으로 사용하지 않는다.",
         sum(low_glucose), sum(m_raw$glucose == 0), sum(low_glucose & m_raw$glucose != 0),
         sum(low_glucose & mendeley$diabetes == 0), sum(low_glucose & mendeley$diabetes == 1)),
 "- 기존 BMI 검토 조건은 신장 1–2.5m 범위 밖, 체중 25kg 미만, BMI 10–80 범위 밖 또는 기록 BMI와 계산 BMI 차이가 max(1, 계산 BMI의 5%)를 초과하는 경우다.",
 "- 기존 감사 규칙에서 낮은 맥박은 플래그 역할을 한다. BMI 관련 대상의 BMI만 NA로 유지하며, 맥박·혈압·키·체중의 관측값은 이 분석본에 보존했다.",
 "- [DiaBD 원 논문](https://pmc.ncbi.nlm.nih.gov/articles/PMC12221696/) · [공개 배포 설명](https://data.mendeley.com/datasets/m8cgwxs9s6/1)", "",
 "## Pima 변수별 결측", "",
 sprintf("0 → NA 변환 건수는 다음과 같다. %s. 임신 횟수의 0은 유효하며 당뇨 혈통 점수는 원본 수치를 유지한다.",
         paste(sprintf("`%s` %d건", names(z), z), collapse = ", ")),
 md_table(c("변수", "결측 수", "결측률", "모델링 표시"), vapply(names(pima), function(key) {
   n <- sum(is.na(pima[[key]]))
   md_row(key, format_n(n), pct(n, nrow(pima)),
          if (n / nrow(pima) >= 0.30) "모델 제외 권장" else "—")
 }, character(1))), "",
 "## 층화 분할과 타깃 분포", "",
 "시드 42. 출처 안에서 각 이진 라벨의 약 70%를 train에 배정한다. BRFSS는 동일 패턴을 한 묶음으로 배정해 행 수가 70%에 가장 가까운 경계를 택했다. common은 출처별 분할을 그대로 이어 붙여 동일 관측치가 다른 파일의 반대편 분할에 들어가지 않는다. 축소된 공통 열에서만 같은 값 조합은 다른 사람일 수 있다.", "",
 md_table(c("파일 또는 출처", "구분", "전체 행", "음성", "양성", "음성 비율", "양성 비율", "파일 또는 출처 내 비중"),
   c(unlist(Map(distribution, exports, paste0(names(exports), ".csv"))),
     unlist(Map(distribution, split(common, common$source), paste("common", sort(unique(common$source))))))), "",
 "## R 분석 사용 기준", "",
 "- 카이제곱 검정에서는 범주 코드를 범주로 해석하고 기대빈도를 확인한다. t-검정과 상관분석에는 선택 변수의 완전 관측 건수도 함께 기록한다.",
 "- 로지스틱 회귀, 분류 트리, 랜덤포레스트의 결과변수는 diabetes다. 선형회귀는 BMI 등 연구 질문에 맞는 연속형 결과를 선택한다. 같은 변수를 결과와 설명변수에 동시에 넣지 않는다.",
 "- 결측 대치와 변환 기준은 훈련 데이터로 추정한다. 평가 데이터에는 그 기준을 적용한다. common의 source와 split은 모델 입력에서 제외하고, 출처별 분석·평가와 분할에 사용한다.",
 "- 공개 자료의 당뇨 라벨 정의와 모집단은 출처별로 다르다. 전체를 합한 양성률은 프로젝트 표본의 비율이다.", "",
 "## 재현", "",
 sprintf("검증 환경 %s. 기본 R로 실행한다.", R.version.string), "",
 "```bash", "Rscript R/prepare_ready.R", "# 선택 검증: Rscript R/prepare_ready.R data/processed/merged_all.csv", "```")
writeLines(enc2utf8(report), file.path(out, "preprocessing_report.md"), useBytes = TRUE)
unlink(audit, recursive = TRUE)
cat("Created and verified:", paste(names(exports), collapse = ", "), "\n")
