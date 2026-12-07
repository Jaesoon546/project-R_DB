library(DBI)
library(RMariaDB)

connect_project <- function() {
  vars <- c("DB_HOST", "DB_NAME", "DB_USER")
  if (any(!nzchar(Sys.getenv(vars)))) {
    stop("Set DB_HOST, DB_NAME and DB_USER in the environment.")
  }
  port <- suppressWarnings(as.integer(Sys.getenv("DB_PORT", "3306")))
  if (is.na(port) || port < 1L || port > 65535L) stop("Invalid DB_PORT.")
  dbConnect(MariaDB(), host = Sys.getenv("DB_HOST"), port = port,
            dbname = Sys.getenv("DB_NAME"), username = Sys.getenv("DB_USER"),
            password = Sys.getenv("DB_PASSWORD"), load_data_local_infile = FALSE)
}

read_project_data <- function(con, dataset = c("analysis", "all"), cohort = NULL) {
  dataset <- match.arg(dataset)
  table <- project_tables()[if (dataset == "analysis") 2L else 1L]
  query <- paste("SELECT", paste(project_fields, collapse = ", "), "FROM", table)
  if (!is.null(cohort)) {
    stopifnot(is.character(cohort), length(cohort) == 1L,
              cohort %in% c("brfss2015", "mendeley", "pima"))
    return(dbGetQuery(con, paste(query, "WHERE source = ? ORDER BY source_row"),
                      params = list(cohort)))
  }
  dbGetQuery(con, paste(query, "ORDER BY source, source_row"))
}

project_fields <- c("source", "source_row", "age_group", "bmi",
                    "source_diabetes_status", "diabetes", "age_years", "sex",
                    "hypertension", "glucose", "glucose_measure", "stroke",
                    "family_diabetes", "diabetes_pedigree", "family_hypertension",
                    "systolic_bp", "diastolic_bp", "diabetes_class")

project_tables <- function(suffix = "") {
  paste0(c("diabetes_merged_all", "diabetes_analysis_ready"), suffix)
}

read_load_files <- function() {
  files <- c("merged_all.csv", "merged_analysis_ready.csv")
  rows <- lapply(file.path("data/processed", files), read.csv, na.strings = c("", "NA"))
  all <- rows[[1L]]
  ready <- rows[[2L]]
  required <- c("age_group", "sex", "bmi", "diabetes")
  stopifnot(
    all(vapply(rows, function(x) identical(names(x), project_fields), logical(1))),
    nrow(all) == 259736L, nrow(ready) == 255088L,
    !anyDuplicated(all[c("source", "source_row")]),
    all(all$age_group %in% 1:13), all(all$sex %in% c("Female", "Male")),
    !anyNA(ready[required]), all(ready$diabetes %in% 0:1)
  )
  expected <- all[complete.cases(all[required]), ]
  row.names(expected) <- NULL
  stopifnot(identical(expected, ready))
  rows
}

read_table_counts <- function(con, table) {
  dbGetQuery(con, paste("SELECT source, diabetes_class, COUNT(*) AS n FROM", table,
                       "GROUP BY source, diabetes_class"))
}

same_counts <- function(con, table, rows) {
  observed <- read_table_counts(con, table)
  expected <- aggregate(source_row ~ source + diabetes_class, rows, length)
  names(expected)[3L] <- "n"
  actual <- merge(expected, observed, by = c("source", "diabetes_class"), all = TRUE)
  if (anyNA(actual) || !all(as.numeric(actual$n.y) == actual$n.x)) {
    stop("Source/class counts differ for ", table)
  }
  invisible(observed)
}

check_schema <- function(con, tables) {
  for (table in tables) {
    if (!dbExistsTable(con, table) || !setequal(dbListFields(con, table), project_fields)) {
      stop("Missing or unexpected schema for ", table, ". Follow legacy/README.md.")
    }
  }
}

load_data <- function(con, rows, tables) {
  check_schema(con, tables)
  dbWithTransaction(con, {
    for (table in tables) {
      if (nrow(dbGetQuery(con, paste("SELECT 1 FROM", table, "LIMIT 1"))) != 0L) {
        stop("Table already contains rows: ", table)
      }
    }
    for (i in seq_along(tables)) {
      data <- rows[[i]]
      for (start in seq.int(1L, nrow(data), by = 2000L)) {
        end <- min(start + 1999L, nrow(data))
        stopifnot(dbAppendTable(con, tables[i], data[start:end, ]) == end - start + 1L)
      }
      print(same_counts(con, tables[i], data))
    }
  })
}

stage_tables <- function(con) {
  sql <- readLines("legacy/diabetes_integration.sql")
  sql <- paste(sql[!startsWith(sql, "--")], collapse = "\n")
  tables <- project_tables("_next")
  for (i in seq_along(tables)) {
    sql <- gsub(project_tables()[i], tables[i], sql, fixed = TRUE)
  }
  sql <- gsub("fk_diabetes_source_row", "fk_diabetes_source_row_next", sql, fixed = TRUE)
  statements <- trimws(strsplit(sql, ";", fixed = TRUE)[[1L]])
  for (statement in statements[nzchar(statements)]) dbExecute(con, statement)
}

promote_tables <- function(con, rows) {
  live <- project_tables()
  staged <- project_tables("_next")
  backups <- project_tables("_v1_backup")
  if (!all(vapply(live, function(x) dbExistsTable(con, x), logical(1))) ||
      any(vapply(backups, function(x) dbExistsTable(con, x), logical(1)))) {
    stop("Both live tables must exist and both backup names must be unused.")
  }
  dependent <- dbGetQuery(con, paste(
    "SELECT TABLE_SCHEMA, TABLE_NAME FROM information_schema.KEY_COLUMN_USAGE",
    "WHERE REFERENCED_TABLE_SCHEMA = DATABASE()",
    "AND REFERENCED_TABLE_NAME IN ('diabetes_merged_all', 'diabetes_analysis_ready')",
    "AND NOT (TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'diabetes_analysis_ready')"
  ))
  if (nrow(dependent)) stop("Other tables reference the live tables. Review before replacing.")
  check_schema(con, staged)
  for (i in seq_along(staged)) print(same_counts(con, staged[i], rows[[i]]))
  # Move the old child first; MySQL updates FK references when the parent moves.
  pairs <- c(paste(rev(live), "TO", rev(backups)), paste(staged, "TO", live))
  dbExecute(con, paste("RENAME TABLE", paste(pairs, collapse = ", ")))
  for (i in seq_along(live)) print(same_counts(con, live[i], rows[[i]]))
}

analyze_data <- function(con) {
  rows <- read_project_data(con)
  stopifnot(nrow(rows) > 0L)
  rows$age_group <- factor(rows$age_group, levels = 1:13)
  print(lapply(split(rows, rows$source), function(part) {
    t.test(bmi ~ diabetes, data = part)
  }))
  # Train/test split is decided by the team later; this example fits on all rows
  # per source and reports how many times diabetes likelihood changes per 1 BMI, adjusted for age group.
  for (src in unique(rows$source)) {
    part <- rows[rows$source == src, ]
    part$age_group <- droplevels(part$age_group)
    fit <- glm(diabetes ~ age_group + bmi, data = part, family = binomial())
    est <- coef(summary(fit))["bmi", ]
    ci <- exp(est[["Estimate"]] + c(-1, 1) * 1.96 * est[["Std. Error"]])
    cat(sprintf("\n%s: diabetes likelihood multiplier per 1 kg/m^2 BMI = %.3f (95%% CI %.3f-%.3f), n = %d\n",
                src, exp(est[["Estimate"]]), ci[1], ci[2], nrow(part)))
  }
}

main <- function() {
  mode <- commandArgs(trailingOnly = TRUE)
  if (length(mode) != 1L || !mode %in% c("load", "stage", "promote", "analyze")) {
    stop("Usage: Rscript legacy/mysql_workflow.R load|stage|promote|analyze")
  }
  con <- connect_project()
  on.exit(dbDisconnect(con))
  if (mode == "analyze") return(invisible(analyze_data(con)))

  # Serialize these project writers within the configured database.
  db <- Sys.getenv("DB_NAME")
  lock <- dbGetQuery(con, "SELECT GET_LOCK(CONCAT('diabetes:', ?), 10) AS acquired",
                     params = list(db))
  if (!isTRUE(as.numeric(lock$acquired) == 1)) stop("Could not acquire project write lock.")
  message("Target database: ", db, " | mode: ", mode)
  rows <- read_load_files()
  if (mode == "promote") return(invisible(promote_tables(con, rows)))
  if (mode == "stage") stage_tables(con)
  load_data(con, rows, project_tables(if (mode == "stage") "_next" else ""))
}

if (sys.nframe() == 0L) main()

