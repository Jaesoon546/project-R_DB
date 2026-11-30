# WSL → SSH → RStudio Server 작업 파이프라인

**WSL은 SSH 접속과 저장소 전송에 사용합니다.** 브라우저에서 여는 RStudio의 R 세션은 GCP `project-diabetes`에서 실행됩니다. 서버의 R은 같은 서버의 MySQL에 `127.0.0.1:3306`으로 연결합니다.

| 작업 | 장소 | 입력 → 결과 |
|---|---|---|
| 터널 열기 | 내 PC의 WSL | SSH → Windows 브라우저에서 서버 RStudio 접속 |
| 전처리 실습 | 서버의 내 홈 폴더 | 원본 CSV 3개 → 개인 작업 폴더의 통합 CSV와 감사 기록 |
| DB 데이터 분석 | 서버의 RStudio | MySQL 테이블 조회 → R 데이터프레임 |
| 공용 DB 첫 적재 | 서버의 SSH 셸, 관리자·적재 계정 | 검증한 통합 CSV → 공용 MySQL 테이블 |

## 1. WSL에서 연결하고 작업 사본 보내기

아래 예시는 SSH 설정에 `project-diabetes` 별칭이 있다고 가정합니다. 별칭이 없다면 `project-diabetes` 자리에 기존 접속 명령의 `리눅스계정@서버주소`를 사용합니다. 기존 SSH 키 설정을 그대로 씁니다.

**WSL 터미널 1**에서 터널을 열고 계속 실행해 둡니다.

```bash
ssh -NT -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:8787:127.0.0.1:8787 project-diabetes
```

Windows 브라우저에서 <http://localhost:8787>을 열고 **서버의 본인 Linux 계정**으로 로그인합니다. SSH 인증과 RStudio 로그인은 각각 서버에 설정된 방식을 따릅니다. 로컬 8787이 이미 사용 중이면 `-L 127.0.0.1:8788:127.0.0.1:8787`과 <http://localhost:8788>을 사용합니다. 서버 RStudio가 다른 포트로 설정되어 있으면 포워딩의 마지막 포트를 맞춥니다.

**WSL 터미널 2**에서 GitHub 접근이 가능한 사본을 서버의 개인 폴더로 보냅니다. 이미 최신 사본이 WSL에 있다면 clone 대신 그 디렉터리로 이동합니다. `git archive HEAD`는 현재 커밋에 포함된 원본 3종과 코드만 보내므로 서버에서 GitHub 인증을 추가로 설정할 필요가 없습니다.

```bash
git clone git@github.com:Jaesoon546/project-R_DB.git
cd project-R_DB
git log -1 --oneline
set -o pipefail
git archive HEAD | ssh project-diabetes \
  'mkdir -p "$HOME/work" && mkdir "$HOME/work/project-R_DB" &&
   tar -xf - -C "$HOME/work/project-R_DB"'
```

대상 폴더가 이미 있으면 전송은 중단됩니다. 기존 사본을 사용하거나 새 폴더명을 지정합니다. 서버에 따로 올린 원본을 실습에 쓰려면 먼저 개인 작업 사본의 `data/raw/`와 파일별 `sha256sum`을 대조합니다. 결과가 같으면 어느 복사본으로 실행하든 입력은 동일합니다.

## 2. RStudio에서 원본을 직접 전처리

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
| 전체 병합본 `merged_all.csv` | 259,736행 |
| 이진 분석본 `merged_analysis_ready.csv` | 255,088행 |
| 제외 | BRFSS 전당뇨 4,631 · Mendeley BMI 6 · Pima BMI 0인 11 |
| 학습/평가 분할 | 팀 회의 후 결정 |

## 3. RStudio에서 공용 DB의 전처리본 조회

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
source("scripts/mysql_workflow.R")
con <- connect_project()

ready_db <- read_project_data(con)
pima_db <- read_project_data(con, cohort = "pima")
all_db <- read_project_data(con, dataset = "all")
DBI::dbDisconnect(con)

with(ready_db, table(source, diabetes))
nrow(all_db)
```

`ready_db`는 검정 및 모델링용 결과, `all_db`는 전당뇨·BMI 결측 행과 원본 라벨을 포함한 감사용 결과입니다. 기존 기준 데이터가 적재되어 있으면 두 결과의 행 수는 각각 255,088과 259,736입니다. `pima_db`처럼 출처를 지정하면 DB에서 필터링합니다. 동일 버전의 개인 전처리 결과와 DB 결과는 `source`와 `source_row`로 대조할 수 있습니다.

예시로 서버 DB에서 가져온 Pima 데이터로 BMI 평균 차이를 확인합니다.

```r
t.test(bmi ~ diabetes, data = pima_db)
```

## 4. 통합 테이블이 아직 비어 있는 경우에만 첫 적재

이 단계는 관리자 또는 적재 담당자가 서버의 SSH 셸에서 한 번 수행합니다. 공용 데이터에 쓰기 전에는 앞의 기본 전처리로 두 CSV를 생성하고 행 수를 확인합니다. 전처리 규칙을 바꿔 만든 실습 결과는 개인 폴더에서 사용합니다.

1. [MySQL 적재 가이드](data_workflow.md#3-mysql에-첫-적재)에 따라 실제 대상 DB를 확인하고 관리 계정으로 `sql/diabetes_integration.sql`을 적용합니다. MySQL CLI의 호스트·계정·DB는 셸에서 지정합니다. `~/.Renviron`은 R이 읽는 파일입니다.
2. 두 테이블이 이미 있다면 `SHOW CREATE TABLE diabetes_analysis_ready;`로 구조를 확인합니다. 이전 버전의 필수 `split` 열이 남아 있으면 현재 기준 스키마와 다릅니다. 운영 데이터가 있는 경우 테이블 변경 전에 적재 담당자가 전환 범위를 확인합니다.
3. 두 테이블이 현재 구조이고 비어 있다면 SELECT·INSERT 권한이 있는 적재 계정의 R 환경에서 서버 셸로 아래 명령을 실행합니다. 적재 후에는 [확인 SQL](data_workflow.md#적재-확인-sql)로 건수를 확인합니다.

```bash
cd ~/work/project-R_DB
Rscript R/preprocessing.R
Rscript scripts/mysql_workflow.R load
```

## 연결 확인

| 상황 | 확인할 곳 |
|---|---|
| 브라우저에서 페이지가 열리지 않음 | WSL 터널이 살아 있는지 확인. 서버 SSH 셸에서 `curl -I http://127.0.0.1:8787`로 RStudio 서비스 응답 확인 |
| `Access denied` | RStudio를 재시작했는지, MySQL 계정의 해당 DB 접속·조회 권한이 있는지 확인 |
| `Table … doesn't exist` 또는 0행 | 접속 DB명 확인 후 적재 담당자가 테이블 및 적재 상태 확인 |
| 기존 `split` 열로 적재 중단 | `SHOW CREATE TABLE` 결과를 적재 담당자에게 전달 |
