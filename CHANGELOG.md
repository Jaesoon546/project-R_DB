# 변경 과정 및 이력

## 2026-11-30 — 실제 개발 저장소 초기화

- 공개 상태가 private으로 변경된 것을 API로 확인.
- 프로젝트 방향, 역할, SQL 중심 실행 파이프라인을 README에 기록.
- R 및 SQL 파일은 사용자 요청에 따라 빈 파일로 생성. 실행 가능한 코드는 project-framework에만 유지.
- 실제 원본 CSV 3종은 별도 로컬 압축파일에 준비되어 있으나 GitHub 업로드는 아직 미완료.
- 다음 단계: 원본 파일 등록, 실제 전처리 기준 확정 및 공용 DB 연동 검증.

## 2026-11-30 — 실제 CSV 등록 검증 및 팀 회의 자료 구성

- 사용자 업로드 후 GitHub raw CSV 3종 경로, 용량 및 Git blob SHA-1 확인. 로컬 원본으로 계산한 SHA-1과 세 파일 모두 일치.
- 로컬 CSV 전체 행 프로파일링: 컬럼, 분류 빈도, 범위, 명시적 NA, 동일 행, 0값·극단값 후보, 잠정 필터의 유지·제외 건수 계산.
- README: 단순 실행 방향 소개에서 데이터 요약, 연구 질문, 전체 파이프라인, 역할·일정 및 회의 자료 링크를 갖춘 기획 문서로 확장.
- docs/data_analysis.md: 3종 원본 변수 설명·실측 통계·통합 매핑·품질·출처 및 평가 제안.
- docs/meeting_minutes.md: 기획 회의 전 초안, 결정 사항/추천안 구분, 역할·일정·회의 후 기록란.
- R·SQL 빈 파일 및 실제 CSV는 수정하지 않음. GCP/MySQL 및 R 실행은 미검증. 실제 팀 회의 결정 및 전처리 기준은 미확정.

## 2026-11-30 — 통합 전처리 및 MySQL·R 작업 가이드

- 문헌 8종의 적용 지점, 원본별 코드 매핑, 잠정 필터 및 제외 근거를 문서화.
- 원본 Git blob을 대조하고 전체·이진 분석 CSV를 재현했으며 이전 통합본과 바이트 단위 일치를 확인.
- MySQL 테이블 DDL, 트랜잭션 첫 적재, 검증 SQL, 조회 계정용 R 검정·모델 예제를 추가.
- 공용 MySQL 및 R 실행은 미검증. 생성 CSV는 기존 정책에 따라 저장소 내 원본에서 재생성.

## 2026-11-30 — 검토 후 수정 (Claude)

- 분석본 행 수 정정: Mendeley BMI 검토 규칙에 걸리는 행은 7이 아니라 6행(키 범위 밖 3·체중 25kg 미만 4·BMI 범위 밖 4, 겹침 포함). 분석본 255,087 → 255,088, 훈련 190,502 → 190,507, 제외 합계 4,649 → 4,648. `mysql_workflow.R`의 행 수 검사가 255,087로 고정되어 있어 `load`가 멈추던 문제 수정. README·`docs/data_workflow.md` 숫자 정정.
- `prepare_data.py`: 출처별 정제 CSV와 감사 기록을 임시 폴더 대신 `data/processed/audit/`에 저장(제외 근거 추적). 생성 결과(통합 CSV 2종)는 변경 없음.
- 실행 환경: Ubuntu(WSL2)용 가상환경 설치 명령으로 교체(`python` 명령 없음, 시스템 pip 설치 오류 방지).
- 보안: `.Renviron.example`에 키 이름 작성(값 없음), `~/.Renviron` 권한 600 안내, MySQL 포트를 열지 않고 서버 내부 또는 SSH 터널로 접속하도록 가이드 추가. `.gitignore`에 `__pycache__/`, `.venv/` 추가.
- 문서: README 폴더 구조에 `scripts/`·`docs/data_workflow.md`와 빈 파일(예정) 표시, Mendeley = DiaBD 명칭 안내.
- 회의 안건 추가(`docs/meeting_minutes.md`): 분할 방식(현재 (연령대, BMI) 그룹 분할 → 층화 무작위 추천), 임계값·모델 구조, 전처리 언어. 코드는 팀 결정 전까지 그대로 둠.
- 검증: Python 두 버전 재실행, MariaDB 10.11에서 DDL·권한·확인 SQL, SQLite 연결로 R load·analyze 실행. RMariaDB → 공용 MySQL 직접 실행은 미검증.
- 공개 전환 전 확인: 커밋 작성자 이메일(개인 Gmail)을 GitHub noreply로 바꿀지, 데이터 재배포 조건.

## 2026-11-30 — 전처리를 R로 전환 (Claude)

- 사용자 결정: 전처리는 R로 하고 Python은 쓰지 않음. 학습/평가 분할은 팀 회의 후 정함.
- `R/preprocessing.R` 작성(기본 R만 사용). 이전 Python 규칙을 그대로 옮겨 출처별 정제 CSV·감사 기록(`data/processed/audit/`)과 통합 CSV 2종을 만듦. 이전 Python 결과와 통합 CSV 2종·정제 CSV 3종·Mendeley 검토 플래그의 모든 값이 같음을 확인.
- `scripts/preprocess.py`, `scripts/prepare_data.py` 삭제. 바로 앞 항목의 Python 가상환경 안내와 `.gitignore`의 `__pycache__/`, `.venv/`도 제거.
- 분할 보류에 맞춰 `split` 제거: 분석본 CSV, `diabetes_analysis_ready` 테이블(split 열·인덱스 → `(source, diabetes)` 인덱스), 적재 확인 SQL, `mysql_workflow.R` load 검사.
- `mysql_workflow.R analyze`: train/test 혼동행렬 대신 출처별 로지스틱 회귀로 연령대를 감안한 BMI 1 증가당 당뇨 가능성 배수와 95% 신뢰구간 출력.
- 회의록: 전처리 언어 R로 결정 기록, 분할 방식은 미결정 유지.
- 검증: R 전처리 실행(259,736 / 255,088행), MariaDB 10.11에서 바뀐 DDL·적재·확인 SQL, SQLite 연결로 R load·analyze 실행. RMariaDB → 공용 MySQL 직접 실행은 미검증.

## 2026-11-30 — WSL과 RStudio Server 작업 파이프라인

- SSH 터널, 개인 작업 사본 전송, 원본 전처리 및 공용 MySQL 조회 절차를 추가.
- RStudio에서 `source()`로 DB 함수만 불러올 수 있게 변경. 분석본·전체 병합본·출처별 조회 지원.
- 기존 `split` 열 등 테이블 구조 차이가 있으면 적재 전에 중단하도록 확인 단계 추가.
- R 4.5.0에서 함수 로딩, 조회 SQL·출처 매개변수, 이전 스키마 감지를 모의 연결로 확인. 실제 GCP 연결은 미검증.

## 2026-11-30 — 서버 접속·클론 오류 대응 가이드 보완

- 로컬 WSL의 GCP 접속·터널과 서버의 GitHub 인증·직접 Git 클론을 구분. 기존 사본 확인 및 `git ls-remote` 사전 점검 추가.
- 실제로 발생한 키 경로 누락, 다른 저장소 Deploy Key, `Repository not found`, 서버에서 자기 자신에게 SSH한 사례를 문서화. 전처리 후 CSV 검증에서 이어갈 절차 추가.
- 서버에서 전처리를 진행했다는 사용자 보고를 반영. 공용 DB 적재 완료 여부는 별도 확인.

## 2026-11-30 — 여덟 분석 항목을 보존하는 병합 구조

- 나이·성별·BMI·당뇨 분류·고혈압·혈당·뇌졸중·가족력 등 18열을 R 출력, MySQL DDL 및 조회에 반영했다.
- 출처가 제공하지 않는 항목은 결측으로 유지하고, 혈당 측정 구분·혈통 점수·실측 혈압을 별도 열에 보존했다.
- 운영 교체용 stage/promote, 기존 테이블 백업, 롤백 절차를 추가했다.
- R 4.5.0으로 전체·분석본을 다시 생성하고 확장본 전체 값을 대조했다. 적재·교체의 R 로직과 건수 불일치 차단은 모의 연결로 검증했다. 실제 GCP DB 교체는 미실행.

## 2026-11-30 — 출처별 분석 파일과 적재 절차

- BRFSS 원본 설명변수 21개와 DiaBD·Pima의 출처별 변수를 담은 분석 파일 3개, 비교용 공통 파일을 생성한다. 결측은 NA를 유지하고 시드 42로 타깃 층화 분할을 적용한다.
- 분석 파일 생성, 변수 설명서·전처리 보고서, 결측률·분할·양성률 그림을 저장소에서 재현한다. BRFSS에서 동일 패턴은 분할 양쪽에 걸치지 않게 배정한다.
- 새 MySQL 테이블 4개의 최초 적재 및 읽기 검증 경로를 추가했다. 기존 18열 테이블은 별도 가이드에서 관리한다.
- R 4.5.0으로 저장소 기본 경로에서 CSV를 다시 생성하고 배포본과 바이트 일치를 확인했다. DB 로더의 입력 계약과 분할 집계는 확인했으며 GCP MySQL 실행은 이 커밋에서 수행하지 않았다.

## 2026-12-01 — 분석 기준 승인 및 서버 인수인계 문서화

- BRFSS 주 분석, DiaBD·Pima 보조 분석, 공통본 출처별 비교와 시드 42의 70:30 층화 분할을 회의록과 분석 가이드에 반영했다.
- 팀원 RStudio 빠른 시작과 BRFSS 조회 대조표를 추가했다. 실제 공용 DB 적재 및 팀원 계정 조회 결과는 인수인계 후 회의록에 기록한다.

## 2026-12-01 — 저장소 구조 정리 (Claude)

- 현재 사용하지 않는 18열 병합본 경로를 `legacy/`로 분리: `scripts/mysql_workflow.R` → `legacy/mysql_workflow.R`, `sql/diabetes_integration.sql` → `legacy/diabetes_integration.sql`, `docs/data_workflow.md` → `legacy/README.md`. 스크립트 안의 경로와 문서 링크를 새 위치로 수정. `R/preprocessing.R`은 `R/prepare_ready.R`가 사용하므로 그대로 둠.
- 빈 파일 채움: `config/db_connect.R`(DB 연결, `read_ready()`, `split_ready()`), `install_packages.R`, `main.R`(전처리 전체 실행), `R/analysis.R`·`R/modeling.R`(데이터 불러오기까지 준비한 담당자용 시작 파일). 빈 `sql/test_schema.sql`은 적재 건수 확인용 `sql/check_ready.sql`로 대체.
- 팀원 조회 예제가 legacy 스크립트(`mysql_workflow.R`)에 의존하던 문제 수정 → `config/db_connect.R` 사용.
- `scripts/load_ready_mysql.R`가 DB 이름을 `diabetes_db`로 고정해 `~/.Renviron`의 `DB_NAME`을 무시하던 문제 수정(기본값은 그대로 `diabetes_db`). `.Renviron.example`에 `DB_NAME=diabetes_db` 기본값 기입.
- `docs/server_workspace.md`에서 legacy 전처리·조회 절을 `legacy/README.md`로 옮기고 개인 DB 설정 절을 새로 작성. README를 역할별 시작하기·폴더 구조·문서 목록으로 재구성.
- 검증 범위: 작업 환경에 R이 없어 R 코드는 실행하지 못했음. 경로·링크·문법은 검토로 확인. 서버에서 `Rscript main.R`와 `source("R/modeling.R")` 실행 확인 필요.

## 2026-12-06 — v1: 팀 분석 코드(리뷰 버전) 등록, 테스트·구조·재현성 보강

- 팀 분석 코드 3개를 리뷰 코멘트가 달린 상태로 등록: `R/analysis_descriptive.R`, `R/analysis_hypothesis.R`, `R/modeling.R`. TODO만 있던 `R/analysis.R`는 두 파일로 대체.

- `R/split_utils.R`: `prepare_ready.R`에 있던 층화·그룹 분할 함수를 분리하고 입력 검사 추가. 분석본 CSV 4개는 분리 전과 md5 일치.
- `tests/`: testthat 단위 테스트 17개(검사 50개). `Rscript tests/run_tests.R`.
- `scripts/session_info.R` → `docs/session_info.txt`: R·패키지 버전 기록.
- `main.R`: UTF-8이 아닌 로캘에서 `source()`가 멈추던 문제를 로캘 전환으로 수정.

## 2026-12-06 — v2: 리뷰 코멘트 반영

- `R/analysis_descriptive.R`: 요약 함수화, Wilson CI, 하드코딩 숫자 자동 계산, 색 통일, 그림 파일 저장, DiaBD 검정 추가, 리뷰 제안 1~8 구현.
- `R/analysis_hypothesis.R`: 단독 실행, 동점 보정 효과크기 r·순위이연 상관, 당뇨 가능성 배수 단위 환산, p값 BH 통일, 그림 n·CI 표시, ANOVA·추세·상관·상호작용·공통표 추가.
- `R/modeling.R`: 팀 정리본(실행 오류·중복 정리) 기반으로 RF, prior 보정 트리, GBM·앙상블, 재현율 80% 비교표, 보정 곡선, Test 최종 평가 추가. 패키지 자동 설치 제거, PRROC 대신 `R/metrics.R`의 `pr_auc()`.
- 공통 함수 `R/stats_utils.R`, `R/metrics.R`와 단위 테스트(`test-stats_utils.R`, `test-metrics.R`). 전체 테스트 30개.
- `install_packages.R`에 caret, pROC, gbm, dplyr, tidyr 추가.

## 2026-12-07 — 통계분석 파트 v1~v3 (통계 담당 최종본)

- 통계 v1 `R/analysis_descriptive.R`(EDA), v2 `R/analysis_hypothesis.R`(가설검정)를 통계 담당 업로드 파일로 교체. 이전 리뷰 반영본은 PR #2 기록에 남음.
- v2 이진 변수 결론 문장 조건의 `&&` → `&` (R 4.3 이상에서 실행 오류, 이전 버전에서는 첫 행 값만 적용).
- 통계 v3 `R/analysis_correlation.R`(상관분석·다중공선성) 추가. 진행 중이며 파일 안 `[보완 1~3]`은 통계 담당이 마무리 때 반영.
- `main.R`: `RUN_ANALYSIS=1`이면 전처리 뒤 v1 → v2 → v3 순서로 실행. `READY_FROM=csv`로 개인 CSV 사용.
- `config/db_connect.R`: `read_ready()`의 `from`을 생략하면 `READY_FROM` 환경변수(기본 db)를 따름.
- `install_packages.R`에 corrplot, pheatmap, car, PerformanceAnalytics 추가.
- 확인: R 4.3.3에서 `RUN_ANALYSIS=1 READY_FROM=csv Rscript main.R` 전체 실행 성공(약 1분, 표 25개·그림 15개). 공용 DB 경로는 미검증.

## 2026-12-07 — 통계 용어를 풀어 쓴 해석으로 변경

- 사용자 결정: 계수 지수값의 전문 용어 대신 "연령·성별을 감안해도 당뇨 가능성이 약 N배"처럼 풀어 쓴다.
- `R/analysis_hypothesis.R`: 결과표 열 이름(`연령성별_감안_당뇨가능성_배수`, `단순비교_당뇨가능성_배수`, `BMI5증가당_당뇨가능성_배수`, `배수_표기`), 자동 결론 문장, 상호작용 그림 제목·축, 주석. 표 파일 `brfss_bmi_age_interaction_or.csv` → `brfss_bmi_age_interaction.csv`. 연령·성별 보정이 없는 변수(성별 등)는 "단순 비교"로 구분해 표기.
- `R/modeling.R` 계수표 열 이름을 `당뇨가능성_배수`로 변경, `R/analysis_correlation.R` 주석 1곳, legacy 출력 문구, README·CHANGELOG 문구.
- 확인: `RUN_ANALYSIS=1 READY_FROM=csv Rscript main.R` 실행 성공(표 25개·그림 15개), 테스트 30개 통과.

## 2026-12-07 — requirements.txt로 패키지 한 번에 설치

- `requirements.txt`: 코드에서 쓰는 R 패키지 16개 목록(용도 주석 포함). 패키지 추가는 이 파일에 한 줄.
- `install_packages.R`: requirements.txt를 읽어 없는 패키지만 설치하고, RStudio에서 `source()`하면 모두 불러온다(Rscript 실행 시 설치 확인만). dplyr·ggplot2·tidyr를 마지막에 불러와 이름이 겹치는 함수(car::recode 등)보다 우선.
- `main.R`: `RUN_ANALYSIS=1`일 때 분석 전에 requirements.txt 패키지를 확인·불러옴.
- `tests/testthat/test-requirements.R`: 목록 읽기 검사, R 코드의 `library()`·`::` 패키지가 모두 requirements.txt에 있는지 검사. 전체 테스트 32개.

## 2026-12-07 — 통계 v3 상관분석 최종본, 통계 파일 주석 보완

- `R/analysis_correlation.R`: 통계 담당 최종본으로 교체([보완 1~3] 반영본). Pima 상관 pairwise·VIF 724명, 공통 변수 상관 비교, 가족력 통합, BRFSS GVIF, 교차 확인표·결론 문장 추가. 업로드 파일의 남은 가설검정 머리말과 끝의 ``` 한 줄(실행 오류)을 정리하고, 교차 확인표의 표현을 당뇨 가능성 배수로 바꿈.
- 통계 파일 3개에 파일 머리말(실행 방법·입출력·흐름)과 검정 선택 이유·지표 해석 주석 추가. 코드 동작은 그대로.
- 확인: `RUN_ANALYSIS=1 READY_FROM=csv Rscript main.R` 성공(표 29개·그림 17개), 테스트 32개 통과.

## 2026-12-07 — 발표 전 통계 코드 정리 (그림 저장, 단독 실행, 그림 문장 자동 생성)

- `R/analysis_descriptive.R`: EDA 그림 11개를 모두 `results/plots/eda_데이터셋_번호_내용.png`로 저장(`save_plot()`: 화면 출력 + 300dpi, 흰 배경).
- `R/analysis_hypothesis.R`: `library(dplyr)`, `library(ggplot2)`를 직접 불러와 `Rscript R/analysis_hypothesis.R` 단독 실행 시 멈추지 않음.
- `R/analysis_correlation.R`: 고상관 쌍 그림 부제목을 실제로 뽑힌 쌍(|ρ| ≥ 0.7)에서 자동 생성(가족력 당뇨-고혈압 0.97 등 이전 문장에 없던 쌍 반영), ρ 라벨·부제목 잘림 수정. 키·몸무게 제거 전후 VIF 그림 부제목도 결과의 최대 VIF로 생성.
- 확인: `RUN_ANALYSIS=1 READY_FROM=csv Rscript main.R` 성공(표 29개·그림 28개), 세 파일 각각 단독 실행 성공, 테스트 32개 통과.

## 2026-12-07 — 모델링 파트 4개 파일 정리

- 모델 담당 최종본(로지스틱·의사결정트리·랜덤포레스트·앙상블)을 `R/modeling_logistic.R`, `modeling_tree.R`, `modeling_rf.R`, `modeling_ensemble.R`로 등록하고 이전 `R/modeling.R`(PR #2)를 대체.
- 중복 코드(패키지·데이터·factor 변환·그룹 분할·평가 함수·임계값 탐색·비교 그림)를 `R/modeling_common.R`로 분리. 평가는 `R/metrics.R`를 사용해 pROC·PRROC·gbm 의존성 제거.
- 새 R 세션 실행 오류 수정: 평가 함수 정의 순서, 미정의 객체, LR-03·임계값 블록 중복, DT-01·02 평가 누락, RF-05 후보 미정의, 앙상블 입력 확률 미정의, 결과 폴더.
- `main.R`에 `RUN_MODELING=1` 추가 (LR → DT → RF → 앙상블·Test 최종 평가). 공통 함수 단위 테스트 5개 추가.

## 2026-12-07 — 모델링 시각화·Test 최종 평가 정리

- 모델 담당 최종 평가 코드를 `R/modeling_visualization.R`로 등록 (모델별 개발 과정 그림, TEST-01~03, Validation vs Test).
- 팀 최종안에 맞춰 최종 앙상블을 LR + RF(F1 최대 임계값)로 변경. PR #8에서 추가했던 LR + DT + RF 최종 앙상블·ENS-03은 삭제.
- 그림 함수 2개는 공통 파일 함수(`plot_model_steps`, `plot_metric_lines`)로 대체, 저장 위치 `results/plots/model_*.png`. Test 예측은 각 모델이 저장한 `results/models/*_final.rds` 사용.

## 2026-12-07 — RF-05 maxnodes 후보 팀 정의로 변경 (PR #9)

- `R/modeling_rf.R`: maxnodes 후보를 팀 정의(nodesize 20 모델 리프 수 중앙값 × 0.25 / 0.5 → 1337, 2674)로 계산. 최종 랜덤포레스트 선택은 그대로.

## 2026-12-07 — 발표 전 최종 점검 (PR #11, #12)

- 가설검정 그림 흰 배경·부제목 줄바꿈, `R/stats_utils.R`의 `save_plot()` 저장 위치를 `results/plots/`로 통일.
- `docs/figures_index.md`: 전체 실행으로 만들어지는 그림 55개·표 44개 목록과 발표용 ★ 표시.
- `R/plot_ready.R`: 서버 R에서 `legend(border = NA)`가 'argument 7 matches multiple formal arguments' 오류를 내 `pch = 15` 범례로 변경(PR #12).
- 확인: 공용 서버에서 공용 DB 기본 설정으로 `RUN_ANALYSIS=1 RUN_MODELING=1 Rscript main.R` 전체 정상 작동(사용자 확인).

## 2026-12-07 — 제출 전 저장소 정리

- README: 실행 환경변수 표(`RUN_ANALYSIS`, `RUN_MODELING`, `READY_FROM`, `MODEL_CACHE`), 공용 DB 전체 실행 명령, 산출물 목록 링크 추가. 이전 코드(PR #2) 기준이던 "v2 주요 결과"를 현재 코드로 다시 확인한 "주요 결과"로 교체. 가설검정 파일이 단독 실행되지 않는다는 옛 문장 수정.
- `R/metrics.R`, `R/stats_utils.R`: 파일 머리말의 사용처를 실제와 맞춤(주석만 변경).
- `scripts/session_info.R`: 기록할 패키지를 `requirements.txt`에서 읽도록 변경(옛 목록에 남은 gbm·pROC 제거). `docs/session_info.txt`는 공용 서버에서 다시 실행해 갱신.
- `docs/server_workspace.md`: 예시 프롬프트의 실제 계정명을 일반 표기로 변경. `.gitignore`에 OS 임시 파일 추가.
- 확인: `Rscript main.R` 전처리 재현(분석본 CSV·보고서 동일), `Rscript tests/run_tests.R` 통과(DB 접속 검사 1개는 RMariaDB 없는 환경이라 건너뜀). 분석·모델링 코드 동작은 바꾸지 않음.

## 2026-12-07 — 전처리 그림에서 common 제외

- `R/plot_ready.R`, `docs/figures/ready_preprocessing.png`: 통계·모델링에서 쓰지 않는 `common_ready`를 그림(건수·양성률·결측)에서 뺌. `common_ready` 생성·DB 적재·테스트는 그대로.

## 2026-12-07 — 그림 저장 위치 확인

- 화면에만 그려지던 Pima 산점도 행렬(`chart.Correlation`)을 `results/plots/pima_scatter_matrix.png`로도 저장. 나머지 그림은 모두 `results/plots/`에 저장되고 있음을 확인.
- `main.R`: 실행 끝에 `results/plots`, `results/tables`, `results/models`의 파일 수와 전체 경로 출력. README에 `results/`가 실행 시 저장소 루트 아래에 생긴다는 설명 추가.

## 2026-12-07 — 공용 서버 실행 환경 기록

- `docs/session_info.txt`: 공용 서버에서 `Rscript scripts/session_info.R`로 기록한 환경(R 4.6.2, requirements.txt 패키지 14개 버전)으로 교체. 옛 gbm·pROC 줄 제거.
- `docs/preprocessing_report.md`: 검증 환경 R 버전을 4.6.2(공용 서버)로 맞춤.

## 2026-12-07 — 원본 데이터 출처·라이선스 표기

- `data/raw/README.md` 추가: 원본 CSV 3개의 원 저작자, 배포 링크, DOI, 라이선스, 변경 여부, 미확인 항목.
- README에 데이터 출처 표 추가, `docs/data_analysis.md`의 "라이선스 확인 필요" 문구를 확인 결과로 교체. DiaBD는 CC BY 4.0 확인, BRFSS 가공본(Kaggle)과 Pima의 재배포 조건은 미확인.

## 2026-12-07 — 제출용 그림 파트별 폴더

- `docs/figures/1_preprocessing`~`5_modeling`: 전체 실행(`RUN_ANALYSIS=1 RUN_MODELING=1 READY_FROM=csv`) 그림 53개(전처리 1 포함)를 파트별로 정리해 저장소에 포함. 이 실행의 Test 앙상블 ROC-AUC 0.833, PR-AUC 0.445, F1 0.479 (기존과 동일).
- 트리 구조 그림 3개와 Pima 산점도 행렬은 실행 환경에 rpart.plot·PerformanceAnalytics가 없어 제외. 공용 서버에서 `scripts/collect_figures.R`로 채움.
- `scripts/collect_figures.R`: `results/plots/` 그림을 파일 이름 규칙으로 파트별 폴더에 복사.

## 2026-12-07 — 최종 제출 정리

- `docs/reports/`: 담당별 보고서 3개(통계분석·모델링·DB·통합) 추가, README "제출물" 표에서 연결. 저장소 공개본에서는 팀원 이름을 가림(김○○, 박○○). 통계·모델링 보고서의 해석 표현을 "당뇨 가능성 배수" 표현으로 통일(서식 유지).
- `docs/figures/`: 서버 그림 교체 커밋(a407912)에서 서버 `results/plots/`에 없던 그림 39개가 함께 지워져, 이전 실행본으로 복구(서버 실행본 12개는 유지).
- `scripts/collect_figures.R`: 폴더의 기존 그림을 지우지 않고 있는 그림만 덮어쓰도록 변경. `results/plots/`에 없어 복사하지 못한 그림 목록을 출력.
- CHANGELOG 옛 기록의 영문 용어 표기 정리.
