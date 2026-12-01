# 당뇨병 데이터 분석 프로젝트 (2차 팀 프로젝트)

공개 당뇨 데이터 3종을 전처리해 공용 MySQL에 저장하고, R로 통계 검정과 모델링을 진행한다. BRFSS 2015가 주 분석 자료이고, DiaBD(Mendeley)와 Pima는 보조 자료다. 출처마다 변수와 측정 정의가 달라 하나로 합치지 않고 출처별 분석본을 만든다. 학습·평가는 각 분석본의 고정 `split` 열(시드 42, 약 70:30 층화)을 쓴다.

| 분석본 (CSV·MySQL 테이블) | 행 × 열 | 양성률 | 용도 |
|---|---:|---:|---|
| `brfss_ready` | 249,049 × 24 | 14.19% | 주 분석. 설문 설명변수 21개 |
| `mendeley_ready` | 5,288 × 16 | 6.47% | 보조 분석. 혈당·혈압 등 임상 수치 |
| `pima_ready` | 768 × 10 | 34.90% | 보조 분석. 여성 코호트 측정값 |
| `common_ready` | 255,105 × 6 | 14.09% | 연령대·성별·BMI 출처별 비교 |

![파일별 학습·평가 건수와 당뇨 양성률, 변수별 결측률](docs/figures/ready_preprocessing.png)

## 역할별 시작하기

**팀원 (통계·모델 담당)** — 서버 RStudio에서 공용 DB를 읽는다.

1. [서버 접속](docs/server_workspace.md#팀원-빠른-시작)에서 터널을 열고 RStudio에 로그인한다.
2. [개인 DB 설정](docs/server_workspace.md#2-개인-db-설정)으로 `~/.Renviron`을 채운다.
3. 패키지가 없으면 `source("install_packages.R")`를 실행한다.
4. 통계 담당은 `R/analysis.R`, 모델 담당은 `R/modeling.R`에서 작업한다. 두 파일 모두 데이터를 불러오는 부분까지 준비되어 있다.

```r
setwd("~/work/project-R_DB")
source("config/db_connect.R")
brfss <- read_ready("brfss_ready")     # 249,049행 × 24열
parts <- split_ready(brfss)            # parts$train 174,334행, parts$test 74,715행
```

**DB 담당** — 전처리를 재현하고 공용 DB에 적재한다.

```bash
Rscript main.R                              # 원본 → data/processed/ready/ 분석본 4개 + 그림
Rscript scripts/load_ready_mysql.R          # 최초 적재 (빈 테이블일 때만)
Rscript scripts/load_ready_mysql.R --check  # 적재 상태 검증
```

HeidiSQL에서는 적재에 사용한 `DB_NAME`과 같은 스키마를 선택한 뒤 `sql/check_ready.sql`을 실행한다. 첫 결과의 `active_schema`와 네 테이블의 집계를 확인한다. 자세한 절차는 [전처리와 DB 적재](docs/ready_workflow.md)에 있다.

## 폴더 구조

```
project-R_DB/
├── main.R                    전처리 전체 실행 (prepare_ready → plot_ready)
├── install_packages.R        필요한 R 패키지 설치
├── .Renviron.example         DB 접속 설정 예시 (값은 개인 ~/.Renviron에만)
├── config/db_connect.R       DB 연결, read_ready(), split_ready()
├── R/
│   ├── preprocessing.R       출처별 정제 함수 (prepare_ready가 사용)
│   ├── prepare_ready.R       분석본 4개·변수 설명서·전처리 보고서 생성
│   ├── plot_ready.R          전처리 결과 그림
│   ├── analysis.R            통계 분석 (통계 담당)
│   └── modeling.R            모델링 (모델 담당)
├── scripts/load_ready_mysql.R  분석본 4개 MySQL 적재·검증
├── sql/check_ready.sql       적재 건수 확인 쿼리
├── data/raw/                 원본 CSV 3개 (수정하지 않음)
├── data/processed/           생성 파일 (Git 제외)
├── results/                  분석 결과 표·그림 (Git 제외)
├── docs/                     가이드·변수 설명서·보고서·회의록
└── legacy/                   기존 18열 병합본 (현재 분석에는 사용하지 않음)
```

## 문서

| 문서 | 내용 |
|---|---|
| [전처리와 DB 적재](docs/ready_workflow.md) | 전처리 규칙과 이유, 서버 실행, 적재·검증, 팀원 조회 |
| [분석 가이드](docs/data_analysis.md) | 원본 3종 프로파일, 주·보조 분석 범위, 평가 기준 |
| [변수 설명서](docs/codebook.md) | 변수별 설명·단위·코드·결측 |
| [전처리 보고서](docs/preprocessing_report.md) | 전후 행 수, 이상값·중복 처리, 분할별 타깃 비율 |
| [서버 접속](docs/server_workspace.md) | WSL 터널, 서버 Git 클론, 개인 DB 설정, 오류 대응 |
| [회의록](docs/meeting_minutes.md) · [변경 이력](CHANGELOG.md) | 팀 결정과 진행 기록 |
| [기존 병합본 (legacy)](legacy/README.md) | 18열 병합본 전처리·적재·교체 (기존 DB 테이블 관리용) |

`docs/codebook.md`와 `docs/preprocessing_report.md`는 `R/prepare_ready.R`가 `data/processed/ready/`에 만든 파일을 복사한 것이다. 전처리 규칙을 바꾸면 다시 생성해 복사한다.
