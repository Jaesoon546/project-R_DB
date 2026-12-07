# 산출물 목록 (그림·표)

`RUN_ANALYSIS=1 RUN_MODELING=1 Rscript main.R` 한 번으로 아래 파일이 모두 만들어진다.
그림은 `results/plots/`, 표는 `results/tables/`, 모델은 `results/models/`에 저장된다 (전처리 그림만 `docs/figures/`).
`results/`는 Git에 올리지 않으므로, **제출용 그림은 `docs/figures/` 아래 파트별 폴더**(`1_preprocessing`, `2_eda`, `3_hypothesis`, `4_correlation`, `5_modeling`)에 모아 저장소에 넣었다.
다시 실행한 뒤에는 `Rscript scripts/collect_figures.R`로 `results/plots/`의 그림을 같은 폴더 구조로 다시 복사한다.
현재 폴더의 그림은 2026-12-07 실행본이다. 가설검정 그림 4개(`1_`~`3_`)와 상관분석 그림 8개(corrplot·pheatmap·고상관 쌍·VIF 전후)는 공용 서버 실행본이고, 나머지는 같은 코드를 개인 CSV로 실행한 그림이다(결과 수치 동일). 트리 구조 그림 3개(`dt_01_baseline_tree`, `dt_02_cp0.001_tree`, `dt_final_tree`)와 `pima_scatter_matrix`는 이 실행 환경에 rpart.plot·PerformanceAnalytics가 없어 공용 서버 결과와 모양이 달라 넣지 않았다. 공용 서버에서 `collect_figures.R`을 실행하면 채워진다.

**발표** 열: ★ = 발표 슬라이드에 바로 쓰기 좋은 그림, ☆ = 보조 슬라이드·부록용, 빈칸 = 확인용.
그림 56개 + 전처리 1개, 표 44개 (2026-12-07 개인 CSV로 실행해 확인).

## 1. 전처리 (`R/prepare_ready.R`, `R/plot_ready.R`) → `docs/figures/1_preprocessing/`

| 파일 | 내용 | 발표 |
|---|---|---|
| `docs/figures/ready_preprocessing.png` | 파일별 학습·평가 건수, 당뇨 양성률, 변수별 결측률 | ★ |
| `data/processed/ready/*.csv` | 분석본 4개 (BRFSS·Mendeley·Pima 학습/평가). 공용 DB 적재 원본 | |
| `data/processed/ready/codebook.md`, `preprocessing_report.md` | 변수 설명서, 전처리 점검 보고서 | |

## 2. EDA — 통계 v1 (`R/analysis_descriptive.R`) → `docs/figures/2_eda/`

| 파일 | 내용 | 발표 |
|---|---|---|
| `eda_brfss_1_bmi.png` | BRFSS 당뇨 여부별 BMI 분포 비교 | ☆ |
| `eda_brfss_2_age_sex.png` | BRFSS 연령대·성별 당뇨 진단 비율 | ★ |
| `eda_brfss_3_risk_dumbbell.png` | BRFSS 위험요인별 해당/미해당 집단의 당뇨 비율 차이 (덤벨) | ★ |
| `eda_mendeley_1_bmi.png` | Mendeley(DiaBD) 당뇨 여부별 BMI 분포 | |
| `eda_mendeley_2_age.png` | Mendeley 연령대별 당뇨 비율 | |
| `eda_mendeley_3_risk_ci.png` | Mendeley 가족력·기저질환·성별 당뇨 비율과 95% 신뢰구간 | ★ |
| `eda_mendeley_4_glucose.png` | Mendeley 당뇨 여부별 무작위 혈당 분포 | ☆ |
| `eda_pima_1_bmi.png` | Pima 당뇨 여부별 BMI 분포 | |
| `eda_pima_2_age.png` | Pima 연령대별 당뇨 비율 | |
| `eda_pima_3_clinical.png` | Pima 주요 임상·가족력 지표별 분포 비교 | ☆ |
| `eda_pima_4_glucose_ogtt.png` | Pima 당뇨 여부별 2시간 경구당부하 혈당 분포 | ☆ |
| `brfss_summary_by_diabetes.csv`, `mendeley_summary_by_diabetes.csv`, `pima_summary_by_diabetes.csv` | 데이터셋별 당뇨/비당뇨 기술통계 (평균·표준편차 등) | 표 |
| `brfss_age_diabetes_rate.csv`, `mendeley_age_diabetes_rate.csv`, `pima_age_diabetes_rate.csv` | 연령대별 당뇨 비율 | |
| `brfss_binary_diff.csv` | BRFSS 이진 위험요인별 당뇨 비율 차이 (덤벨 그림 원자료) | |
| `mendeley_binary_rate_ci.csv` | Mendeley 이진 요인별 당뇨 비율·신뢰구간 | |

## 3. 가설검정 — 통계 v2 (`R/analysis_hypothesis.R`) → `docs/figures/3_hypothesis/`

| 파일 | 내용 | 발표 |
|---|---|---|
| `1_brfss_highbp_barplot.png` | BRFSS 고혈압 여부별 당뇨 유병률, 연령·성별 감안 당뇨 가능성 배수 | ★ |
| `2_1_mendeley_glucose_boxplot.png` | Mendeley 당뇨 여부별 혈당 분포 (중앙값·평균) | ★ |
| `2_2_mendeley_family_barplot.png` | Mendeley 가족력 여부별 당뇨 유병률 | ☆ |
| `3_pima_glucose_boxplot.png` | Pima 당뇨 여부별 경구포도당 분포 | ☆ |
| `add1_brfss_anova_genhlth_bmi.png` | BRFSS 주관적 건강상태(1~5)별 BMI 차이 (ANOVA·Tukey) | ☆ |
| `add2_brfss_age_trend.png` | BRFSS 연령 구간 증가에 따른 당뇨 유병률 추세 | ★ |
| `add4_brfss_bmi_age_interaction.png` | 연령대별로 BMI 5 증가 시 당뇨 가능성 배수 비교 (상호작용) | ☆ |
| `brfss_practical_numeric.csv`, `mendeley_practical_numeric.csv`, `pima_practical_numeric.csv` | 연속형 변수 검정 결과 (추천 검정, p값, 효과크기) | 표 |
| `brfss_practical_binary.csv`, `mendeley_practical_binary.csv` | 이진 변수 검정 결과 (카이제곱, Cramér's V, 감안 당뇨 가능성 배수) | 표 |
| `common_summary_3datasets.csv` | 세 데이터셋 공통 변수 검정 결과 한 표로 요약 | ★ 표 |
| `brfss_anova_tukey_genhlth_bmi.csv` | 건강상태 단계 간 BMI 사후검정 | |
| `brfss_age_trend_summary.csv` | 연령 구간별 유병률 (추세 그림 원자료) | |
| `brfss_bmi_age_interaction.csv` | 연령대별 BMI 효과 (상호작용 그림 원자료) | |

## 4. 상관분석·다중공선성 — 통계 v3 (`R/analysis_correlation.R`) → `docs/figures/4_correlation/`

| 파일 | 내용 | 발표 |
|---|---|---|
| `brfss_corrplot.png`, `mendeley_corrplot.png`, `pima_corrplot.png` | 데이터셋별 Spearman 상관행렬 | ☆ (하나만) |
| `brfss_pheatmap.png`, `mendeley_pheatmap.png`, `pima_pheatmap.png` | 변수 군집 히트맵 (비슷하게 움직이는 변수 묶음) | |
| `pima_scatter_matrix.png` | Pima 혈당·BMI·나이·임신 횟수·인슐린 산점도 행렬 (결측 없는 392명) | |
| `cor_high_pairs_summary.png` | 독립변수 간 고상관 쌍(\|ρ\| ≥ 0.5) 비교 | ★ |
| `mendeley_vif_before_after.png` | Mendeley height·weight 제거 전후 VIF 비교 | ★ |
| `cor_target_3datasets.png` | 같은 변수의 당뇨 상관 크기가 데이터셋마다 다름 | ★ |
| `brfss_gvif_factor.png` | BRFSS 모델링 조건(factor) 그대로 GVIF 검증 | ☆ |
| `*_cor_target.csv` (3개) | 데이터셋별 변수와 당뇨의 상관계수 | |
| `*_vif.csv` (3개), `mendeley_vif_before_after.csv`, `brfss_gvif_factor_model.csv` | 다중공선성 수치 | |
| `all_datasets_high_cor_pairs.csv` | 고상관 쌍 목록 | |
| `cor_target_3datasets_common.csv` | 공통 지표 상관 비교 (그림 원자료) | |
| `brfss_cor_vs_model_crosscheck.csv` | 상관 결과와 모델 계수 방향 대조 | ☆ 표 |
| `cor_final_summary_sentences.csv` | 상관분석 결론 문장 모음 (발표 문구로 활용) | ★ 문구 |

## 5. 모델링 (`R/modeling_*.R`) → `docs/figures/5_modeling/`

### 로지스틱 회귀 (LR)
| 파일 | 내용 | 발표 |
|---|---|---|
| `lr_threshold_curve.png` | 임계값별 Accuracy·Recall·Precision·F1, 선정 임계값 0.27 표시 | ☆ |
| `lr_threshold_compare.png` | 기본 0.5 vs 선정 임계값 성능 비교 | |
| `lr_final_comparison.png` | LR 5개 구조 최종 성능 비교 | ☆ |
| `lr_coefficients.csv` | 계수·당뇨 가능성 배수·신뢰구간 | ★ 표 |
| `lr_structure_comparison.csv`, `lr_final_5model_comparison.csv` | 구조별 성능 | |

### 의사결정트리 (DT)
| 파일 | 내용 | 발표 |
|---|---|---|
| `dt_01_baseline_tree.png` | 기본 설정 트리 (분할 없음, 뿌리만 남음) | |
| `dt_02_cp0.001_tree.png` | CP 0.001 트리 구조 | ☆ |
| `dt_04_maxdepth.png`, `dt_05_minsplit.png`, `dt_06_minbucket.png` | 하이퍼파라미터별 성능 변화 | |
| `dt_07_threshold_curve.png` | 임계값별 성능, 선정 0.23 | |
| `dt_08_final_comparison.png` | 임계값·사전확률 조합 비교 | |
| `dt_final_tree.png` | 최종 트리 (depth 10, minbucket 50) | ☆ (가지가 많아 확대 필요) |
| `dt_tuning_path.csv`, `dt_minbucket_comparison.csv`, `dt_final_comparison.csv` | 튜닝 경로·비교표 | |

### 랜덤포레스트 (RF)
| 파일 | 내용 | 발표 |
|---|---|---|
| `rf_02_ntree.png`, `rf_04_nodesize.png` | 트리 수·노드 크기별 성능 | |
| `rf_06_threshold_curve.png` | 임계값별 성능, 선정 0.16 | |
| `rf_06_final_comparison.png` | 임계값 비교 | |
| `rf_tuning_comparison.csv`, `rf_final_comparison.csv` | 튜닝·최종 비교표 | |

### 앙상블·최종 평가
| 파일 | 내용 | 발표 |
|---|---|---|
| `ens_threshold_curve.png` | LR+RF 앙상블 임계값별 성능, 선정 0.18 | ☆ |
| `model_lr_development.png` / `_v2.png` | LR 개발 단계별 성능 (v1 = 단계 흐름, v2 = 지표별 선) | ★ (택1) |
| `model_dt_development.png` / `_v2.png` | DT 개발 단계별 성능 | ★ (택1) |
| `model_rf_development.png` / `_v2.png` | RF 개발 단계별 성능 | ★ (택1) |
| `model_ensemble_development.png` / `_v2.png` | 앙상블 조합 비교 | ★ (택1) |
| `model_test_final.png` / `_v2.png` | Test 최종 성능 (LR·DT·RF·앙상블, 선정 임계값) | ★ (택1) |
| `model_validation_vs_test.png` | Validation vs Test 성능 비교 (과적합 점검) | ★ |
| `test_final_evaluation.csv` | Test 성능 전체표 (선정 / 0.5 / 재현율 80% 임계값) | ★ 표 |
| `model_*_development.csv` (4개), `ens_combination_comparison.csv`, `model_validation_vs_test.csv` | 그림 원자료 | |
| `results/models/*_final.rds`, `results/models/cache/` | 최종 모델, 랜덤포레스트 확률 캐시 | |

참고: 2026-12-07 개인 CSV 실행 기준 Test 앙상블 ROC-AUC 0.833, PR-AUC 0.445, F1 0.479, 재현율 0.616 (임계값 0.18).
