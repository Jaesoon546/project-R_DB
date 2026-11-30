# 당뇨병 통합 분석

BRFSS 2015, DiaBD, Pima의 **나이·성별·BMI·당뇨 분류·고혈압·혈당·뇌졸중·가족력**을 R에서 표준화해 행으로 병합한다. 원본에서 제공하지 않는 값은 결측으로 유지하고, `source`와 `source_row`를 남긴다. MySQL 공용 DB에 적재하고 RStudio Server에서 조회한다.

| 할 일 | 시작점 |
|---|---|
| 서버 접속과 Git 클론 | [WSL 및 RStudio Server](docs/server_workspace.md) |
| 전처리 기준과 변수 비교 | [데이터 매핑과 MySQL 운영 가이드](docs/data_workflow.md) |
| 원본 CSV 상세 | [데이터 프로파일링](docs/data_analysis.md) |
| 팀 회의와 역할 | [회의록](docs/meeting_minutes.md) |
| 변경 및 확인 이력 | [CHANGELOG](CHANGELOG.md) |

## 전처리부터 조회까지

1. 서버의 저장소 루트에서 `Rscript R/preprocessing.R`을 실행한다. 기본 R로 원본 3종을 정제하고 `data/processed/`에 아래 파일을 만든다.
2. 기존 `diabetes_db`를 교체할 때는 관리자가 `Rscript scripts/mysql_workflow.R stage`를 실행해 새 두 테이블에 적재한다. 검증 후 `Rscript scripts/mysql_workflow.R promote`로 운영 테이블을 바꾼다. 기존 테이블은 백업 이름으로 보존된다.
3. 팀원은 RStudio Server에서 조회 계정으로 접속해 `read_project_data()`로 분석본을 읽는다.

| 출력 | 규모 | 용도 |
|---|---:|---|
| `merged_all.csv` / `diabetes_merged_all` | 259,736행 × 18열 | 전당뇨와 BMI 결측을 포함한 전체 병합본 |
| `merged_analysis_ready.csv` / `diabetes_analysis_ready` | 255,088행 × 18열 | 연령대·성별·BMI와 이진 라벨이 있는 행. 추가 변수에는 결측 허용 |
| `audit/` | 출처별 | 정제 CSV, 결측·라벨 기록, 열별 관측 건수 |

## 분석 범위

세 출처 공통 비교는 연령대·성별·BMI를 기준으로 한다. Pima는 여성 코호트이므로 해당 출처 내부의 성별 비교에는 변이가 없다. 고혈압·뇌졸중은 BRFSS와 DiaBD, 혈당은 DiaBD와 Pima에서 확인한다. 혈당은 출처별 기록 방식과 단위를 확인하고, Pima 혈통 점수와 DiaBD 가족력 유무는 별도 항목으로 해석한다. 8개 항목을 함께 보는 분석은 DiaBD에서 진행할 수 있다.

당뇨 라벨은 관측된 분류다. 출처별 모집단·측정 차이와 BRFSS의 표본 비중을 고려해 기술통계와 성능을 출처별로 보고한다. 학습·평가 분할과 모델 평가 기준은 팀 회의에서 결정한다.

## 주요 파일

| 경로 | 역할 |
|---|---|
| `data/raw/` | 원본 CSV 3종 |
| `R/preprocessing.R` | 정제, 병합, 검증, 감사 파일 생성 |
| `sql/diabetes_integration.sql` | 신규 설치용 18열 테이블 정의 |
| `scripts/mysql_workflow.R` | 첫 적재, 스테이징·교체, DB 조회와 기초 분석 |
| `.Renviron.example` | 개인 DB 접속 설정 예시 |
