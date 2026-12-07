# 원본 데이터 출처와 라이선스

이 폴더의 CSV 3개는 외부에서 받은 공개 데이터이며, 저작권은 각 원 저작자에게 있다. 이 저장소의 코드와 문서에 대한 권리는 이 데이터에 적용되지 않는다. 데이터를 다시 쓰려면 아래 원 배포처의 조건을 따른다.

확인일: 2026-12-07. 파일은 받은 그대로 두었고 수정하지 않았다. 분석에 쓰는 가공본(`data/processed/`)은 `R/prepare_ready.R`가 실행 때 만들며 Git에 올리지 않는다. 가공 규칙은 [전처리 보고서](../../docs/preprocessing_report.md)에 있다.

| 파일 | 데이터 | 원 저작자·배포처 | 라이선스 | 확인 상태 |
|---|---|---|---|---|
| `BRFSS2015-data.csv` | Diabetes Health Indicators (BRFSS 2015 가공본), 253,680행 × 22열 | 원 설문: 미국 CDC BRFSS 2015. 가공·배포: Alex Teboul (Kaggle) | Kaggle 페이지의 라이선스 미확인 | **미확인** |
| `mendeley-data.csv` | DiaBD: A Diabetes Dataset for Enhanced Risk Analysis and Research in Bangladesh, 5,288행 × 15열 | Tabia Tanzin Prama, Md Jobayer Rahman, Marzia Zaman, Farhana Sarker, Khondaker A. Mamun (Mendeley Data) | CC BY 4.0 | **확인함** |
| `pima-indians-diabetes.csv` | Pima Indians Diabetes Database, 768행 × 9열 (헤더 없음) | 원 소유: 미국 NIDDK. 기증: Vincent Sigillito. 원 배포: UCI Machine Learning Repository | 명시된 라이선스 찾지 못함 | **미확인** |

## 1. BRFSS 2015 가공본 (`BRFSS2015-data.csv`)

- 배포 페이지: <https://www.kaggle.com/datasets/alexteboul/diabetes-health-indicators-dataset> (배포 파일 중 `diabetes_012_health_indicators_BRFSS2015.csv`와 열 구성·행 수가 같아 이름만 바꾼 것으로 보임. 다운로드 기록은 없음)
- 원 설문 자료: CDC, Behavioral Risk Factor Surveillance System 2015, <https://www.cdc.gov/brfss/annual_data/annual_2015.html>
- 같은 자료의 UCI 등록: CDC Diabetes Health Indicators, <https://archive.ics.uci.edu/dataset/891>. 라이선스는 Kaggle 원 페이지를 보라고 적혀 있다.
- 라이선스: CDC 원 설문 자료는 공개 자료다([data.gov 목록](https://catalog.data.gov/dataset/cdc-behavioral-risk-factor-surveillance-system-brfss)에는 ODbL 1.0으로 표시). 이 파일은 Kaggle 가공본이므로 Kaggle 페이지의 License 항목이 적용된다. **2026-12-07 기준 그 항목을 직접 확인하지 못했다.**
- 표기: "Teboul, A. Diabetes Health Indicators Dataset. Kaggle. 원 자료: CDC BRFSS 2015."

## 2. DiaBD (`mendeley-data.csv`)

- 배포 페이지: <https://data.mendeley.com/datasets/m8cgwxs9s6/2> (버전 2, 2025-06-11 공개. 버전 1도 같은 라이선스)
- DOI: [10.17632/m8cgwxs9s6.2](https://doi.org/10.17632/m8cgwxs9s6.2)
- 원 논문: <https://pmc.ncbi.nlm.nih.gov/articles/PMC12221696/>
- 라이선스: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). 저작자 표기, 라이선스 링크, 변경 여부 표시를 지키면 재배포할 수 있다.
- 변경 여부: 원본 파일은 받은 그대로다. 분석 때 BMI 검토 6행과 혈당 2.0 미만 26행의 값을 결측으로 바꾸고 분할 열을 붙인 가공본을 만든다([전처리 보고서](../../docs/preprocessing_report.md)). 내려받은 버전(1 또는 2)은 다운로드 기록이 없어 확인하지 못했다.
- 표기: "Prama, T. T., Rahman, M. J., Zaman, M., Sarker, F., & Mamun, K. A. (2025). DiaBD: A Diabetes Dataset for Enhanced Risk Analysis and Research in Bangladesh (Version 2). Mendeley Data. https://doi.org/10.17632/m8cgwxs9s6.2. CC BY 4.0."

## 3. Pima Indians Diabetes (`pima-indians-diabetes.csv`)

- 원 소유: National Institute of Diabetes and Digestive and Kidney Diseases (NIDDK). 기증: Vincent Sigillito (Johns Hopkins APL).
- 원 배포: UCI Machine Learning Repository. R `mlbench` 문서에 따르면 지금은 UCI에서 받을 수 없다. <https://search.r-project.org/CRAN/refmans/mlbench/html/PimaIndiansDiabetes.html>
- 원 논문: Smith, J. W., Everhart, J. E., Dickson, W. C., Knowler, W. C., & Johannes, R. S. (1988). Using the ADAP learning algorithm to forecast the onset of diabetes mellitus. *Proceedings of the Symposium on Computer Applications in Medical Care*, 261–265.
- 라이선스: **명시된 라이선스를 찾지 못했다.** 교육·연구용으로 널리 재배포되는 자료지만 재배포 허락 문구는 확인되지 않았다. 이 파일을 어디서 받았는지(헤더 없는 판)도 기록이 없다.
- 변경 여부: 원본 파일은 받은 그대로다. 분석 때 측정값 5개 열의 0을 결측으로 바꾼다.

## 미확인 항목

- BRFSS 가공본의 Kaggle 라이선스
- Pima의 재배포 조건과 이 파일을 받은 곳
- DiaBD 원본의 버전(1 또는 2)

권리자가 요청하면 해당 파일을 저장소에서 내리고 배포 링크로 대신한다.
