# 원본 CSV 3종 → 출처별 정제·감사 기록 → 공통 변수 통합 CSV 2종
# 실행: 저장소 루트에서  Rscript R/preprocessing.R
# 기본 R만 사용합니다 (추가 패키지 없음). 원본 파일은 수정하지 않습니다.
#
# 결과
#   data/processed/merged_all.csv             전체 259,736행 (BMI·이진 라벨 결측 포함)
#   data/processed/merged_analysis_ready.csv  연령대·성별·BMI·이진 라벨이 모두 있는 255,088행
#   data/processed/audit/                     출처별 정제 CSV, 감사 기록, Mendeley 검토 플래그
# 학습/평가 분할은 팀 회의에서 정한 뒤 추가합니다.

RAW_DIR   <- file.path("data", "raw")
OUT_DIR   <- file.path("data", "processed")
AUDIT_DIR <- file.path(OUT_DIR, "audit")

PIMA_COLUMNS <- c("pregnancies", "glucose_ogtt", "diastolic_bp", "skin_thickness",
                  "insulin_2h", "bmi", "diabetes_pedigree", "age_years", "diabetes_status")
PIMA_ZERO_AS_MISSING <- c("glucose_ogtt", "diastolic_bp", "skin_thickness", "insulin_2h", "bmi")

# BRFSS 연령 코드: 1 = 18–24세, 2 = 25–29세, …, 12 = 75–79세, 13 = 80세 이상
AGE_BREAKS <- c(18, seq(25, 80, by = 5), Inf)
AGE_CODES  <- 1:13

# Mendeley BMI 를 결측으로 볼 검토 플래그 (팀 기준)
MENDELEY_BMI_FLAGS <- c("height_outside_review_range", "low_weight",
                        "bmi_outside_review_range", "bmi_formula_difference")

age_codes <- function(years) {
  cut(years, breaks = AGE_BREAKS, labels = FALSE, right = FALSE)  # [18, 25), [25, 30), …
}

write_out <- function(df, path) {
  write.csv(df, path, row.names = FALSE, na = "", quote = FALSE)
}

check_labels <- function(x, allowed, file) {
  if (anyNA(x) || !all(unique(x) %in% allowed)) stop(file, ": unexpected outcome labels")
}

# 1) 출처별 정제 -------------------------------------------------------------
clean_sources <- function(raw_dir = RAW_DIR, audit_dir = AUDIT_DIR) {
  dir.create(audit_dir, recursive = TRUE, showWarnings = FALSE)
  dataset_summary <- list(); column_summary <- list(); label_summary <- list()

  specs <- list(
    list(name = "brfss2015", file = "BRFSS2015-data.csv",        target = "Diabetes_012",    codes = c(0, 1, 2)),
    list(name = "mendeley",  file = "mendeley-data.csv",         target = "diabetic",        codes = c("No", "Yes")),
    list(name = "pima",      file = "pima-indians-diabetes.csv", target = "diabetes_status", codes = c(0, 1))
  )

  for (s in specs) {
    path <- file.path(raw_dir, s$file)
    if (s$name == "pima") {
      raw <- read.csv(path, header = FALSE, col.names = PIMA_COLUMNS)
    } else {
      raw <- read.csv(path, stringsAsFactors = FALSE)
    }
    check_labels(raw[[s$target]], s$codes, s$file)
    data <- raw
    flags <- NULL

    if (s$name == "brfss2015") {
      if (any(vapply(data, function(v) any(v %% 1 != 0), logical(1)))) {
        stop(s$file, ": expected complete integer codes")
      }
      data[] <- lapply(data, as.integer)
      names(data)[names(data) == "Age"] <- "age_group"
    } else if (s$name == "mendeley") {
      calculated_bmi <- data$weight / data$height^2
      tolerance <- pmax(calculated_bmi * 0.05, 1)
      flags <- data.frame(
        zero_glucose                = data$glucose == 0,
        low_pulse                   = data$pulse_rate < 30,
        height_outside_review_range = !(data$height >= 1 & data$height <= 2.5),
        low_weight                  = data$weight < 25,
        bmi_outside_review_range    = !(data$bmi >= 10 & data$bmi <= 80),
        bmi_formula_difference      = abs(data$bmi - calculated_bmi) > tolerance,
        bp_order                    = data$systolic_bp <= data$diastolic_bp
      )
      data$glucose[flags$zero_glucose] <- NA
      data[[s$target]] <- match(data[[s$target]], c("No", "Yes")) - 1L
    } else {
      for (col in PIMA_ZERO_AS_MISSING) data[[col]][data[[col]] == 0] <- NA
    }

    names(data)[names(data) == s$target] <- "diabetes_status"
    data <- cbind(source_row = seq_len(nrow(data)), data)
    stopifnot(nrow(data) == nrow(raw))
    write_out(data, file.path(audit_dir, paste0(s$name, "_clean.csv")))

    if (!is.null(flags)) {
      review <- cbind(source_row = data$source_row, as.data.frame(lapply(flags, as.integer)))
      affected <- rowSums(review[, -1]) > 0
      write_out(review[affected, ], file.path(audit_dir, "mendeley_review.csv"))
      cat("Mendeley review flags:", sum(affected), "rows\n")
      print(colSums(review[, -1]))
    }

    dataset_summary[[s$name]] <- data.frame(
      dataset = s$name, input_rows = nrow(raw), output_rows = nrow(data),
      original_columns = ncol(raw), repeated_value_rows = sum(duplicated(raw)),
      rows_with_missing = sum(!complete.cases(data))
    )
    column_summary[[s$name]] <- data.frame(
      dataset = s$name, source_column = names(raw), output_column = names(data)[-1],
      type = vapply(data[-1], function(v) class(v)[1], character(1)),
      missing_before = vapply(raw, function(v) sum(is.na(v)), integer(1)),
      missing_after = vapply(data[-1], function(v) sum(is.na(v)), integer(1)),
      distinct_after = vapply(data[-1], function(v) length(unique(na.omit(v))), integer(1)),
      row.names = NULL
    )
    counts <- table(data$diabetes_status)
    label_summary[[s$name]] <- data.frame(
      dataset = s$name, diabetes_status = names(counts), count = as.integer(counts),
      percent = round(as.integer(counts) / nrow(data) * 100, 4)
    )
  }

  write_out(do.call(rbind, dataset_summary), file.path(audit_dir, "audit_datasets.csv"))
  write_out(do.call(rbind, column_summary),  file.path(audit_dir, "audit_columns.csv"))
  write_out(do.call(rbind, label_summary),   file.path(audit_dir, "audit_labels.csv"))
  invisible(audit_dir)
}

# 2) 공통 변수 통합 ----------------------------------------------------------
build_merged <- function(audit_dir = AUDIT_DIR) {
  read_clean <- function(name) read.csv(file.path(audit_dir, paste0(name, "_clean.csv")))

  brfss <- read_clean("brfss2015")
  b <- data.frame(
    source = "brfss2015", source_row = brfss$source_row, age_group = brfss$age_group,
    bmi = brfss$BMI, source_diabetes_status = brfss$diabetes_status,
    diabetes = c(0L, NA, 1L)[brfss$diabetes_status + 1L]   # 0 → 0, 1(전당뇨) → NA, 2 → 1
  )

  mend <- read_clean("mendeley")
  review <- read.csv(file.path(audit_dir, "mendeley_review.csv"))
  flagged <- review$source_row[rowSums(review[MENDELEY_BMI_FLAGS]) > 0]
  m <- data.frame(
    source = "mendeley", source_row = mend$source_row, age_group = age_codes(mend$age),
    bmi = ifelse(mend$source_row %in% flagged, NA, mend$bmi),
    source_diabetes_status = mend$diabetes_status, diabetes = mend$diabetes_status
  )

  pima <- read_clean("pima")
  p <- data.frame(
    source = "pima", source_row = pima$source_row, age_group = age_codes(pima$age_years),
    bmi = pima$bmi, source_diabetes_status = pima$diabetes_status,
    diabetes = pima$diabetes_status
  )

  merged <- rbind(b, m, p)
  stopifnot(all(brfss$Sex %in% 0:1), all(mend$gender %in% c("Female", "Male")))
  details <- rbind(
    data.frame(source = "brfss2015", source_row = brfss$source_row, age_years = NA_integer_,
               sex = c("Female", "Male")[brfss$Sex + 1L], hypertension = brfss$HighBP,
               glucose = NA_real_, glucose_measure = NA_character_, stroke = brfss$Stroke,
               family_diabetes = NA_integer_, diabetes_pedigree = NA_real_,
               family_hypertension = NA_integer_, systolic_bp = NA_real_,
               diastolic_bp = NA_real_),
    data.frame(source = "mendeley", source_row = mend$source_row, age_years = mend$age,
               sex = mend$gender, hypertension = mend$hypertensive, glucose = mend$glucose,
               glucose_measure = "diabd_recorded", stroke = mend$stroke,
               family_diabetes = mend$family_diabetes, diabetes_pedigree = NA_real_,
               family_hypertension = mend$family_hypertension, systolic_bp = mend$systolic_bp,
               diastolic_bp = mend$diastolic_bp),
    data.frame(source = "pima", source_row = pima$source_row, age_years = pima$age_years,
               sex = "Female", hypertension = NA_integer_, glucose = pima$glucose_ogtt,
               glucose_measure = "pima_ogtt", stroke = NA_integer_,
               family_diabetes = NA_integer_, diabetes_pedigree = pima$diabetes_pedigree,
               family_hypertension = NA_integer_, systolic_bp = NA_real_,
               diastolic_bp = pima$diastolic_bp)
  )
  keys <- c("source", "source_row")
  stopifnot(identical(merged[keys], details[keys]))
  merged <- cbind(merged, details[setdiff(names(details), keys)])
  merged$diabetes_class <- ifelse(is.na(merged$diabetes), "prediabetes",
                                  ifelse(merged$diabetes == 1L, "diabetes", "negative"))
  stopifnot(
    !anyDuplicated(merged[c("source", "source_row")]),
    !anyNA(merged$age_group), all(merged$age_group %in% AGE_CODES)
  )
  required <- c("age_group", "sex", "bmi", "diabetes")
  ready <- merged[complete.cases(merged[required]), ]
  stopifnot(!anyNA(ready[required]), all(ready$diabetes %in% 0:1),
            all(tapply(ready$diabetes, ready$source, function(v) length(unique(v))) == 2))
  list(all = merged, ready = ready)
}

main <- function() {
  if (!dir.exists(RAW_DIR)) stop("저장소 루트에서 실행하세요: Rscript R/preprocessing.R")
  clean_sources()
  out <- build_merged()
  write_out(out$all,   file.path(OUT_DIR, "merged_all.csv"))
  write_out(out$ready, file.path(OUT_DIR, "merged_analysis_ready.csv"))

  coverage <- do.call(rbind, lapply(split(out$ready, out$ready$source), function(part) {
    fields <- setdiff(names(part), c("source", "source_row"))
    data.frame(source = part$source[1L], column = fields, rows = nrow(part),
               available = unname(colSums(!is.na(part[fields]))))
  }))
  write_out(coverage, file.path(AUDIT_DIR, "coverage.csv"))

  for (name in names(out)) {
    file <- if (name == "all") "merged_all.csv" else "merged_analysis_ready.csv"
    back <- read.csv(file.path(OUT_DIR, file), na.strings = c("", "NA"))
    stopifnot(isTRUE(all.equal(back, out[[name]], check.attributes = FALSE)))
  }

  cat("Merged rows:\n");   print(table(out$all$source))
  cat("Analysis rows:\n"); print(table(source = out$ready$source, diabetes = out$ready$diabetes))
  cat("Total:", nrow(out$all), "/", nrow(out$ready), "\n")
}

if (sys.nframe() == 0L) main()
