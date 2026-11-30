# 당뇨병 통합 분석 — 2차 팀 프로젝트

서로 다른 모집단에서 수집한 BRFSS2015 · Mendeley · Pima 3종 CSV를 공통 변수로 표준화하고 MySQL 공용 DB에 적재한 후, R에서 SQL로 조회하여 통계분석·시각화·머신러닝을 수행하는 프로젝트입니다.

- **핵심 목표:** 데이터 통합 및 SQL–R 분석 파이프라인 구현, 당뇨 분류와 관련된 요인 분석, 출처별 모델 성능 비교.
- **분석 범위:** 관측된 당뇨 여부의 분류 및 관련성 탐색. 임상 진단, 인과관계 입증, 미래 발병 예측을 목표로 하지 않습니다.
- **개발 환경:** GCP project-diabetes · Ubuntu · WSL2 SSH · MySQL · R · RStudio Server.
- **기획 상태:** 방법 B와 3인 역할은 확정. 세부 연구 가설·전처리 기준·모델 평가 방법은 회의에서 결정합니다.

## 팀원 빠른 시작

[전처리 근거·MySQL 적재·R 분석 가이드](docs/data_workflow.md)에서 참고 문헌 8종, 변수 매핑, 권한, 실행 명령, 검증 SQL을 확인할 수 있습니다.

| 단계 | 실행 또는 결과 |
|---|---|
| 통합 CSV 생성 | 가상환경에서 `python scripts/prepare_data.py` · 전체 259,736행, 이진 분석 255,088행 (훈련 190,507 · 평가 64,585) |
| 관리자 첫 적재 | 스키마 생성 후 `Rscript scripts/mysql_workflow.R load` |
| 팀원 DB 조회·분석 | `Rscript scripts/mysql_workflow.R analyze` · Welch 검정, 로지스틱 회귀 |

## 회의 자료

| 문서 | 내용 |
|---|---|
| [데이터 상세 분석](docs/data_analysis.md) | 실제 CSV 전체 프로파일링, 46개 원본 컬럼 설명, 품질 문제, 통합 변수 매핑 |
| [프로젝트 기획 회의록](docs/meeting_minutes.md) | 추천 주제, 분석 가설, 회의 안건, 역할, 일정, 결정 기록란 |
| [변경 과정 및 이력](CHANGELOG.md) | 변경 이유·파일·검증 상태 |
| [최초 실행 프레임워크](https://github.com/Jaesoon546/project-framework/tree/main/02_diabetes_r_db) | 환경 구축 및 실행 가능한 테스트 코드 |

## 1. 데이터 구성

2026-11-30 기준 로컬 원본 CSV 전체를 분석했으며 Git blob SHA-1을 계산해 GitHub에 등록된 세 파일과 일치하는 것을 확인했습니다. 아래 수치는 전처리 이전의 관측 행 기준입니다.

| 파일 | 행 | 컬럼 | 비당뇨(원본 코드 기준) | 전단계 | 당뇨 | 당뇨 비율 |
|---|---:|---:|---:|---:|---:|---:|
| [BRFSS2015-data.csv](data/raw/BRFSS2015-data.csv) | 253,680 | 22 | 213,703 | 4,631 | 35,346 | 13.93% |
| [mendeley-data.csv](data/raw/mendeley-data.csv) | 5,288 | 15 | 4,946 | — | 342 | 6.47% |
| [pima-indians-diabetes.csv](data/raw/pima-indians-diabetes.csv) | 768 | 9 | 500 | — | 268 | 34.90% |
| 합계 | 259,736 | — | 219,149 | 4,631 | 35,956 | 13.84% |

합계 비율은 단순 행 합산이며 모집단 유병률이 아닙니다. BRFSS가 97.67%를 차지합니다. 당뇨 기준·모집단 차이가 있으므로 전체 성능만으로 결론을 내리지 않습니다.

| 데이터 | 성격 | 활용 방향 | 주의점 |
|---|---|---|---|
| BRFSS | 미국 2015 건강 설문 가공본 | 큰 표본, 생활습관 및 건강 관련 변수 | 자기보고, 연령 구간, 불균형, 동일 응답 패턴 |
| Mendeley | 인구학·임상 측정·병력 변수 | BMI, 혈당·혈압 등의 추가 분석 | 출처 버전 및 측정 단위 확인 필요, 극단값 |
| Pima | 21세 이상 Pima계 여성의 진단 측정 자료 | 공통 변수 비교, 소규모 보조 분석 | 여성만 포함, 0값 결측 후보, 작은 표본 |

## 2. 데이터 품질 및 공통 변수

| 확인 항목 | 실제 관측 결과 | 권장 대응 (회의 결정) |
|---|---|---|
| 명시적 NA | 세 파일 모두 0 | 0값·코드형 결측 별도 조사 |
| BRFSS 동일 행 | 첫 행을 제외한 동일 행 23,899 | 환자 ID 없으므로 무조건 삭제 금지; 그룹 분할 또는 민감도 분석 |
| Mendeley BMI | 1.22~574.13 | 원본 보존, 극단값·키/체중 검토 |
| Pima BMI=0 | 11행 | 분석용 결측 처리 또는 제외 |
| BRFSS 전단계 | 4,631행 | 이진 분류에서는 우선 제외 권장; 별도 분석 보존 |
| 표본 불균형 | 양성 6.47~34.90% | 출처별 평가, 정확도 외 지표 |

| 통합 변수 | BRFSS | Mendeley | Pima | 권장 기준 |
|---|---|---|---|---|
| source | 파일명 | 파일명 | 파일명 | 출처 유지; 기본 모델 입력 제외 |
| age_group | Age | age | 8열 | BRFSS 13구간으로 통일 |
| sex (출처별 보조 분석) | Sex | gender | 여성 코호트 | 원본 CSV 활용 |
| bmi | BMI | bmi | 6열 | kg/m² 여부 확인, 결측·극단값 처리 |
| diabetes | Diabetes_012 | diabetic | 9열 | 0/1, 전단계 원본 별도 유지 |

공통 변수가 적은 만큼 통합 데이터 모델은 간단한 기준 모델로 설정합니다. 데이터별 추가 변수는 원본 CSV에 보관하고 출처별 확장 분석에 활용합니다.

## 3. 추천 연구 질문 및 분석 방향

**추천 주제: 공통 의료·건강 지표 기반 당뇨 분류 및 데이터 출처별 관련성 비교 (R · MySQL)**

| 질문 | 분석 | 결과물 |
|---|---|---|
| 출처마다 당뇨 분류 비율이 어떻게 다른가? | SQL COUNT/GROUP BY, R 비율 | 출처별 막대그래프 |
| 당뇨 여부에 따른 BMI 차이가 있는가? | 평균·중앙값·표준편차, Welch 검정 또는 비모수 검정 | 출처별 상자그림 |
| 연령대·성별에 따라 분류 비율이 다른가? | 교차표, 카이제곱 또는 희소 셀 대안 | 연령별·성별 비율 그림 |
| 공통 변수로 분류 가능한가? | 로지스틱 회귀, 의사결정나무 | 혼동행렬, ROC-AUC, F1, 재현율 |
| 출처가 달라져도 성능이 유지되는가? | 출처별 테스트 및 가능하면 출처 홀드아웃 | 성능 비교표 |

가설 검정과 모델링은 탐색적 분석으로 해석하며, 성별 비교에서 Pima의 남성 부재를 명시합니다. 전체 데이터 비율을 대표 유병률로 해석하지 않습니다.

## 4. 전체 파이프라인

```mermaid
flowchart TD
 A[BRFSS CSV] --> D[원본 보존 및 품질 검사]
 B[Mendeley CSV] --> D
 C[Pima CSV] --> D
 D --> E[변수 매핑 및 전처리]
 E --> F[MySQL 공용 DB 적재]
 F --> G[SQL 집계 및 SELECT]
 G --> H[R 기초·행렬 연산 및 통계]
 G --> I[R 학습·검증 데이터 분리]
 H --> J[출처별 시각화]
 I --> K[로지스틱 회귀 및 의사결정나무]
 K --> L[출처별 모델 평가]
 J --> M[결과 통합 및 발표]
 L --> M
```

## 5. 폴더 구조

```
project-R_DB/
├── README.md
├── CHANGELOG.md
├── .gitignore
├── .Renviron.example       # DB 접속 환경변수 키 이름 (값은 개인 ~/.Renviron 에)
├── install_packages.R      # 빈 파일 (예정)
├── main.R                  # 빈 파일 (예정)
├── config/db_connect.R     # 빈 파일 (예정, 현재 접속은 scripts/mysql_workflow.R)
├── R/                      # 빈 파일 (예정)
│   ├── preprocessing.R
│   ├── analysis.R
│   └── modeling.R
├── scripts/
│   ├── preprocess.py       # 원본별 정제 + 감사 기록
│   ├── prepare_data.py     # 통합 CSV 2종 생성, 훈련/평가 분할
│   └── mysql_workflow.R    # MySQL 첫 적재(load) · 조회 분석(analyze)
├── sql/
│   ├── diabetes_integration.sql   # 통합 테이블 2개 DDL
│   └── test_schema.sql            # 빈 파일 (예정)
├── data/
│   ├── raw/                # 실제 원본 3종 (수정 금지)
│   └── processed/          # 생성 파일, Git 제외 (audit/ 에 감사 기록)
├── docs/
│   ├── data_analysis.md
│   ├── data_workflow.md    # 전처리 근거 · MySQL → R 실행 가이드
│   └── meeting_minutes.md
└── results/
```

Mendeley 데이터는 배포 논문 이름인 DiaBD로도 부릅니다. 문서와 DB의 `source` 값은 `mendeley`로 같습니다.

초기 R·SQL 뼈대의 역할은 유지하고, 통합 데이터를 다루는 실행 코드는 `scripts/`와 `sql/diabetes_integration.sql`에 추가했습니다.

## 6. 역할 및 일정

| 담당 | 작업 | 완료 기준 |
|---|---|---|
| 본인 | DB·서버, 원본 검사, 전처리·통합, 시각화 지원 | 변수 사전·제외 건수·SQL 조회 확인 |
| 팀원 A | R 기초·행렬 연산, 통계 및 시각화 | 표 및 그래프, 검정 결과 해석 |
| 팀원 B | 모델 학습·평가 | 기준 모델·비교 모델 및 출처별 지표 |

| 날짜 | 목표 |
|---|---|
| 11/30~12/2 | 데이터 정의·전처리·DB 검증 |
| 12/3 | 팀 작업 착수 및 기준 확인 |
| 12/4 10:00 | 기획 발표 |
| 12/7 | 분석·모델링 통합 |
| 12/8 10:00 | 결과 발표 |

12/3은 사전 팀 작업 착수 목표이며 공식 진행일과 구분합니다. 일정은 회의에서 조정합니다.

## 7. 실행 방법 (WSL2 Ubuntu / GCP)

저장소를 내려받은 뒤 프로젝트 루트에서 [실행 가이드](docs/data_workflow.md)를 따릅니다. 공용 MySQL 첫 적재는 관리자 또는 적재 담당자가 수행하며 팀원은 조회 계정으로 R 예제를 실행합니다.

```bash
git clone git@github.com:Jaesoon546/project-R_DB.git
cd project-R_DB
python3 -m venv .venv && source .venv/bin/activate
pip install pandas==2.2.3 scikit-learn==1.8.0
python scripts/prepare_data.py
cp .Renviron.example ~/.Renviron && chmod 600 ~/.Renviron   # 값 입력 후 R 재시작
```

DB 접속은 서버 안에서 `127.0.0.1`로 하거나, 내 PC에서는 SSH 터널을 씁니다(MySQL 포트를 외부에 열지 않음). 자세한 내용은 [실행 가이드](docs/data_workflow.md#3-mysql에-첫-적재)에 있습니다.

## 정해 둔 규칙

- 방법 B: 공통 변수 행 단위 통합, source 및 원본 행 추적 유지. 서로 다른 사람을 JOIN하지 않음.
- Hospitals 데이터 제외. 원본 파일 수정 금지.
- 결측·이상치·당뇨 전단계 처리 기준 및 제외 건수 기록.
- SQL에서 데이터 조회, R에서 분석 수행. 관리자 적재와 팀원 조회 권한 분리.
- 학습/테스트 분리 이후 학습용 변환·표본조정 수행. 테스트셋은 변경하지 않음.
- 모든 변경은 CHANGELOG에 기록하며 실행하지 않은 기능을 완료로 표시하지 않음.
- 데이터 원본의 재배포 조건을 확인하기 전 공개 전환 금지.
