# 모델링 (모델 담당) — BRFSS 기준 모델
# 저장소 루트에서: source("R/modeling.R")
# 평가 기준: docs/data_analysis.md 5절. 분할은 다시 하지 않고 고정 split 열을 쓴다.
# 결과 표·그림은 results/ 에 저장한다 (Git에 올라가지 않음).

source("config/db_connect.R")

brfss <- read_ready("brfss_ready")        # DB 대신 CSV: read_ready("brfss_ready", from = "csv")
parts <- split_ready(brfss)               # split, is_duplicate 열 제거
train <- parts$train
test  <- parts$test
stopifnot(nrow(train) == 174334L, nrow(test) == 74715L)

train$diabetes <- factor(train$diabetes, levels = c(0, 1))
test$diabetes  <- factor(test$diabetes,  levels = c(0, 1))

dir.create("results", showWarnings = FALSE)

# TODO(모델 담당)
# 1. 로지스틱 회귀: glm(diabetes ~ ., data = train, family = binomial)
# 2. 의사결정트리: rpart::rpart(diabetes ~ ., data = train, method = "class")
# 3. 랜덤포레스트: randomForest::randomForest(diabetes ~ ., data = train)
# 4. 고정 test에서 PR-AUC·ROC-AUC는 양성(1) 예측 확률로 계산한다.
# 5. train에서 정한 임계값으로 test의 혼동행렬·재현율·정밀도·F1을 계산하고 양성 건수를 함께 보고한다.
# 대치·변환·임계값은 train에서만 정한다.
