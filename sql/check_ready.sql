-- 분석본 4개 테이블 적재 확인 (HeidiSQL 등에서 조회 계정으로 실행)
-- 실행 전에 적재에 사용한 DB_NAME과 같은 스키마를 선택한다 (기본값 diabetes_db).
-- 첫 결과의 active_schema가 DB_NAME과 일치하는지 확인한다.
-- 기대값 (split, diabetes = 0 / 1)
--   brfss_ready     train 149,592 / 24,742   test 64,111 / 10,604   합계 249,049
--   mendeley_ready  train   3,462 /    239   test  1,484 /    103   합계   5,288
--   pima_ready      train     350 /    188   test    150 /     80   합계     768
--   common_ready    train 153,404 / 25,169   test 65,745 / 10,787   합계 255,105
SELECT DATABASE() AS active_schema;

SELECT 'brfss_ready' AS table_name, split, diabetes, COUNT(*) AS n
FROM brfss_ready GROUP BY split, diabetes
UNION ALL
SELECT 'mendeley_ready', split, diabetes, COUNT(*)
FROM mendeley_ready GROUP BY split, diabetes
UNION ALL
SELECT 'pima_ready', split, diabetes, COUNT(*)
FROM pima_ready GROUP BY split, diabetes
UNION ALL
SELECT 'common_ready', split, diabetes, COUNT(*)
FROM common_ready GROUP BY split, diabetes
ORDER BY table_name, split, diabetes;
