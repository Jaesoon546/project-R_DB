# 전처리 근거와 MySQL → R 실행 가이드

저장소 루트에서 실행합니다. 원본은 `data/raw/`, 생성한 CSV는 `data/processed/`에 있습니다. 원본 세 파일은 Git에 등록되어 있으며, 생성본은 저장소의 기존 정책에 따라 스크립트로 재현합니다.

## 1. 참고 문헌과 적용 범위

| 자료 | 사용한 근거 및 적용 |
|---|---|
| [Fortier 외, Maelstrom (2017)](https://doi.org/10.1093/ije/dyw075) | 통합 방법론. 목표 변수 정의 → 출처별 매핑 가능성 검토 → 변환 → 품질 확인. 출처·원본 순번을 보존하고 세 코호트의 행을 이어 붙임 |
| [Prama 외, DiaBD (2025)](https://doi.org/10.1016/j.dib.2025.111746) · [배포본 설명](https://doi.org/10.17632/m8cgwxs9s6.1) | 임상 변수와 원본 라벨을 해석하는 근거. 아래 BMI 이상값 범위는 팀 기준 |
| [BRFSS 분석 예시](https://pmc.ncbi.nlm.nih.gov/articles/PMC12407459/) · [CDC 2015 코드북](https://www.cdc.gov/brfss/annual_data/2015/pdf/codebook15_llcp.pdf) · [배포본 데이터 사전](https://gedeck.github.io/DS-6030/datasets/diabetes.html) | 분석 논문은 후보 변수 선정에, 코드북과 배포본 사전은 연령 구간 및 결과변수 매핑에 사용 |
| [Smith 외, ADAP (1988)](https://www.astro.uvic.ca/~karun/UVic_ACML/Smith1988.pdf) · [CRAN mlbench](https://search.r-project.org/CRAN/refmans/mlbench/help/PimaIndiansDiabetes.html) | ADAP은 Pima 연구 배경과 민감도·특이도 참고. 측정값 0→NA의 직접 근거는 mlbench의 PimaIndiansDiabetes2 |
| [ML Pipeline 논문 예시](https://www.mdpi.com/1999-5903/17/11/513) · [전처리 누수 방지](https://scikit-learn.org/stable/common_pitfalls.html) | 데이터에서 추정하는 대치값·스케일링 등은 훈련 데이터에서만 적합. 현재 분석본은 공통 변수 완전 사례를 사용하며 표본 재조정을 적용하지 않음 |
| [Few-Shot Transfer Learning](https://pmc.ncbi.nlm.nih.gov/articles/PMC12843261/) | 모집단 간 이전 평가 설계 참고. 후속 분석에서 출처 전체를 평가용으로 남기는 실험에 활용 |
| [Saito·Rehmsmeier, Precision–Recall (2015)](https://doi.org/10.1371/journal.pone.0118432) | 불균형 평가 근거. 후속 모델 비교표에 출처별 양성률과 Average Precision을 함께 기록 |
| [Collins 외, TRIPOD+AI (2024)](https://doi.org/10.1136/bmj-2023-078378) | 결측 수, 제외 근거, 분할과 평가 절차를 문서화하는 보고 기준 |

## 2. 원본에서 통합 CSV 만들기

Python 3.11 이상 환경에서 다음을 실행합니다. Python 생성은 pandas 2.2.3, scikit-learn 1.8.0으로 검증했고, pandas 3.0에서도 같은 결과가 나왔습니다. Ubuntu(WSL2)는 `python` 명령이 없고 시스템 Python에 바로 `pip install`하면 `externally-managed-environment` 오류가 나므로 가상환경을 만듭니다.

```bash
sudo apt install -y python3-venv      # 처음 한 번
python3 -m venv .venv
source .venv/bin/activate
pip install pandas==2.2.3 scikit-learn==1.8.0
python scripts/prepare_data.py
```

실행하면 `data/processed/`에 통합 CSV 2개가, `data/processed/audit/`에 출처별 정제 CSV와 감사 기록(`audit_datasets.csv`, `audit_columns.csv`, `audit_labels.csv`, `mendeley_review.csv`)이 만들어집니다. 감사 기록은 입력·출력 행 수, 열별 결측 전후, 라벨 분포, Mendeley 검토 플래그를 담고 있어 제외 근거를 확인할 때 씁니다. 생성 파일은 모두 Git에 올리지 않습니다.

| 통합 열 | 원본 매핑 및 전처리 |
|---|---|
| `source`, `source_row` | BRFSS·DiaBD·Pima 식별자와 헤더를 뺀 1부터 시작하는 순번. DB 복합 기본키 |
| `age_group` | BRFSS `Age` 유지. DiaBD `age`, Pima 8번째 열을 1=18–24세, 2=25–29세부터 12=75–79세, 13=80세 이상으로 구간화. R에서는 범주형 |
| `bmi` | BRFSS `BMI`, DiaBD `bmi`, Pima 6번째 열. Pima의 0은 NA. DiaBD는 키 1~2.5m 범위 밖, 체중 25kg 미만, BMI 10~80 범위 밖 또는 기록 BMI와 체중/키² 차이가 max(1, 계산 BMI의 5%) 초과인 행의 BMI를 NA로 표시 |
| `source_diabetes_status` | BRFSS 0/1/2 유지. DiaBD No/Yes를 0/1로 변경. Pima 0/1 유지 |
| `diabetes` | 0 음성, 1 양성. BRFSS 0→0, 2→1, 전당뇨 1→NA. 출처별 관측·판정 정의 차이는 해석에 반영 |
| `split` | 분석본만 포함. 출처별 같은 연령대·BMI 조합을 한쪽에 배정. 시드 42, 각 출처 고유 조합 약 20%를 평가에 배정 |

Pima 정제 단계에서는 혈당·이완기 혈압·피부두께·인슐린·BMI의 0을 결측 처리합니다. 임신 횟수 0은 보존합니다. BRFSS의 동일값 행 23,899개는 개인 식별자가 없어 유지합니다. 원본별 추가 열은 `data/raw/`에서 확인할 수 있습니다.

| 출처 | 전체 병합 | 이진 분석 | 제외 사유 |
|---|---:|---:|---|
| BRFSS | 253,680 | 249,049 | 전당뇨 4,631 |
| DiaBD/Mendeley | 5,288 | 5,282 | 팀 BMI 검토 규칙 6 (키 범위 밖 3·체중 25kg 미만 4·BMI 범위 밖 4, 겹침 포함) |
| Pima | 768 | 757 | BMI 0인 11 |
| 합계 | 259,736 | 255,088 | 4,648 |

`merged_all.csv`는 전체 기록을 포함합니다. `merged_analysis_ready.csv`는 필요한 값이 모두 있는 이진 분석본이며 훈련 190,507행, 평가 64,585행입니다. BRFSS가 약 98%를 차지하므로 전체 행을 합한 비율의 해석은 표본에 한정합니다.

## 3. MySQL에 첫 적재

### 관리자 또는 적재 담당자

공용 DB의 **기존 DB 이름·접속 호스트·계정**을 사용합니다. 팀원이 각자 적재할 필요는 없습니다. 먼저 스키마 관리자가 테이블 2개를 만듭니다.

```bash
mysql -h "$DB_HOST" -P "${DB_PORT:-3306}" -u "$DB_USER" -p "$DB_NAME" < sql/diabetes_integration.sql
```

`DB_HOST`, `DB_PORT`, `DB_NAME`을 설정하고 적재 계정으로 `DB_USER`, `DB_PASSWORD`를 지정합니다. 서버에 등록된 권한 기준으로 적재 계정에는 두 테이블의 SELECT·INSERT, 분석 계정에는 SELECT가 필요합니다. 스키마 생성은 관리자 계정으로 진행합니다. RStudio Server에서는 개인 `.Renviron`에 값을 지정하고 세션을 다시 시작할 수 있습니다. 연결 정보는 저장소에 커밋하지 않습니다.

```bash
cp .Renviron.example ~/.Renviron
chmod 600 ~/.Renviron        # 공용 서버에서 다른 계정이 읽지 못하게
nano ~/.Renviron             # DB_NAME, DB_USER, DB_PASSWORD 입력
```

**접속 경로:** MySQL 3306 포트는 외부에 열지 않고, 서버 안(RStudio Server·SSH 접속 셸)에서 `DB_HOST=127.0.0.1`로 실행합니다. 내 PC(WSL2)에서 R을 실행해야 하면 공인 IP로 바로 붙지 말고 SSH 터널을 씁니다. 바로 붙으면 비밀번호와 데이터가 암호화되지 않은 채 오갑니다.

```bash
ssh -N -L 3307:127.0.0.1:3306 <서버계정>@<서버주소>   # 터널을 연 채로 다른 터미널에서
export DB_HOST=127.0.0.1 DB_PORT=3307                  # 또는 ~/.Renviron 에 지정
```

```bash
Rscript -e 'install.packages(c("DBI", "RMariaDB"), repos="https://cloud.r-project.org")'
Rscript scripts/mysql_workflow.R load
```

적재 스크립트는 CSV 구조와 두 파일의 행 대응을 확인한 뒤 InnoDB 트랜잭션에서 전체 병합본과 분석본을 적재합니다. DB의 대상 테이블에 기존 데이터가 있으면 중단합니다. 적재 도중 오류가 발생하면 트랜잭션을 롤백합니다. 팀 공용 데이터 버전을 교체할 때는 관리자와 별도 변경 일정을 잡습니다.

### 적재 확인 SQL

```sql
SELECT source, COUNT(*) AS total_rows, SUM(bmi IS NULL) AS bmi_missing,
       SUM(diabetes IS NULL) AS binary_label_missing
FROM diabetes_merged_all
GROUP BY source;

SELECT source, split, diabetes, COUNT(*) AS n
FROM diabetes_analysis_ready
GROUP BY source, split, diabetes
ORDER BY source, split, diabetes;
```

첫 쿼리에서 BMI 결측은 BRFSS 0, DiaBD 6, Pima 11행이고, 이진 라벨 결측은 BRFSS 4,631행입니다. 두 번째 쿼리의 합계는 255,088행이며 출처마다 훈련·평가에 양성과 음성이 모두 있어야 합니다.

## 4. 팀원이 DB에서 분석하기

조회 계정의 환경변수를 지정하고 프로젝트 루트에서 실행합니다.

```bash
Rscript scripts/mysql_workflow.R analyze
```

실행 예제는 SQL로 분석본을 읽고, 출처별 BMI Welch 검정과 연령대·BMI 로지스틱 회귀를 실행합니다. 모델은 `train`으로 학습하고 `test`에서 출처별 혼동행렬을 출력합니다. 0.5는 예제 임계값입니다. 실제 비교에서는 ROC-AUC, Average Precision, 민감도·특이도와 사용한 임계값을 출처별로 기록합니다. 현재 분할은 출처 내부 평가입니다.

SQL에서 분석에 필요한 열을 직접 조회할 수도 있습니다.

```sql
SELECT source, age_group, bmi, diabetes
FROM diabetes_analysis_ready
WHERE split = 'train';

SELECT source, diabetes, AVG(bmi) AS mean_bmi, COUNT(*) AS n
FROM diabetes_analysis_ready
GROUP BY source, diabetes;
```

`source`는 층별 집계와 평가에, `source_row`는 원본 추적에 사용합니다. 기준 모델 입력은 연령대와 BMI입니다. 출처별 검정은 비가중 탐색 분석이며 연령을 보정한 BMI 효과를 추정하려면 별도 모형이 필요합니다.

## 실행 확인 범위

저장소 원본의 Git blob SHA를 대조했고, Python으로 생성한 두 CSV가 앞서 검증한 통합본과 바이트 단위로 일치하는지 확인했습니다.

2026-11-30 재검토(Claude)에서 확인한 범위입니다.

| 항목 | 결과 |
|---|---|
| `prepare_data.py` (pandas 2.2.3 · scikit-learn 1.8.0, pandas 3.0) | 두 환경 결과 동일. 전체 259,736행, 분석본 255,088행 (훈련 190,507 · 평가 64,585). Mendeley BMI 제외 6행 |
| `sql/diabetes_integration.sql` (MariaDB 10.11) | 테이블 생성, 다시 실행해도 오류 없음 |
| 권한 분리 | 적재 계정 SELECT·INSERT로 적재, 조회 계정 INSERT 거부 |
| 적재 확인 SQL | BMI 결측 BRFSS 0 · Mendeley 6 · Pima 11, 이진 라벨 결측 BRFSS 4,631 |
| `mysql_workflow.R` load · analyze | RMariaDB 대신 SQLite 연결로 확인: CSV 검사, 트랜잭션 적재, 중복 적재 차단, Welch 검정, 로지스틱 회귀 정상 |

RMariaDB로 공용 MySQL에 직접 접속하는 부분과 RStudio Server 실행은 아직 확인하지 않았습니다. 적재 담당자가 위 절차로 수행하고 결과를 CHANGELOG에 기록합니다.
