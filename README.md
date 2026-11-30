# 당뇨병 데이터 분석 프로젝트

BRFSS 2015를 주 분석 자료로, DiaBD와 Pima를 보조 자료로 사용한다. 출처별 설명변수와 측정 정의를 유지하고 공통 변수만 별도의 비교용 파일로 만든다. 모델 평가는 각 자료에 기록된 약 70:30의 층화 분할(시드 42)을 사용한다.

| 분석 파일과 MySQL 테이블 | 행 × 열 | 용도 |
|---|---:|---|
| `brfss_ready` | 249,049 × 24 | 원본 설명변수 21개 기반 주 분석 |
| `mendeley_ready` | 5,288 × 16 | DiaBD의 병력과 임상 수치 분석 |
| `pima_ready` | 768 × 10 | Pima 측정 변수 분석 |
| `common_ready` | 255,105 × 6 | 연령대·성별·BMI·당뇨 라벨·출처 비교 및 분할 |

기존 18열 병합본의 생성·조회·교체 절차는 [기존 병합본 가이드](docs/data_workflow.md)에 있다. 위 네 파일에는 별도의 출처별 분할이 있으며 기존 테이블과 함께 관리한다.

## 팀원 RStudio 조회

[서버 빠른 시작](docs/server_workspace.md#팀원-빠른-시작)에서 로컬 SSH 터널을 열고 본인 계정으로 서버 RStudio에 로그인한다. MySQL 조회 계정으로 `diabetes_db`의 `brfss_ready`를 불러와 249,049행 × 24열과 train 174,334행, test 74,715행을 확인한다. 네 테이블의 적재 상태는 DB 담당이 확인한다.

## 재현과 서버 작업

서버에서 클론한 저장소 루트에서 실행한다.

```bash
Rscript R/prepare_ready.R
Rscript R/plot_ready.R
```

CSV와 생성 보고서는 `data/processed/ready/`에 저장된다. 서버에서는 [DB 적재·확인·RStudio 조회](docs/ready_workflow.md#서버에서-적재하고-rstudio에서-읽기)를 따른다. 이미 서버에 생성된 테이블은 읽기 검증 모드로 확인할 수 있다.

| 문서 | 내용 |
|---|---|
| [전처리 근거와 실행 가이드](docs/ready_workflow.md) | 규칙의 이유, 결측과 누수 해석, 환경별 명령 |
| [분석 가이드](docs/data_analysis.md) | 주 분석과 보조 분석, 고정 분할, 통계·모델 평가 기준 |
| [변수 설명서](docs/codebook.md) | 변수별 단위와 코드, 결측 건수·비율 |
| [전처리 보고서](docs/preprocessing_report.md) | 전후 행 수, 이상값·중복 처리, 타깃 비율과 분할 |
| [서버 접속](docs/server_workspace.md) | WSL 터널, 서버 Git 클론과 인증 오류 대응 |
| [회의록](docs/meeting_minutes.md) · [변경 이력](CHANGELOG.md) | 팀 결정, 검증 범위와 진행 기록 |

## 전처리 결과 시각화

![파일별 학습·평가 건수와 당뇨 양성률, 변수별 결측률](docs/figures/ready_preprocessing.png)

위쪽은 파일별 학습·평가 건수와 당뇨 양성률이다. 아래쪽은 각 파일 전체 행을 분모로 계산한 결측률이다. Pima 인슐린은 48.70% 결측으로 모델 제외 권장 기준인 30%를 넘었다.
