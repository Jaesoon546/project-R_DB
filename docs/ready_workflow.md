# 출처별 분석본 전처리와 서버 사용

세 출처의 실제 측정 항목을 살려 통계검정과 모델링에 사용한다. BRFSS가 주 분석에 쓰이고, DiaBD와 Pima는 해당 출처에서 관측한 특성으로 보조 분석한다. 출처 간 동일 항목 비교에는 공통본을 사용한다.

## 전처리 규칙과 이유

| 범위 | 처리 | 이유와 검증 결과 |
|---|---|---|
| BRFSS 라벨 | 0을 음성, 2를 양성으로 변환. 전당뇨 1 제외 | 전당뇨를 두 집단 중 하나에 넣으면 이진 타깃 정의가 달라진다. 4,631행 제외 후 249,049행이다. |
| BRFSS 설명변수 | 21개 복원. 이진과 순서형 원래 정수 코드 유지 | 설문 변수를 출처 내부에서 분석할 수 있다. 연령·소득·교육·건강 코드의 의미는 [변수 설명서](codebook.md)에 있다. |
| BRFSS BMI 및 반복 패턴 | BMI 70 초과 572행을 유지. 설명변수 21개와 타깃이 일치하는 패턴의 모든 구성원 35,082행에 `is_duplicate=1` | 큰 BMI 수치만으로 오기록을 단정하거나, 같은 응답만 보고 같은 사람으로 판단하기 어렵다. 첫 행을 뺀 반복은 23,897행이다. 감사 표시는 모델 입력에서 제외한다. |
| DiaBD 혈당 | mmol/L로 기록. 2.0 미만인 혈당 26건만 NA 처리 | 원 논문 표 2에서 단위를 확인했다. 2.0 미만은 프로젝트 정제 기준이다. 기존 0값 1건과 추가 25건을 포함한다. |
| DiaBD BMI | 기존 키·체중·BMI 점검에서 걸린 6행의 BMI만 NA | 신장 1–2.5m 범위 밖, 체중 25kg 미만, BMI 10–80 범위 밖 또는 기록 BMI와 계산 BMI의 차이가 max(1, 계산 BMI의 5%)를 넘는 경우다. 원래 행과 다른 측정값은 보존했다. |
| Pima 측정값 | 혈당·이완기 혈압·피부두께·인슐린·BMI의 0을 NA | mlbench 보정 정의를 따랐다. 임신 횟수의 0과 혈통 점수는 유효한 원본값으로 보존한다. 결측 30% 이상인 인슐린은 열을 보존하고 모델 제외를 권장한다. |
| 공통본 | 연령대, 성별, BMI, 이진 라벨, 출처만 추출하고 `split` 추가 | BRFSS는 실제 나이를 제공하지 않아 동일한 연령대 코드가 비교 기준이다. BMI가 결측인 17행도 남겨, 사용하는 변수에 따라 제외 또는 훈련 기준 대치를 결정할 수 있다. |
| 감사 열과 결측 | 타깃의 다른 표현과 원본 행 식별값을 분석 CSV에서 제외. UTF-8 CSV에 `NA` 표기 | 라벨 복제 열이 모델 입력으로 유입되는 일을 막고, 미관측값을 관측값 0과 구분한다. MySQL에서는 `NULL`로 들어간다. |
| 층화 분할 | 시드 42, 출처 안에서 타깃별 약 70:30. BRFSS 동일 패턴은 함께 배정. 공통본은 출처별 분할을 재사용 | 학습과 평가의 양성 비율을 비슷하게 유지한다. 동일 원본 관측이 다른 파일의 반대쪽 분할에 나타나는 일을 막는다. |

DiaBD 논문은 해당 혈당을 임의 시점에 측정하고 결과 라벨이 No/Yes라고 설명한다. **그 혈당값이나 특정 임계값으로 라벨을 만들었다는 규칙은 확인되지 않았다.** 같은 혈당값이 라벨 생성에 사용됐다면 예측 변수로 넣을 때 타깃 누수가 발생한다. 혈당 없는 기준 모델을 먼저 적합하고, 라벨 정의와 예측 시점의 혈당 가용성을 확인한 뒤 포함 여부를 결정한다. [DiaBD 원 논문 표 1·2 및 §4.3](https://pmc.ncbi.nlm.nih.gov/articles/PMC12221696/)

통계검정에서 연령대·교육·소득·성별 코드는 분석에 맞게 범주로 해석한다. 모델링에서 결측 대치와 변환 기준은 train에서 추정한다. `split`, `is_duplicate` 및 비교용 `source`는 기본 모델의 설명변수에서 제외한다.

프로젝트의 주 분석·보조 분석 범위와 평가 기준은 [분석 가이드](data_analysis.md)에 정리했다.

## 로컬과 서버에서 재현

저장소 루트에서 기본 R로 실행한다. 원본 CSV 3개는 `data/raw/`에 있다.

```bash
Rscript R/prepare_ready.R
Rscript R/plot_ready.R
```

기존 18열 CSV와 값까지 대조하려면 첫 명령에 `data/processed/merged_all.csv` 경로를 인자로 붙인다. 그림 기본 경로는 `docs/figures/ready_preprocessing.png`다. 작업 사본을 유지하려면 `Rscript R/plot_ready.R data/processed/ready/ready_preprocessing.png`로 출력 위치를 지정할 수 있다.

## 서버에서 적재하고 RStudio에서 읽기

이 구간의 명령은 GCP 서버에 접속한 뒤 **서버의 저장소 루트**에서 실행한다. 기존 서버 사본을 사용하면 별도 ZIP 전송이 필요 없다. 서버 접속과 RStudio 터널은 [서버 가이드](server_workspace.md)를 참고한다.

```bash
cd ~/work/project-R_DB
git pull --ff-only
Rscript R/prepare_ready.R
```

아래 적재·검증은 DB 담당이 진행한다. 이미 적재된 테이블을 사용하는 팀원은 [RStudio 팀원 조회](#rstudio-팀원-조회)로 이동한다.

MySQL 적재는 개인 `~/.Renviron`의 `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`를 읽는다. 기본값은 `127.0.0.1:3306`, `diabetes_db`다. R에 DBI·RMariaDB가 필요하다.

- 최초 적재는 CREATE·SELECT·INSERT가 있는 계정으로 `Rscript scripts/load_ready_mysql.R`을 실행한다. 네 테이블의 삽입은 한 트랜잭션으로 진행하며 이미 행이 있는 테이블이 있으면 중단한다.
- 이미 적재했으면 `Rscript scripts/load_ready_mysql.R --check`을 실행한다. SELECT 권한으로 열 이름과 학습·평가별 타깃 건수를 CSV와 대조한다.
- 예전에 압축을 푼 CSV를 확인하려면 `Rscript scripts/load_ready_mysql.R ~/work/diabetes-ready-import/output --check`처럼 경로를 지정한다.

| 테이블 | train | test | 합계 |
|---|---:|---:|---:|
| `brfss_ready` | 174,334 | 74,715 | 249,049 |
| `mendeley_ready` | 3,701 | 1,587 | 5,288 |
| `pima_ready` | 538 | 230 | 768 |
| `common_ready` | 178,573 | 76,532 | 255,105 |

HeidiSQL에서 확인할 때는 적재에 사용한 `DB_NAME`과 같은 스키마(기본값 `diabetes_db`)를 선택한 뒤 [검증 SQL](../sql/check_ready.sql)을 실행한다. 첫 결과의 `active_schema`를 확인하고 네 테이블의 분할·타깃별 건수를 대조한다.

### RStudio 팀원 조회

팀원은 [서버 빠른 시작](server_workspace.md#팀원-빠른-시작)에서 본인 Linux 계정으로 RStudio에 로그인하고, [개인 DB 설정](server_workspace.md#2-개인-db-설정)을 마친다. RStudio 콘솔에서 다음을 실행한다.

```r
setwd("~/work/project-R_DB")
source("config/db_connect.R")
brfss <- read_ready("brfss_ready")
dim(brfss)
with(brfss, table(split, diabetes))
```

| split | 음성 0 | 양성 1 | 합계 |
|---|---:|---:|---:|
| train | 149,592 | 24,742 | 174,334 |
| test | 64,111 | 10,604 | 74,715 |

기대 차원은 249,049행 × 24열이다. 팀원은 확인 일시·담당자·결과를 [회의록](meeting_minutes.md#회의-및-인수인계-기록)에 남긴다. 다른 분석본은 테이블 이름을 `mendeley_ready`, `pima_ready`, `common_ready` 중 하나로 바꿔 조회한다. DB 없이 개인 CSV로 작업할 때는 `read_ready("brfss_ready", from = "csv")`를 사용한다.

전체 결측률과 분할별 음성·양성 수는 [전처리 보고서](preprocessing_report.md)에 있다.
