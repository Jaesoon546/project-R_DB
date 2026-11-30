"""Build analysis CSVs and audit reports from the three supplied source files."""
import argparse
from pathlib import Path

import pandas as pd

PIMA_COLUMNS = [
    "pregnancies", "glucose_ogtt", "diastolic_bp", "skin_thickness",
    "insulin_2h", "bmi", "diabetes_pedigree", "age_years", "diabetes_status",
]
PIMA_ZERO_AS_MISSING = ["glucose_ogtt", "diastolic_bp", "skin_thickness", "insulin_2h", "bmi"]


def clean(source, out):
    out.mkdir(parents=True, exist_ok=True)
    dataset_summary, column_summary, label_summary = [], [], []
    for name, filename, target_codes in [
        ("brfss2015", "BRFSS2015-data.csv", {0, 1, 2}),
        ("mendeley", "mendeley-data.csv", {"No", "Yes"}),
        ("pima", "pima-indians-diabetes.csv", {0, 1}),
    ]:
        if name == "pima":
            raw = pd.read_csv(source / filename, header=None)
            raw.columns = PIMA_COLUMNS
        else:
            raw = pd.read_csv(source / filename)
        duplicate_count = int(raw.duplicated().sum())
        data = raw.copy()
        flags = {}
        target = {"brfss2015": "Diabetes_012", "mendeley": "diabetic", "pima": "diabetes_status"}[name]
        if raw[target].isna().any() or not set(raw[target].unique()) <= target_codes:
            raise ValueError(f"{filename}: unexpected outcome labels")
        if name == "brfss2015":
            if ((data % 1) != 0).any().any():
                raise ValueError(f"{filename}: expected complete integer codes")
            data = data.astype(int).rename(columns={"Age": "age_group"})
        elif name == "mendeley":
            calculated_bmi = data["weight"] / data["height"].pow(2)
            bmi_tolerance = calculated_bmi.mul(0.05).clip(lower=1)
            flags = {
                "zero_glucose": data["glucose"].eq(0),
                "low_pulse": data["pulse_rate"].lt(30),
                "height_outside_review_range": ~data["height"].between(1, 2.5),
                "low_weight": data["weight"].lt(25),
                "bmi_outside_review_range": ~data["bmi"].between(10, 80),
                "bmi_formula_difference": (data["bmi"] - calculated_bmi).abs().gt(bmi_tolerance),
                "bp_order": data["systolic_bp"].le(data["diastolic_bp"]),
            }
            data.loc[flags["zero_glucose"], "glucose"] = None
            data[target] = data[target].map({"No": 0, "Yes": 1})
        else:
            for col in PIMA_ZERO_AS_MISSING:
                data[col] = data[col].mask(data[col].eq(0))
        data = data.rename(columns={target: "diabetes_status"})
        data.insert(0, "source_row", range(1, len(data) + 1))
        assert len(data) == len(raw)
        data.to_csv(out / f"{name}_clean.csv", index=False)
        round_trip = pd.read_csv(out / f"{name}_clean.csv")
        pd.testing.assert_frame_equal(data, round_trip, check_exact=False)
        if flags:
            review = pd.DataFrame(flags, index=data.index).astype(int)
            review.insert(0, "source_row", data["source_row"])
            affected = review.iloc[:, 1:].any(axis=1)
            review.loc[affected].to_csv(out / "mendeley_review.csv", index=False)
            print("Mendeley review flags:", int(affected.sum()), review.iloc[:, 1:].sum().to_dict())
        dataset_summary.append((name, len(raw), len(data), len(raw.columns), duplicate_count, int(data.isna().any(axis=1).sum())))
        source_names = dict(zip(data.columns[1:], raw.columns))
        for col, source_col in source_names.items():
            column_summary.append((name, source_col, col, str(data[col].dtype), int(raw[source_col].isna().sum()), int(data[col].isna().sum()), data[col].nunique()))
        for label, count in data["diabetes_status"].value_counts().sort_index().items():
            label_summary.append((name, label, count, round(count / len(data) * 100, 4)))
    pd.DataFrame(dataset_summary, columns=["dataset", "input_rows", "output_rows", "original_columns", "repeated_value_rows", "rows_with_missing"]).to_csv(out / "audit_datasets.csv", index=False)
    pd.DataFrame(column_summary, columns=["dataset", "source_column", "output_column", "dtype", "missing_before", "missing_after", "distinct_after"]).to_csv(out / "audit_columns.csv", index=False)
    pd.DataFrame(label_summary, columns=["dataset", "diabetes_status", "count", "percent"]).to_csv(out / "audit_labels.csv", index=False)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source_dir", type=Path)
    parser.add_argument("output_dir", type=Path)
    args = parser.parse_args()
    clean(args.source_dir, args.output_dir)
