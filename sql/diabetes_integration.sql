-- Run once against the project database using its schema administrator.
CREATE TABLE IF NOT EXISTS diabetes_merged_all (
    source VARCHAR(16) NOT NULL,
    source_row INT UNSIGNED NOT NULL,
    age_group TINYINT UNSIGNED NOT NULL,
    bmi DOUBLE NULL,
    source_diabetes_status TINYINT UNSIGNED NOT NULL,
    diabetes TINYINT UNSIGNED NULL,
    PRIMARY KEY (source, source_row)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS diabetes_analysis_ready (
    source VARCHAR(16) NOT NULL,
    source_row INT UNSIGNED NOT NULL,
    age_group TINYINT UNSIGNED NOT NULL,
    bmi DOUBLE NOT NULL,
    diabetes TINYINT UNSIGNED NOT NULL,
    split ENUM('train', 'test') NOT NULL,
    PRIMARY KEY (source, source_row),
    KEY by_split_source (split, source),
    CONSTRAINT fk_diabetes_source_row FOREIGN KEY (source, source_row)
        REFERENCES diabetes_merged_all (source, source_row)
) ENGINE=InnoDB;
