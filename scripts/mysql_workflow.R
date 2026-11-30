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

load_data <- function(con) {
  root <- "data/processed"
  all <- read.csv(file.path(root, "merged_all.csv"), na.strings = c("", "NA"))
  ready <- read.csv(file.path(root, "merged_analysis_ready.csv"), na.strings = c("", "NA"))
  common <- c("source", "source_row", "age_group", "bmi")
  stopifnot(
    identical(names(all), c(common, "source_diabetes_status", "diabetes")),
    identical(names(ready), c(common, "diabetes")),
    nrow(all) == 259736L, nrow(ready) == 255088L,
    !anyNA(ready),
    all(all$age_group %in% 1:13), all(ready$age_group %in% 1:13),
    all(ready$diabetes %in% 0:1)
  )
  expected <- all[complete.cases(all[, c("age_group", "bmi", "diabetes")]),
                  c(common, "diabetes")]
  stopifnot(identical(unname(as.list(expected)),
                     unname(as.list(ready[, names(expected)]))))

  append <- function(table, rows) {
    for (start in seq.int(1L, nrow(rows), by = 2000L)) {
      end <- min(start + 1999L, nrow(rows))
      stopifnot(dbAppendTable(con, table, rows[start:end, ]) == end - start + 1L)
    }
  }
  dbWithTransaction(con, {
    before <- dbGetQuery(con, paste(
      "SELECT (SELECT COUNT(*) FROM diabetes_merged_all) AS merged,",
      "(SELECT COUNT(*) FROM diabetes_analysis_ready) AS ready"
    ))
    if (before$merged != 0 || before$ready != 0) {
      stop("Tables already contain data. First-load workflow stopped.")
    }
    append("diabetes_merged_all", all)
    append("diabetes_analysis_ready", ready)
    after <- dbGetQuery(con, paste(
      "SELECT (SELECT COUNT(*) FROM diabetes_merged_all) AS merged,",
      "(SELECT COUNT(*) FROM diabetes_analysis_ready) AS ready"
    ))
    stopifnot(after$merged == nrow(all), after$ready == nrow(ready))
  })
  print(dbGetQuery(con, paste(
    "SELECT source, diabetes, COUNT(*) AS n FROM diabetes_analysis_ready",
    "GROUP BY source, diabetes ORDER BY source, diabetes"
  )))
}

analyze_data <- function(con) {
  rows <- dbGetQuery(con, paste(
    "SELECT source, age_group, bmi, diabetes",
    "FROM diabetes_analysis_ready ORDER BY source, source_row"
  ))
  stopifnot(nrow(rows) > 0L)
  rows$age_group <- factor(rows$age_group, levels = 1:13)
  print(lapply(split(rows, rows$source), function(part) {
    t.test(bmi ~ diabetes, data = part)
  }))
  # Train/test split is decided by the team later; this example fits on all rows
  # per source and reports the BMI odds ratio adjusted for age group.
  for (src in unique(rows$source)) {
    part <- rows[rows$source == src, ]
    part$age_group <- droplevels(part$age_group)
    fit <- glm(diabetes ~ age_group + bmi, data = part, family = binomial())
    est <- coef(summary(fit))["bmi", ]
    ci <- exp(est[["Estimate"]] + c(-1, 1) * 1.96 * est[["Std. Error"]])
    cat(sprintf("\n%s: BMI odds ratio per 1 kg/m^2 = %.3f (95%% CI %.3f-%.3f), n = %d\n",
                src, exp(est[["Estimate"]]), ci[1], ci[2], nrow(part)))
  }
}

main <- function() {
  mode <- commandArgs(trailingOnly = TRUE)
  if (length(mode) != 1L || !mode %in% c("load", "analyze")) {
    stop("Usage: Rscript scripts/mysql_workflow.R load|analyze")
  }
  con <- connect_project()
  on.exit(dbDisconnect(con))
  if (mode == "load") load_data(con) else analyze_data(con)
}

main()
