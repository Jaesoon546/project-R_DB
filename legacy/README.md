# 여덟 항목 전처리와 MySQL 운영 가이드

> 이 문서는 기존 18열 병합본과 운영 테이블 교체용이다. 현재 분석에는 쓰지 않으며, 기존 DB 테이블 관리를 위해 보존한다. `R/preprocessing.R`은 새 분석본 생성(`R/prepare_ready.R`)에서도 쓰므로 `R/` 폴더에 그대로 둔다. 새 분석 테이블 네 개는 [출처별 분석본 가이드](../docs/ready_workflow.md)를 따른다.

분석 목적에 필요한 **나이, 성별, BMI, 당뇨 분류, 고혈압, 혈당, 뇌졸중, 가족력**을 병합본에 보존한다. 원본 관측치를 같은 열 구조로 변환하고 R의 `rbind()`로 쌓는다. `source`와 `source_row`로 원본을 추적한다.

## 원본 변수와 병합 기준

| 항목 | 병합 열 | BRFSS 2015 | DiaBD | Pima |
|---|---|---|---|---|
| 나이 | `age_group`, `age_years` | 원본 연령대 코드 | 실제 나이와 변환 연령대 | 실제 나이와 변환 연령대 |
| 성별 | `sex` | `Sex` 0/1 → Female/Male | `gender` | 여성 코호트 → Female |
| BMI | `bmi` | 원본 BMI | 키·체중·BMI 점검 | 0을 결측 처리 |
| 당뇨 분류 | `diabetes_class`, `diabetes`, `source_diabetes_status` | 0 음성, 1 전당뇨, 2 당뇨 | No/Yes | 원본 0/1 |
| 고혈압 | `hypertension` | 설문 `HighBP` | `hypertensive` | 결측 |
| 혈당 | `glucose`, `glucose_measure` | 결측 | 기록 혈당 | OGTT 혈당 |
| 뇌졸중 | `stroke` | 설문 `Stroke` | `stroke` | 결측 |
| 가족력 | `family_diabetes`, `family_hypertension`, `diabetes_pedigree` | 결측 | 당뇨·고혈압 가족력 | 연속형 혈통 점수 |

- 연령대는 1=18–24세, 2=25–29세, 이후 5세 구간, 13=80세 이상이다. BRFSS의 실제 나이는 결측으로 보존한다.
- `diabetes_class`는 `negative`, `prediabetes`, `diabetes`이다. 이진 `diabetes`에서는 전당뇨가 결측이다. DiaBD와 Pima는 원본이 이진 분류이며, 라벨의 판정 방식은 출처마다 다르다.
- DiaBD BMI의 잠정 검토 기준은 키 1–2.5m 범위 밖, 체중 25kg 미만, BMI 10–80 범위 밖, 또는 기록 BMI와 체중/키² 차이가 max(1, 계산 BMI의 5%)를 넘는 경우다. 해당 6행의 병합 BMI를 결측으로 둔다. 기록 혈당 0 한 건도 결측 처리한다.
- Pima는 혈당·이완기 혈압·피부두께·인슐린·BMI의 0을 결측 처리한다. 임신 횟수 0은 유효하다. BRFSS의 전체 열이 같은 응답 패턴 23,899행은 보존한다.
- 원본 미제공 값은 CSV의 빈칸, MySQL의 NULL이다. DiaBD와 Pima의 혈당은 원래 수치와 측정 구분을 보존한다. 단위·채혈 조건이 확인되기 전에는 출처를 섞어 혈당을 비교하지 않는다. Pima 이완기 혈압은 `diastolic_bp`에 보존하며, 고혈압 진단 여부로 변환하지 않는다. DiaBD의 수축기·이완기 혈압도 보존한다. Pima 혈통 점수는 가족력 유무와 다른 열이다.

## R 생성과 검증

서버의 저장소 루트에서 기본 R로 실행한다.

```bash
Rscript R/preprocessing.R
```

| 생성 파일 | 확인 기준 |
|---|---|
| `data/processed/merged_all.csv` | 259,736행 × 18열. 전당뇨·BMI 검토 행을 보존 |
| `data/processed/merged_analysis_ready.csv` | 255,088행 × 18열. 연령대·성별·BMI·이진 라벨이 모두 있는 행. 다른 열은 결측 허용 |
| `data/processed/audit/` | 정제본, 검토 플래그, 결측·라벨 요약, 출처별 관측값 수 `coverage.csv` |

| 출처 | 전체 | 이진 분석 | 분석본 제외 | 이진 음성 / 양성 |
|---|---:|---:|---|---:|
| BRFSS | 253,680 | 249,049 | 전당뇨 4,631 | 213,703 / 35,346 |
| DiaBD | 5,288 | 5,282 | BMI 검토 6 | 4,940 / 342 |
| Pima | 768 | 757 | BMI 0인 11 | 491 / 266 |

## 운영 DB의 기존 테이블 교체

서버 관리자 또는 적재 담당자가 저장소 루트에서 실행한다. 먼저 최신 코드를 가져와 위 R 전처리를 실행하고, `DB_NAME=diabetes_db`와 적재용 계정을 개인 `~/.Renviron`에 설정한다. 접속 정보는 저장소에 넣지 않는다. R에서 DBI와 RMariaDB가 필요하다. 교체 모드는 테이블을 만들고 이름을 바꾸므로 해당 DDL 권한이 있는 계정을 사용한다.

```bash
Rscript legacy/mysql_workflow.R stage
```

`stage`는 기존 운영 테이블과 별개의 `diabetes_merged_all_next`, `diabetes_analysis_ready_next`를 만들고 한 트랜잭션으로 적재한다. 출력의 출처·클래스별 행 수를 위 표와 대조한다. 기존 스테이징 테이블에 데이터가 있으면 적재가 중단된다. 같은 CSV로 이미 적재를 마쳤다면 아래 교체 단계로 진행한다.

```bash
Rscript legacy/mysql_workflow.R promote
```

`promote`는 스테이징 테이블 스키마와 출처·분류별 행 수를 확인하고 한 번의 `RENAME TABLE`로 교체한다. 기존 운영 테이블은 `_v1_backup` 이름으로 남는다. 백업 이름이 이미 쓰이거나 기존 운영 테이블에 알려진 두 테이블 관계 외의 외래 키 의존이 있으면 중단한다. 교체 전에 해당 테이블을 참조하는 다른 분석 작업과 뷰를 점검하고, 교체 직후 팀원 계정의 조회 권한 및 결과를 확인한다.

```sql
SELECT source, diabetes_class, COUNT(*) AS n, COUNT(glucose) AS glucose_n
FROM diabetes_analysis_ready
GROUP BY source, diabetes_class
ORDER BY source, diabetes_class;
```

조회 과정에서 복구가 필요한 문제가 확인되면 백업을 보존한 상태에서 관리자에게 전달한다. 복구가 필요한 경우 새 테이블을 `_next`로 돌리고 백업을 운영 이름으로 복원한다. 아래는 `_next` 이름이 비어 있고 백업 두 테이블이 있는 경우에만 실행한다.

```sql
RENAME TABLE diabetes_analysis_ready TO diabetes_analysis_ready_next,
             diabetes_merged_all TO diabetes_merged_all_next,
             diabetes_merged_all_v1_backup TO diabetes_merged_all,
             diabetes_analysis_ready_v1_backup TO diabetes_analysis_ready;
```

새 DB에 처음 적재하는 경우에는 관리자 권한으로 `legacy/diabetes_integration.sql`을 실행하고, 대상 테이블이 빈 상태에서 `Rscript legacy/mysql_workflow.R load`를 실행한다.

## 팀원 조회와 분석

[WSL과 RStudio Server 접속 가이드](../docs/server_workspace.md)를 따라 팀원 조회 계정으로 접속한다.

```r
source("legacy/mysql_workflow.R")
con <- connect_project()
all_binary <- read_project_data(con)
diabd <- read_project_data(con, cohort = "mendeley")
DBI::dbDisconnect(con)
```

세 출처 공통 비교는 연령대·성별·BMI를 사용한다. 고혈압·뇌졸중은 BRFSS와 DiaBD, 혈당은 DiaBD와 Pima의 출처 내부에서 분석한다. 당뇨 가족력과 혈통 점수는 별도로 해석한다. 8개 항목을 함께 분석하는 질문은 DiaBD 자료에서 확인할 수 있다. 당뇨 분류는 결과변수이며 혈당을 설명변수로 채택할 때는 라벨 정의와 측정 시점을 확인한다. 이 18열 병합본에는 분할 열이 없다. 현재 프로젝트의 70:30 분할과 평가 절차는 [분석 가이드](../docs/data_analysis.md#5-데이터-분석과-모델링-설계)에 있다.

`Rscript legacy/mysql_workflow.R analyze`는 기존 결과와 비교할 수 있도록 출처별 BMI Welch 검정과 연령대를 감안했을 때 BMI가 1 오르면 당뇨 가능성이 몇 배가 되는지를 제공한다. 예측 성능 검증과 공변량 선택은 후속 분석 범위다.

## RStudio에서 기존 병합본 전처리

**서버 RStudio의 R 콘솔**에서 실행합니다. 이 단계에는 DB 계정이나 추가 R 패키지가 필요 없습니다.

```r
setwd("~/work/project-R_DB")
list.files("data/raw")
prep <- new.env()
source("R/preprocessing.R", local = prep)
prep$main()

ready_csv <- read.csv("data/processed/merged_analysis_ready.csv")
with(ready_csv, table(source, diabetes))
```

원본 3종은 `data/raw/`에 있고, 생성 파일은 개인 폴더의 `data/processed/`에 저장됩니다. `R/preprocessing.R`의 규칙을 바꿔 실습하면 생성 파일에 반영됩니다. `audit/`에서 출처별 정제본, 열별 결측 수, Mendeley 검토 플래그를 확인할 수 있습니다.

| 검증 항목 | 기존 기준 결과 |
|---|---:|
| 전체 병합본 `merged_all.csv` | 259,736행 × 18열 |
| 이진 분석본 `merged_analysis_ready.csv` | 255,088행 × 18열 |
| 제외 | BRFSS 전당뇨 4,631 · Mendeley BMI 6 · Pima BMI 0인 11 |
| 학습/평가 분할 | 기존 18열 파일에는 `split` 열이 없음 |

전처리를 완료했다면 재실행 전에 생성 파일과 행 수를 확인합니다. 아래는 **RStudio 콘솔**에서 실행합니다.

```r
setwd("~/work/project-R_DB")
paths <- file.path("data/processed", c("merged_all.csv", "merged_analysis_ready.csv"))
stopifnot(all(file.exists(paths)))
sapply(setNames(paths, basename(paths)), function(path) dim(read.csv(path)))
```

결과가 전체 259,736행과 이진 분석 255,088행이고 두 파일 모두 18열이면 [공용 DB 조회](#rstudio에서-기존-병합본-조회)로 진행합니다. 이전 5열 테이블을 사용 중이거나 공용 DB에 통합본이 아직 없다면 [관리자 적재·교체](#운영-db의-기존-테이블-교체)를 확인합니다.

## RStudio에서 기존 병합본 조회

서버의 **개인** `~/.Renviron`에 다음 키를 추가하거나 기존 값을 편집합니다. 기존 파일에 설정이 있으면 보존합니다. 파일 권한은 서버 셸에서 `chmod 600 ~/.Renviron`으로 설정할 수 있습니다. 조회할 DB명과 MySQL 조회 계정은 서버에서 발급받은 값을 사용합니다.

```dotenv
DB_HOST=127.0.0.1
DB_PORT=3306
DB_NAME=
DB_USER=
DB_PASSWORD=
```

RStudio 세션을 다시 시작한 뒤 아래를 실행합니다. 서버에 DBI와 RMariaDB가 설치되어 있지 않으면 R 콘솔에서 `install.packages(c("DBI", "RMariaDB"))`로 설치합니다.

```r
setwd("~/work/project-R_DB")
source("legacy/mysql_workflow.R")
con <- connect_project()

ready_db <- read_project_data(con)
pima_db <- read_project_data(con, cohort = "pima")
all_db <- read_project_data(con, dataset = "all")
DBI::dbDisconnect(con)

with(ready_db, table(source, diabetes))
nrow(all_db)
```

`ready_db`는 검정 및 모델링용 결과이며, 출처에서 제공하지 않는 항목은 결측으로 남습니다. `all_db`는 전당뇨·BMI 결측 행과 원본 라벨을 포함한 감사용 결과입니다. 기존 기준 데이터가 적재되어 있으면 두 결과의 행 수는 각각 255,088과 259,736입니다. `pima_db`처럼 출처를 지정하면 DB에서 필터링합니다. 동일 버전의 개인 전처리 결과와 DB 결과는 `source`와 `source_row`로 대조할 수 있습니다.

예시로 서버 DB에서 가져온 Pima 데이터로 BMI 평균 차이를 확인합니다.

```r
t.test(bmi ~ diabetes, data = pima_db)
```

## 참고 문헌과 적용 범위

| 자료 | 사용한 근거 및 적용 |
|---|---|
| [Fortier 외, Maelstrom (2017)](https://doi.org/10.1093/ije/dyw075) | 통합 방법론. 목표 변수 정의 → 출처별 매핑 가능성 검토 → 변환 → 품질 확인. 출처·원본 순번을 보존하고 세 코호트의 행을 이어 붙임 |
| [Prama 외, DiaBD (2025)](https://doi.org/10.1016/j.dib.2025.111746) · [배포본 설명](https://doi.org/10.17632/m8cgwxs9s6.1) | 임상 변수와 원본 라벨을 해석하는 근거. 위 BMI 이상값 범위는 팀 기준 |
| [BRFSS 분석 예시](https://pmc.ncbi.nlm.nih.gov/articles/PMC12407459/) · [CDC 2015 코드북](https://www.cdc.gov/brfss/annual_data/2015/pdf/codebook15_llcp.pdf) · [배포본 데이터 사전](https://gedeck.github.io/DS-6030/datasets/diabetes.html) | 분석 논문은 후보 변수 선정에, 코드북과 배포본 사전은 연령 구간 및 결과변수 매핑에 사용 |
| [Smith 외, ADAP (1988)](https://www.astro.uvic.ca/~karun/UVic_ACML/Smith1988.pdf) · [CRAN mlbench](https://search.r-project.org/CRAN/refmans/mlbench/help/PimaIndiansDiabetes.html) | ADAP은 Pima 연구 배경과 민감도·특이도 참고. 측정값 0→NA의 직접 근거는 mlbench의 PimaIndiansDiabetes2 |
| [ML Pipeline 논문 예시](https://www.mdpi.com/1999-5903/17/11/513) · [전처리 누수 방지](https://scikit-learn.org/stable/common_pitfalls.html) | 데이터에서 추정하는 대치값·스케일링 등은 훈련 데이터에서만 적합. 현재 분석본은 공통 변수 완전 사례를 사용하며 표본 재조정을 적용하지 않음 |
| [Few-Shot Transfer Learning](https://pmc.ncbi.nlm.nih.gov/articles/PMC12843261/) | 모집단 간 이전 평가 설계 참고. 후속 분석에서 출처 전체를 평가용으로 남기는 실험에 활용 |
| [Saito·Rehmsmeier, Precision–Recall (2015)](https://doi.org/10.1371/journal.pone.0118432) | 불균형 평가 근거. 후속 모델 비교표에 출처별 양성률과 Average Precision을 함께 기록 |
| [Collins 외, TRIPOD+AI (2024)](https://doi.org/10.1136/bmj-2023-078378) | 결측 수, 제외 근거, 분할과 평가 절차를 문서화하는 보고 기준 |
