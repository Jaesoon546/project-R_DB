# 통계 분석 공통 도구 (v2 리뷰 반영본에서 사용. 현재 통계 최종본 analysis_*.R은 자체 함수를 쓰며
# 이 파일을 불러오지 않는다. 검정 요약 함수 모음으로 보관)
# tests/testthat/test-stats_utils.R에서 손 계산 값과 대조한다.
# dplyr, tidyr를 사용한다.

# 팀 공통 색: 당뇨·해당(1) = 빨강 계열, 비당뇨·미해당(0) = 회청색
COL_POS <- "#C0392B"
COL_NEG <- "#8C9BB5"

# 데이터 위치: 기본은 공용 DB, 개인 CSV는 READY_FROM=csv (Rscript main.R 실행 후)
ready_source <- function() Sys.getenv("READY_FROM", "db")

# 그림 저장 (폴더 자동 생성, 흰 배경). 다른 분석·모델링 그림과 같은 results/plots/에 저장한다.
# 참고: analysis_descriptive.R, modeling_common.R에도 같은 이름의 save_plot()이 있지만
#       main.R은 파일마다 따로 환경에서 실행하므로 서로 덮어쓰지 않는다.
save_plot <- function(plot, file, width = 9, height = 5.5, dir = file.path("results", "plots")) {
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  ggplot2::ggsave(file.path(dir, file), plot, width = width, height = height, dpi = 180, bg = "white")
  invisible(file.path(dir, file))
}
save_table <- function(x, file, dir = file.path("results", "tables")) {
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  utils::write.csv(x, file.path(dir, file), row.names = FALSE, fileEncoding = "UTF-8")
  invisible(file.path(dir, file))
}

# Wilson 95% 신뢰구간 (% 단위). x: 당뇨 수, n: 전체 수
# Wald(p ± 1.96·se)와 달리 n이 작거나 비율이 0·100%에 가까워도 0~100 안에 머문다.
wilson_ci <- function(x, n, z = 1.96) {
  stopifnot(length(x) == length(n), all(n > 0), all(x >= 0 & x <= n))
  p <- x / n
  center <- (p + z^2 / (2 * n)) / (1 + z^2 / n)
  half   <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / (1 + z^2 / n)
  # pmax/pmin은 부동소수점 오차(예: 100.0000000001)만 막는다. 수학적으로는 항상 0~100 안이다
  cbind(low = pmax(0, (center - half) * 100), high = pmin(100, (center + half) * 100))
}

# 집단별 n, 당뇨 수, 당뇨 비율(%), Wilson 95% CI. group_var는 따옴표 없이 넣는다.
rate_table <- function(data, group_var) {
  data |>
    dplyr::group_by({{ group_var }}) |>
    dplyr::summarise(n = dplyr::n(), 당뇨수 = sum(diabetes == 1), .groups = "drop") |>
    dplyr::mutate(당뇨비율 = 당뇨수 / n * 100,
                  ci_low  = wilson_ci(당뇨수, n)[, "low"],
                  ci_high = wilson_ci(당뇨수, n)[, "high"])
}

# 당뇨 여부별 수치 변수 요약. 순서형 코드(gen_hlth 등)는 평균보다 중앙값·Q1·Q3로 해석한다.
summarise_by_dm <- function(data, vars) {
  data |>
    dplyr::select(diabetes, dplyr::all_of(vars)) |>
    dplyr::mutate(dplyr::across(dplyr::all_of(vars), as.numeric)) |>
    tidyr::pivot_longer(-diabetes, names_to = "변수", values_to = "값") |>
    dplyr::group_by(diabetes, 변수) |>
    dplyr::summarise(
      n = sum(!is.na(값)), 결측수 = sum(is.na(값)),
      평균 = round(mean(값, na.rm = TRUE), 2), 표준편차 = round(sd(값, na.rm = TRUE), 2),
      중앙값 = round(median(값, na.rm = TRUE), 2),
      Q1 = round(quantile(값, 0.25, na.rm = TRUE), 2), Q3 = round(quantile(값, 0.75, na.rm = TRUE), 2),
      IQR = round(IQR(값, na.rm = TRUE), 2),
      최소값 = round(min(값, na.rm = TRUE), 2), 최대값 = round(max(값, na.rm = TRUE), 2),
      영일_비율_pct = round(mean(값 == 0, na.rm = TRUE) * 100, 1),
      .groups = "drop")
}

# 표준화 평균차(SMD) = (당뇨군 평균 − 비당뇨군 평균) / 두 집단 표준편차의 제곱평균
# 단위가 다른 변수끼리 차이 크기를 비교한다. 0.2 작음 · 0.5 중간 · 0.8 큼
smd <- function(x, y) {
  x1 <- x[y == 1]; x0 <- x[y == 0]
  (mean(x1, na.rm = TRUE) - mean(x0, na.rm = TRUE)) /
    sqrt((var(x1, na.rm = TRUE) + var(x0, na.rm = TRUE)) / 2)
}

# 상대위험(RR)과 로그 기반 95% CI. 2×2에서 a/n1 = 해당 집단 당뇨 비율, c/n0 = 미해당 집단 당뇨 비율
relative_risk <- function(a, n1, c, n0) {
  rr <- (a / n1) / (c / n0)
  se <- sqrt(1 / a - 1 / n1 + 1 / c - 1 / n0)
  data.frame(RR = rr, RR_low = exp(log(rr) - 1.96 * se), RR_high = exp(log(rr) + 1.96 * se))
}

# 윌콕슨 순위합 효과크기
#   r      : |z| / √N, 동점(tie) 보정한 U의 표준편차 사용 (방향 없음)
#   r_rb   : 순위이연 상관 2U/(n0·n1) − 1, +면 당뇨군이 높고 −면 낮음 (−1~1)
#   g1 = 당뇨군 값, g0 = 비당뇨군 값. U는 wilcox.test(g1, g0)의 W와 같다.
rank_effect_sizes <- function(g1, g0) {
  n1 <- as.numeric(length(g1)); n0 <- as.numeric(length(g0)); N <- n0 + n1
  r_all <- rank(c(g1, g0))
  U <- sum(r_all[seq_len(n1)]) - n1 * (n1 + 1) / 2
  ties <- as.numeric(table(c(g0, g1)))
  sd_U <- sqrt(n0 * n1 / 12 * ((N + 1) - sum(ties^3 - ties) / (N * (N - 1))))
  z <- (U - n0 * n1 / 2) / sd_U
  c(U = U, r = abs(z) / sqrt(N), r_rb = 2 * U / (n0 * n1) - 1)
}

effect_label <- function(r) {
  ifelse(r >= 0.5, "큼", ifelse(r >= 0.3, "중간", ifelse(r >= 0.1, "작음", "미미함")))
}

# p값 표기: 0.001 미만은 "< 0.001"
fmt_p <- function(p) ifelse(is.na(p), "-", ifelse(p < 0.001, "< 0.001", as.character(round(p, 4))))

# Cramér's V (교차표 연관성 효과크기)
cramers_v <- function(tab) {
  stopifnot(length(dim(tab)) == 2L, all(dim(tab) >= 2L))
  chi <- suppressWarnings(stats::chisq.test(tab, correct = FALSE)$statistic)
  unname(sqrt(chi / (sum(tab) * (min(dim(tab)) - 1))))
}
