# 당뇨병 데이터 분석 프로젝트 (2차 팀 프로젝트)

공개 당뇨 데이터 3종을 전처리해 공용 MySQL에 저장하고, R로 통계 검정과 모델링을 진행한다. BRFSS 2015가 주 분석 자료이고, DiaBD(Mendeley)와 Pima는 보조 자료다. 출처마다 변수와 측정 정의가 달라 하나로 합치지 않고 출처별 분석본을 만든다. 학습·평가는 각 분석본의 고정 `split` 열(시드 42, 약 70:30 층화)을 쓴다.

| 분석본 (CSV·MySQL 테이블) | 행 × 열 | 양성률 | 용도 |
|---|---:|---:|---|
| `brfss_ready` | 249,049 × 24 | 14.19% | 주 분석. 설문 설명변수 21개 |
| `mendeley_ready` | 5,288 × 16 | 6.47% | 보조 분석. 혈당·혈압 등 임상 수치 |
| `pima_ready` | 768 × 10 | 34.90% | 보조 분석. 여성 코호트 측정값 |
| `common_ready` | 255,105 × 6 | 14.09% | 연령대·성별·BMI 출처별 비교용으로 만들어 DB에 적재했지만 통계·모델링에서는 쓰지 않음 (전처리 그림에서도 제외) |

![파일별 학습·평가 건수와 당뇨 양성률, 변수별 결측률](docs/figures/ready_preprocessing.png)

### 데이터 출처

원본 CSV 3개는 외부 공개 데이터이며 저작권은 원 저작자에게 있다. 자세한 출처·라이선스·변경 내용은 [data/raw/README.md](data/raw/README.md)에 있다.

| 데이터 | 원 저작자·배포처 | 라이선스 |
|---|---|---|
| BRFSS 2015 가공본 | CDC BRFSS 2015 원 설문, Alex Teboul 가공 ([Kaggle](https://www.kaggle.com/datasets/alexteboul/diabetes-health-indicators-dataset)) | 미확인 (Kaggle 페이지 기준) |
| DiaBD | Prama, Rahman, Zaman, Sarker, Mamun (2025), [Mendeley Data](https://data.mendeley.com/datasets/m8cgwxs9s6/2), DOI [10.17632/m8cgwxs9s6.2](https://doi.org/10.17632/m8cgwxs9s6.2) | CC BY 4.0 |
| Pima Indians Diabetes | NIDDK 소유, V. Sigillito 기증, UCI ML Repository 배포 (현재 UCI에서 제공 안 됨) | 명시된 라이선스 찾지 못함 |

원본 파일은 수정하지 않았고, 분석용 가공본은 실행 때 만든다(규칙은 [전처리 보고서](docs/preprocessing_report.md)).

## 역할별 시작하기

**팀원 (통계·모델 담당)** — 서버 RStudio에서 공용 DB를 읽는다.

1. [서버 접속](docs/server_workspace.md#팀원-빠른-시작)에서 터널을 열고 RStudio에 로그인한다.
2. [개인 DB 설정](docs/server_workspace.md#2-개인-db-설정)으로 `~/.Renviron`을 채운다.
3. RStudio 콘솔에서 `source("install_packages.R")`를 실행한다. `requirements.txt`에 적힌 패키지 14개 중 없는 것만 설치하고 모두 불러온다. 패키지를 추가할 때는 `requirements.txt`에 한 줄 넣는다.
4. 통계 담당은 `R/analysis_descriptive.R`(v1 EDA), `R/analysis_hypothesis.R`(v2 가설검정), `R/analysis_correlation.R`(v3 상관분석·다중공선성), 모델 담당은 `R/modeling_logistic.R`·`modeling_tree.R`·`modeling_rf.R`·`modeling_ensemble.R`(공통 준비는 `R/modeling_common.R`)에서 작업한다.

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
Rscript tests/run_tests.R                   # 단위 테스트 + 분석본 검증 (main.R 실행 후)
```

**분석·모델링 실행** — 기본은 공용 DB에서 읽고, `READY_FROM=csv`를 붙이면 `main.R`로 만든 개인 CSV를 쓴다. 결과 표는 `results/tables/`, 그림은 `results/plots/`, 모델링 최종 예측은 `results/models/`에 저장된다(Git 제외). `results/`는 Git에 올리지 않아 저장소에는 없고, 실행하면 **저장소 루트 아래에 자동으로 만들어진다** (RStudio에서는 `setwd("~/work/project-R_DB")` 후 실행). `main.R`은 끝에 세 폴더의 파일 수와 전체 경로를 출력한다. 만들어지는 그림·표 전체와 발표용 표시는 [산출물 목록](docs/figures_index.md)에 있다. **제출용 그림은 `docs/figures/` 아래 파트별 폴더**에 넣어 두었고, 다시 실행한 뒤에는 `Rscript scripts/collect_figures.R`로 같은 구조로 다시 모은다.

| 환경변수 | 값 | 의미 |
|---|---|---|
| `RUN_ANALYSIS` | `1` | 전처리 뒤 통계 v1 EDA → v2 가설검정 → v3 상관분석 실행 |
| `RUN_MODELING` | `1` | 전처리 뒤 모델링 LR → DT → RF → 앙상블 → 그림·Test 최종 평가 실행 |
| `READY_FROM` | 생략(기본 `db`) / `csv` | 분석본을 공용 DB에서 읽을지, 개인 `data/processed/ready/` CSV에서 읽을지 |
| `MODEL_CACHE` | 생략(기본 사용) / `0` | 랜덤포레스트 예측 확률 캐시(`results/models/cache/`) 재사용 여부. `0`이면 다시 학습 |

```bash
RUN_ANALYSIS=1 RUN_MODELING=1 Rscript main.R   # 공용 DB 기준 전체 실행 (2026-12-07 공용 서버에서 정상 작동 확인)
RUN_ANALYSIS=1 READY_FROM=csv Rscript main.R   # 전처리 → 통계 v1 EDA → v2 가설검정 → v3 상관분석 (약 1분)
Rscript R/analysis_descriptive.R   # v1 EDA만
Rscript R/analysis_correlation.R   # v3 상관분석만
RUN_MODELING=1 READY_FROM=csv Rscript main.R   # 전처리 → 모델링 LR → DT → RF → 앙상블·Test 최종 평가
READY_FROM=csv Rscript R/modeling_tree.R       # 모델 파일 하나만 (앙상블은 앞의 세 파일 결과가 필요)
```

통계 파일 3개와 모델 파일(`modeling_common.R`부터 순서대로)은 각각 단독 실행도 된다. `main.R`은 위 순서로 이어서 실행한다.

HeidiSQL에서는 적재에 사용한 `DB_NAME`과 같은 스키마를 선택한 뒤 `sql/check_ready.sql`을 실행한다. 첫 결과의 `active_schema`와 네 테이블의 집계를 확인한다. 자세한 절차는 [전처리와 DB 적재](docs/ready_workflow.md)에 있다.

## 폴더 구조

```
project-R_DB/
├── main.R                    전체 실행: 전처리(prepare_ready → plot_ready), RUN_ANALYSIS=1이면 통계 v1~v3, RUN_MODELING=1이면 모델링
├── requirements.txt          필요한 R 패키지 목록 (한 줄에 하나)
├── install_packages.R        requirements.txt 패키지 설치 + 불러오기 (source 한 번)
├── .Renviron.example         DB 접속 설정 예시 (값은 개인 ~/.Renviron에만)
├── CHANGELOG.md              변경 이력
├── config/db_connect.R       DB 연결, read_ready(), split_ready()
├── R/
│   ├── preprocessing.R       출처별 정제 함수 (prepare_ready가 사용)
│   ├── split_utils.R         층화·그룹 분할 함수 (v1에서 분리)
│   ├── prepare_ready.R       분석본 4개·변수 설명서·전처리 보고서 생성
│   ├── plot_ready.R          전처리 결과 그림
│   ├── analysis_descriptive.R  통계 v1: EDA 기술통계·시각화 (통계 담당)
│   ├── analysis_hypothesis.R   통계 v2: 가설검정·연령·성별 감안 당뇨 가능성 배수 (통계 담당)
│   ├── analysis_correlation.R  통계 v3: 상관분석·다중공선성 VIF·GVIF (통계 담당)
│   ├── stats_utils.R           Wilson CI·비율표·SMD·RR·윌콕슨 효과크기 (v2 리뷰 반영본용, 현재 파이프라인에서는 테스트로만 검증)
│   ├── metrics.R               ROC-AUC·PR-AUC·혼동행렬 지표 (v2)
│   ├── modeling_common.R       모델링 공통: 데이터·Fit/Validation 그룹 분할·평가·임계값 탐색·그림 함수
│   ├── modeling_logistic.R     모델링 1: 로지스틱 회귀 LR-01~05 (모델 담당)
│   ├── modeling_tree.R         모델링 2: 의사결정트리 DT-01~08
│   ├── modeling_rf.R           모델링 3: 랜덤포레스트 RF-01~06 (학습 결과 캐시)
│   ├── modeling_ensemble.R     모델링 4: 앙상블 ENS-01~02, 최종 앙상블 LR + RF
│   └── modeling_visualization.R  모델링 5: 단계별 그림, Test 최종 평가
├── scripts/load_ready_mysql.R  분석본 4개 MySQL 적재·검증
├── scripts/session_info.R    실행 환경 기록 → docs/session_info.txt
├── scripts/collect_figures.R  results/plots/ 그림을 docs/figures/<파트>/로 모음 (제출용)
├── tests/                    testthat 단위 테스트 (run_tests.R로 실행)
├── sql/check_ready.sql       적재 건수 확인 쿼리
├── data/raw/                 원본 CSV 3개 (수정하지 않음) + 출처·라이선스 README
├── data/processed/           생성 파일 (Git 제외)
├── results/                  분석 결과 표·그림 (Git 제외)
├── docs/                     가이드·변수 설명서·보고서·회의록, figures_index.md(산출물 목록)
│   ├── figures/              제출용 그림: 1_preprocessing, 2_eda, 3_hypothesis, 4_correlation, 5_modeling
│   └── reports/              담당별 보고서 3개 (통계분석·모델링·DB·통합)
└── legacy/                   기존 18열 병합본 (현재 분석에는 사용하지 않음)
```

## 제출물

| 구분 | 위치 |
|---|---|
| 담당별 보고서 | [통계분석](docs/reports/stats_report.docx) · [모델링](docs/reports/modeling_report.docx) · [DB·통합](docs/reports/db_integration_report.docx) (docx) |
| 결과 그림 | [docs/figures/](docs/figures) — `1_preprocessing` · `2_eda` · `3_hypothesis` · `4_correlation` · `5_modeling`, 그림별 설명은 [산출물 목록](docs/figures_index.md) |
| 코드 | `main.R` 한 번으로 전처리 → 통계 → 모델링 전체 실행 (위 실행 방법) |

## 문서

| 문서 | 내용 |
|---|---|
| [전처리와 DB 적재](docs/ready_workflow.md) | 전처리 규칙과 이유, 서버 실행, 적재·검증, 팀원 조회 |
| [분석 가이드](docs/data_analysis.md) | 원본 3종 프로파일, 주·보조 분석 범위, 평가 기준 |
| [산출물 목록](docs/figures_index.md) | 실행으로 만들어지는 그림·표 전체, 발표용 ★ 표시 |
| [변수 설명서](docs/codebook.md) | 변수별 설명·단위·코드·결측 |
| [전처리 보고서](docs/preprocessing_report.md) | 전후 행 수, 이상값·중복 처리, 분할별 타깃 비율 |
| [서버 접속](docs/server_workspace.md) | WSL 터널, 서버 Git 클론, 개인 DB 설정, 오류 대응 |
| [회의록](docs/meeting_minutes.md) · [변경 이력](CHANGELOG.md) | 팀 결정과 진행 기록 |
| [기존 병합본 (legacy)](legacy/README.md) | 18열 병합본 전처리·적재·교체 (기존 DB 테이블 관리용) |

`docs/codebook.md`와 `docs/preprocessing_report.md`는 `R/prepare_ready.R`가 `data/processed/ready/`에 만든 파일을 복사한 것이다. 전처리 규칙을 바꾸면 다시 생성해 복사한다.

## 단계별 업데이트 이력

제출 전 9개 평가 항목(요구사항·구조·가독성·알고리즘·오류 처리·테스트·문서화·재현성·보안)으로 저장소를 자가점검하고, 팀 분석 코드에 단 리뷰 코멘트를 단계별로 반영했다.

| 단계 | 내용 | 관련 평가 항목 |
|---|---|---|
| v0 (기준) | 전처리 → 분석본 4개 → MySQL 적재·검증까지 완성. `analysis.R`·`modeling.R`은 TODO, `tests/` 없음 (자가점검 약 66/100) | — |
| v1 (리뷰 버전) | 팀원이 작성한 분석 코드를 **리뷰 코멘트가 달린 상태 그대로** 등록: `R/analysis_descriptive.R`(기술통계·시각화, 코멘트 `방향`·`[제안 1~8]`), `R/analysis_hypothesis.R`(가설검정, 코멘트 `[보완 1~3]`·`[추가 1~6]`), `R/modeling.R`(로지스틱·결정트리, 코멘트 `[오류]`·`[권장]`·`[확인]`). 함께 저장소 자가점검 리뷰를 반영해 `stratified_split()`을 `R/split_utils.R`로 분리(분석본 CSV 4개 md5 동일), `tests/testthat/` 단위 테스트 17개(검사 50개), `scripts/session_info.R` 환경 기록, `main.R` C 로캘 오류 수정 | 요구사항, 테스트·검증, 코드 구조, 재현성 |
| v2 (리뷰 반영) | **기술통계**: 3번 반복되던 요약 → `summarise_by_dm()`, 비율 CI Wald → Wilson(`rate_table()`), 직접 적은 숫자(572명·n=394 등) 코드로 계산, 색 의미 통일, 모든 그림 파일 저장, DiaBD 성별 분리·카이제곱/피셔·Cramér's V, 제안 1~8(위험요인 개수, BMI 구간 3개 데이터, 연령×BMI 히트맵, 단계별 비율, 상대위험, SMD, 임상 기준선, 결측 패턴). **가설검정**: 단독 실행 가능, 동점 보정 r + 방향 있는 r_rb, 당뇨 가능성 배수 단위 환산(BMI 5·혈압 10 mmHg 등), 모든 p값 BH 통일, n·CI 오차막대, ANOVA·Tukey·Kruskal, 추세 검정, 상관, BMI×연령 상호작용, 3개 데이터 공통표. **모델링**: 팀 정리본(실행 오류 수정·중복 제거) + Random Forest, prior 보정 결정트리, GBM·순위 평균 앙상블, 재현율 80% 공통 규칙 비교표, 확률 보정 확인, **Test 최종 평가**. 공통 함수 단위 테스트 추가(총 테스트 30개). 이 단계의 분석·모델링 코드는 이후 아래 파트별 최종본으로 교체되었고 PR #2 기록에 남아 있다 | 알고리즘·자료구조, 테스트·검증, 요구사항, 가독성, 문서화 |

### 통계분석 파트 단계별 이력 (통계 담당)

통계 담당이 EDA → 가설검정 → 상관분석 순서로 단계적으로 진행한 최종본이다. 위 리뷰 단계(v1·v2)의 분석 코드는 이 파일들로 교체되었고, 이전 리뷰 반영본은 Git 기록(PR #2)에 남아 있다.

| 단계 | 파일 | 내용 | 주요 산출물 (`results/`) |
|---|---|---|---|
| 통계 v1 — EDA | `R/analysis_descriptive.R` | 세 데이터셋 당뇨 여부별 요약(평균·중앙값·사분위·0 비율), 연령대별 유병률, 이진 위험요인 비교와 시각화 | `tables/*_summary_by_diabetes.csv`, `*_age_diabetes_rate.csv`, `brfss_binary_diff.csv`, `mendeley_binary_rate_ci.csv`, `plots/eda_*.png`(11개) |
| 통계 v2 — 가설검정 | `R/analysis_hypothesis.R` | 단독 실행 가능. 연속형(정규성·등분산에 따라 t/Welch/Wilcoxon, 효과크기 r)·이진형(카이제곱/피셔, 당뇨 가능성 배수) 검정 함수, 연령·성별을 감안한 당뇨 가능성 배수, BH 보정, 표·그림에 한 문장 결론 자동 삽입, ANOVA·Tukey, 연령 추세 검정, BMI×연령 상호작용, 세 데이터 공통표 | `tables/*_practical_*.csv`, `common_summary_3datasets.csv`, `plots/1_*~3_*.png`, `add1·2·4_*.png` |
| 통계 v3 — 상관분석 | `R/analysis_correlation.R` | Pearson·Spearman 상관행렬과 당뇨와의 상관 순위(Pima는 결측 때문에 쌍별 가용 인원 사용), VIF 다중공선성(Pima는 인슐린·피부두께 제외 724명), 설명변수 고상관 쌍(\|ρ\| ≥ 0.5), DiaBD 키·체중 제거 전후 VIF, 세 데이터 공통 변수 상관 비교, DiaBD 가족력 통합, BRFSS 범주형 투입 시 GVIF, 상관·모델 중요도·가설검정 교차 확인과 결론 문장 | `tables/*_cor_target.csv`, `*_vif.csv`, `all_datasets_high_cor_pairs.csv`, `mendeley_vif_before_after.csv`, `cor_target_3datasets_common.csv`, `brfss_gvif_factor_model.csv`, `brfss_cor_vs_model_crosscheck.csv`, `cor_final_summary_sentences.csv`, `plots/*_corrplot.png`, `*_pheatmap.png`, `cor_high_pairs_summary.png`, `cor_target_3datasets.png`, `brfss_gvif_factor.png` |

### 모델링 파트 (모델 담당)

모델 담당 최종본(LR·DT·RF·앙상블·시각화 5개 파일)을 정리했다. 네 파일에 똑같이 있던 패키지·데이터 불러오기·factor 변환·Fit/Validation 그룹 분할·평가 함수·임계값 탐색·비교 그림은 `R/modeling_common.R` 하나로 모으고, 각 모델 파일은 실험 흐름만 남겼다 (약 3,800줄 → 790줄). 실험 번호와 팀이 고른 하이퍼파라미터는 그대로 두었다.

| 파일 | 실험 | 최종 선택 (Validation 기준) |
|---|---|---|
| `R/modeling_logistic.R` | LR-01 기본 → LR-02 F1 최대 임계값 → LR-03 PR 균형 → LR-04-A 고정 임계값 → LR-04-B/C 다항항 → LR-05 BMI 스플라인 | LR + BMI², 임계값 0.27 (F1 최대 0.22와 PR 균형 0.32의 중간, 코드로 계산) |
| `R/modeling_tree.R` | DT-01 기본 → DT-02/03 cp → DT-04 maxdepth → DT-05 minsplit → DT-06 minbucket → DT-07 임계값 → DT-08 사전확률 50:50 | cp 0.0001, depth 10, minsplit 200, minbucket 50, 임계값 0.23 |
| `R/modeling_rf.R` | RF-01 기본 → RF-02 ntree → RF-03 mtry → RF-04 nodesize → RF-05 maxnodes → RF-06 임계값 | ntree 200, mtry 4, nodesize 20, 임계값 0.16 |
| `R/modeling_ensemble.R` | ENS-01 개별 모델과 LR + DT + RF 소프트 보팅 → ENS-02 두 모델 조합 비교 | LR + RF 평균, 임계값 0.18 (F1 최대) |
| `R/modeling_visualization.R` | 모델별 개발 과정 그림 → Test 평가 (TEST-01 선정 임계값 / TEST-02 0.50 / TEST-03 재현율 80%) → Validation vs Test | 그림 `results/plots/model_*.png` |

Test(74,715명)에는 Validation에서 고른 임계값을 한 번만 적용했다 (TEST-01, 선정 임계값).

| 모델 (임계값) | Test ROC-AUC | PR-AUC | 재현율 | 정밀도 | F1 |
|---|---:|---:|---:|---:|---:|
| LR + BMI² (0.27) | 0.832 | 0.442 | 54.1% | 42.6% | 0.476 |
| Decision Tree (0.23) | 0.798 | 0.398 | 48.0% | 41.8% | 0.447 |
| Random Forest (0.16) | 0.813 | 0.429 | 57.0% | 40.0% | 0.470 |
| **앙상블 LR + RF (0.18)** | **0.833** | **0.445** | 61.6% | 39.1% | **0.479** |

재현율 80% 임계값(TEST-03)에서는 네 모델 모두 Test 재현율 79~80%, 정밀도 28~32%다 (앙상블 정밀도 31.5%).

랜덤포레스트 학습(약 5분)은 예측 확률을 `results/models/cache/`에 저장해 두 번째 실행부터 재사용한다. 다시 학습하려면 `MODEL_CACHE=0`을 붙인다.

### 주요 결과 (현재 코드로 실행해 확인)

| 구분 | 결과 |
|---|---|
| 연령·성별을 감안한 당뇨 가능성 (BRFSS, 통계 v2) | 고혈압이 있으면 약 4.1배 (3.99~4.21), BMI가 5 오르면 약 1.61배 |
| BMI×연령 상호작용 (BRFSS, 통계 v2) | 우도비검정 p < 0.001. BMI가 5 오를 때 당뇨 가능성: 18-44세 약 1.43배 / 45-64세 약 1.58배 / 65세 이상 약 1.66배 (나이가 많을수록 BMI 영향이 큼) |
| 당뇨 여부에 따른 차이가 가장 큰 지표 (통계 v2, 효과크기 r) | Pima 2시간 경구당부하 혈당 r = 0.48 (중앙값 107 → 140), BRFSS 주관적 건강상태 r = 0.28, DiaBD 혈당 r = 0.19 |
| **Test 최종 (앙상블 LR + RF, 임계값 0.18)** | ROC-AUC 0.833, PR-AUC 0.445, 재현율 61.6%, 정밀도 39.1%, F1 0.479 (위 모델링 표) |

v1·v2 리뷰 단계에서 냈던 결과(위험요인 개수별 유병률, GBM 비교 등)는 이전 코드 기준이라 PR #2 기록에만 남긴다.

"당뇨 가능성 배수"는 로지스틱 회귀 계수를 지수 변환한 값이다. 나이·성별 등 함께 넣은 조건이 같을 때, 해당 요인이 있거나 1단위(BMI는 5) 늘면 당뇨 가능성이 몇 배가 되는지로 읽는다. 1보다 크면 위험 쪽, 1보다 작으면 보호 쪽이다.

**한계**: 모델 종류를 바꿔도 ROC-AUC가 0.83~0.84에서 멈춘다. BRFSS 설문 변수에 혈당 같은 검사 수치가 없기 때문이며, 검사 수치가 있는 데이터 추가가 다음 단계다. 모든 결과는 단면 관찰 자료의 연관성이며 인과나 미래 발병 예측이 아니다.

