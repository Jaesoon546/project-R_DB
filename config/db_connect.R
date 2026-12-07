# 공용 MySQL 연결과 분석본 불러오기
# 사용 (저장소 루트에서):
#   source("config/db_connect.R")
#   brfss <- read_ready("brfss_ready")                  # 공용 DB에서
#   brfss <- read_ready("brfss_ready", from = "csv")    # 개인 CSV(data/processed/ready)에서
#   parts <- split_ready(brfss)                          # parts$train, parts$test
# 접속 정보는 개인 ~/.Renviron 에서 읽는다 (.Renviron.example 참고). 코드에 비밀번호를 쓰지 않는다.

READY_TABLES <- c("brfss_ready", "mendeley_ready", "pima_ready", "common_ready")

connect_db <- function() {
  for (pkg in c("DBI", "RMariaDB")) {
    if (!requireNamespace(pkg, quietly = TRUE)) {
      stop("패키지가 없습니다: ", pkg, ". source(\"install_packages.R\")를 먼저 실행하세요.")
    }
  }
  user <- Sys.getenv("DB_USER")
  if (!nzchar(user)) stop("~/.Renviron 에 DB_USER, DB_PASSWORD를 설정하고 R 세션을 재시작하세요.")
  port <- suppressWarnings(as.integer(Sys.getenv("DB_PORT", "3306")))
  if (is.na(port) || port < 1L || port > 65535L) stop("DB_PORT 값이 올바르지 않습니다.")
  DBI::dbConnect(RMariaDB::MariaDB(),
                 host = Sys.getenv("DB_HOST", "127.0.0.1"), port = port,
                 dbname = Sys.getenv("DB_NAME", "diabetes_db"),
                 username = user, password = Sys.getenv("DB_PASSWORD"),
                 load_data_local_infile = FALSE)
}

# from을 생략하면 환경변수 READY_FROM(기본 "db")을 따른다. 예: READY_FROM=csv Rscript R/analysis_correlation.R
read_ready <- function(table = "brfss_ready", from = Sys.getenv("READY_FROM", "db"),
                       csv_dir = file.path("data", "processed", "ready")) {
  table <- match.arg(table, READY_TABLES)
  from <- match.arg(from, c("db", "csv"))
  if (from == "csv") {
    path <- file.path(csv_dir, paste0(table, ".csv"))
    if (!file.exists(path)) stop("CSV가 없습니다: ", path, ". Rscript R/prepare_ready.R를 먼저 실행하세요.")
    return(read.csv(path, na.strings = "NA", fileEncoding = "UTF-8"))
  }
  con <- connect_db()
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  DBI::dbReadTable(con, table)
}

# 고정 split 열로 train/test를 나누고, 모델 입력에서 빼야 할 열(split, is_duplicate, source)을 제거한다.
split_ready <- function(data) {
  stopifnot("split" %in% names(data), all(data$split %in% c("train", "test")))
  keep <- setdiff(names(data), c("split", "is_duplicate", "source"))
  list(train = data[data$split == "train", keep, drop = FALSE],
       test  = data[data$split == "test",  keep, drop = FALSE])
}
