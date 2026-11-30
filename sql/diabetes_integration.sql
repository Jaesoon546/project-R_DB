-- For a new installation. Use Rscript scripts/mysql_workflow.R stage to replace existing tables.
CREATE TABLE IF NOT EXISTS diabetes_merged_all (
    source VARCHAR(16) NOT NULL,
    source_row INT UNSIGNED NOT NULL,
    age_group TINYINT UNSIGNED NOT NULL,
    bmi DOUBLE NULL,
    source_diabetes_status TINYINT UNSIGNED NOT NULL,
    diabetes TINYINT UNSIGNED NULL,
    age_years TINYINT UNSIGNED NULL,
    sex VARCHAR(6) NOT NULL,
    hypertension TINYINT UNSIGNED NULL,
    glucose DOUBLE NULL,
    glucose_measure VARCHAR(16) NULL,
    stroke TINYINT UNSIGNED NULL,
    family_diabetes TINYINT UNSIGNED NULL,
    diabetes_pedigree DOUBLE NULL,
    family_hypertension TINYINT UNSIGNED NULL,
    systolic_bp DOUBLE NULL,
    diastolic_bp DOUBLE NULL,
    diabetes_class VARCHAR(11) NOT NULL,
    PRIMARY KEY (source, source_row)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS diabetes_analysis_ready (
    source VARCHAR(16) NOT NULL,
    source_row INT UNSIGNED NOT NULL,
    age_group TINYINT UNSIGNED NOT NULL,
    bmi DOUBLE NOT NULL,
    source_diabetes_status TINYINT UNSIGNED NOT NULL,
    diabetes TINYINT UNSIGNED NOT NULL,
    age_years TINYINT UNSIGNED NULL,
    sex VARCHAR(6) NOT NULL,
    hypertension TINYINT UNSIGNED NULL,
    glucose DOUBLE NULL,
    glucose_measure VARCHAR(16) NULL,
    stroke TINYINT UNSIGNED NULL,
    family_diabetes TINYINT UNSIGNED NULL,
    diabetes_pedigree DOUBLE NULL,
    family_hypertension TINYINT UNSIGNED NULL,
    systolic_bp DOUBLE NULL,
    diastolic_bp DOUBLE NULL,
    diabetes_class VARCHAR(11) NOT NULL,
    PRIMARY KEY (source, source_row),
    KEY by_source_diabetes (source, diabetes),
    CONSTRAINT fk_diabetes_source_row FOREIGN KEY (source, source_row)
        REFERENCES diabetes_merged_all (source, source_row)
) ENGINE=InnoDB;

