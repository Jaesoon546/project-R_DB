"""Rebuild the merged tables from unmodified CSV files."""
from pathlib import Path
import tempfile

import pandas as pd
from sklearn.model_selection import GroupShuffleSplit

from preprocess import clean

ROOT = Path(__file__).resolve().parents[1]
AGE_EDGES = [18, *range(25, 81, 5), float("inf")]
AGE_CODES = list(range(1, 14))


def age_codes(years):
    return pd.cut(years, bins=AGE_EDGES, labels=AGE_CODES, right=False).astype("Int64")


def main():
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        clean(ROOT / "data" / "raw", tmp)
        cohorts = []
        for source in ("brfss2015", "mendeley", "pima"):
            data = pd.read_csv(tmp / f"{source}_clean.csv")
            original_label = data.diabetes_status
            if source == "brfss2015":
                age = data.age_group.astype("Int64")
                bmi = data.BMI
                target = original_label.map({0: 0, 2: 1}).astype("Int64")
            elif source == "mendeley":
                age = age_codes(data.age)
                review = pd.read_csv(tmp / "mendeley_review.csv")
                relevant = ["height_outside_review_range", "low_weight",
                            "bmi_outside_review_range", "bmi_formula_difference"]
                flagged = review.loc[review[relevant].any(axis=1), "source_row"]
                bmi = data.bmi.mask(data.source_row.isin(flagged))
                target = original_label.astype("Int64")
            else:
                age = age_codes(data.age_years)
                bmi = data.bmi
                target = original_label.astype("Int64")
            cohorts.append(pd.DataFrame({
                "source": source, "source_row": data.source_row, "age_group": age,
                "bmi": bmi, "source_diabetes_status": original_label, "diabetes": target,
            }))
    merged = pd.concat(cohorts, ignore_index=True)
    assert not merged.duplicated(["source", "source_row"]).any()
    assert merged.age_group.isin(AGE_CODES).all()
    ready = merged.dropna(subset=["age_group", "bmi", "diabetes"]).drop(
        columns="source_diabetes_status"
    ).copy()
    ready["split"] = "train"
    for _, cohort in ready.groupby("source"):
        groups = cohort.groupby(["age_group", "bmi"]).ngroup()
        splitter = GroupShuffleSplit(n_splits=1, test_size=0.2, random_state=42)
        _, test = next(splitter.split(cohort, groups=groups))
        ready.loc[cohort.index[test], "split"] = "test"
    assert not ready.isna().any().any()
    assert ready.groupby(["source", "age_group", "bmi"]).split.nunique().max() == 1
    assert ready.groupby(["source", "split"]).diabetes.nunique().eq(2).all()
    out = ROOT / "data" / "processed"
    out.mkdir(exist_ok=True)
    for frame, name in [(merged, "merged_all"), (ready, "merged_analysis_ready")]:
        path = out / f"{name}.csv"
        frame.to_csv(path, index=False)
        pd.testing.assert_frame_equal(pd.read_csv(path, dtype={"age_group": "Int64", "diabetes": "Int64"}),
                                      frame.reset_index(drop=True),
                                      check_dtype=False, check_exact=False)
    print("Merged rows:", merged.groupby("source").size().to_dict())
    print(ready.groupby(["source", "split", "diabetes"]).size().to_string())


if __name__ == "__main__":
    main()
