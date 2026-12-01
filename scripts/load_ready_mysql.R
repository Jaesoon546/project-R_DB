# 출처별 분석본 4개를 공용 MySQL에 최초 적재하거나(--check 없이) 적재 상태를 검증한다(--check).
# 저장소 루트에서 실행. DBI, RMariaDB 필요. 접속 정보는 ~/.Renviron (DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD)
# Usage: Rscript scripts/load_ready_mysql.R [CSV_DIRECTORY] [--check]
layout <- list(
  brfss_ready = strsplit(paste(
    "high_bp high_chol chol_check bmi smoker stroke heart_disease_or_attack",
    "phys_activity fruits veggies hvy_alcohol_consump any_healthcare no_doc_bc_cost",
    "gen_hlth ment_hlth phys_hlth diff_walk sex age_group education income",
    "diabetes is_duplicate split"), " ", fixed = TRUE)[[1L]],
  mendeley_ready = strsplit(paste(
    "age sex pulse_rate systolic_bp diastolic_bp glucose height weight bmi family_diabetes",
    "hypertensive family_hypertension cardiovascular_disease stroke diabetes split"),
    " ", fixed = TRUE)[[1L]],
  pima_ready = strsplit(paste(
    "pregnancies glucose_ogtt diastolic_bp skin_thickness insulin_2h bmi",
    "diabetes_pedigree age_years diabetes split"), " ", fixed = TRUE)[[1L]],
  common_ready = c("age_group", "sex", "bmi", "diabetes", "source", "split")
)
expected_n <- c(brfss_ready = 249049L, mendeley_ready = 5288L,
                pima_ready = 768L, common_ready = 255105L)

read_inputs <- function(root) {
  datasets <- lapply(names(layout), function(table) {
    x <- read.csv(file.path(root, paste0(table, ".csv")),
                  na.strings = "NA", fileEncoding = "UTF-8", check.names = FALSE)
    stopifnot(identical(names(x), layout[[table]]), nrow(x) == expected_n[[table]],
              all(x$diabetes %in% 0:1), all(x$split %in% c("train", "test")))
    x
  })
  names(datasets) <- names(layout)
  by_source <- datasets[1:3]
  common <- datasets$common_ready
  stopifnot(identical(common$source, rep(c("brfss2015", "mendeley", "pima"),
                                      times = vapply(by_source, nrow, integer(1)))),
            identical(common$split, unlist(lapply(by_source, "[[", "split"), use.names = FALSE)),
            identical(common$diabetes, unlist(lapply(by_source, "[[", "diabetes"), use.names = FALSE)),
            isTRUE(all.equal(common$bmi, unlist(lapply(by_source, "[[", "bmi"), use.names = FALSE))))
  datasets
}

create_empty_table <- function(con, name, rows) {
  q <- function(x) as.character(DBI::dbQuoteIdentifier(con, x))
  fields <- vapply(names(rows), function(field) {
    type <- switch(field, split = "VARCHAR(5) NOT NULL", source = "VARCHAR(16) NOT NULL",
                   diabetes = "TINYINT UNSIGNED NOT NULL",
                   if (is.integer(rows[[field]])) "INT" else "DOUBLE")
    paste(q(field), type)
  }, character(1))
  DBI::dbExecute(con, paste0("CREATE TABLE IF NOT EXISTS ", q(name), " (",
      paste(c(fields, paste0("KEY by_split_diabetes (", q("split"), ", ", q("diabetes"), ")")),
            collapse = ", "), ") ENGINE=InnoDB"))
  if (!identical(DBI::dbListFields(con, name), names(rows))) {
    stop("Existing table has a different schema: ", name)
  }
  engine <- DBI::dbGetQuery(con, paste(
    "SELECT ENGINE AS engine FROM information_schema.TABLES",
    "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?"), params = list(name))
  if (!identical(engine$engine, "InnoDB")) stop("Expected InnoDB table: ", name)
}

validate_counts <- function(con, name, rows) {
  q <- function(x) as.character(DBI::dbQuoteIdentifier(con, x))
  observed <- DBI::dbGetQuery(con, paste(
    "SELECT", q("split"), ",", q("diabetes"), ", COUNT(*) AS n FROM", q(name),
    "GROUP BY", q("split"), ",", q("diabetes")))
  expected <- as.data.frame(table(split = rows$split, diabetes = rows$diabetes),
                            stringsAsFactors = FALSE)
  check <- merge(expected, observed, by = c("split", "diabetes"), all = TRUE)
  if (anyNA(check) || !all(check$Freq == as.numeric(check$n))) {
    stop("SQL split/class counts differ for ", name)
  }
  result <- data.frame(table_name = name, split = observed$split,
                       diabetes = observed$diabetes, rows = as.numeric(observed$n))
  result[order(result$split, result$diabetes), ]
}

main <- function(args) {
  check_only <- "--check" %in% args
  directory <- args[args != "--check"]
  if (length(directory) > 1L || sum(args == "--check") > 1L) {
    stop("Usage: Rscript scripts/load_ready_mysql.R [CSV_DIRECTORY] [--check]")
  }
  if (!length(directory)) directory <- file.path("data", "processed", "ready")
  if (!requireNamespace("DBI", quietly = TRUE) || !requireNamespace("RMariaDB", quietly = TRUE)) {
    stop("Install the DBI and RMariaDB R packages.")
  }
  user <- Sys.getenv("DB_USER")
  if (!nzchar(user)) stop("Set DB_USER and DB_PASSWORD for the loading account.")
  datasets <- read_inputs(directory)
  port <- suppressWarnings(as.integer(Sys.getenv("DB_PORT", "3306")))
  if (is.na(port) || port < 1L || port > 65535L) stop("Invalid DB_PORT.")
  con <- DBI::dbConnect(RMariaDB::MariaDB(), host = Sys.getenv("DB_HOST", "127.0.0.1"),
                        port = port, dbname = Sys.getenv("DB_NAME", "diabetes_db"), username = user,
                        password = Sys.getenv("DB_PASSWORD"), load_data_local_infile = FALSE)
  on.exit(DBI::dbDisconnect(con))
  if (check_only) {
    results <- do.call(rbind, lapply(names(datasets), function(name) {
      if (!identical(DBI::dbListFields(con, name), names(datasets[[name]]))) {
        stop("Table schema differs from CSV: ", name)
      }
      validate_counts(con, name, datasets[[name]])
    }))
    print(results, row.names = FALSE)
    print(aggregate(rows ~ table_name, results, sum), row.names = FALSE)
    return(invisible(results))
  }
  lock <- DBI::dbGetQuery(con, "SELECT GET_LOCK('diabetes_db:ready_load', 10) AS acquired")
  if (!isTRUE(as.numeric(lock$acquired) == 1)) stop("Could not acquire the ready table import lock.")
  q <- function(x) as.character(DBI::dbQuoteIdentifier(con, x))
  for (name in names(datasets)) create_empty_table(con, name, datasets[[name]])
  results <- DBI::dbWithTransaction(con, {
    for (name in names(datasets)) {
      if (nrow(DBI::dbGetQuery(con, paste("SELECT 1 FROM", q(name), "LIMIT 1"))) > 0L) {
        stop("Table already contains data: ", name)
      }
    }
    do.call(rbind, lapply(names(datasets), function(name) {
      x <- datasets[[name]]
      for (start in seq.int(1L, nrow(x), by = 2000L)) {
        last <- min(nrow(x), start + 1999L)
        stopifnot(DBI::dbAppendTable(con, name, x[start:last, ]) == last - start + 1L)
      }
      validate_counts(con, name, x)
    }))
  })
  print(results, row.names = FALSE)
  print(aggregate(rows ~ table_name, results, sum), row.names = FALSE)
  invisible(results)
}
if (sys.nframe() == 0L) main(commandArgs(trailingOnly = TRUE))
