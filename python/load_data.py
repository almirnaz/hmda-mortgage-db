"""Load a public HMDA CSV into PostgreSQL.

Only published fields are copied. Empty, NA and Exempt numeric values become
NULL; no borrower identity or financial values are invented.
"""

import argparse
import csv
import hashlib
import os
from decimal import Decimal, InvalidOperation
from pathlib import Path


SOURCE_URL = (
    "https://ffiec.cfpb.gov/v2/data-browser-api/view/csv?"
    "states=CA,TX&years=2024&actions_taken=1,2,3"
)

REQUIRED_FIELDS = {
    "lei", "state_code", "county_code", "action_taken", "loan_type",
    "loan_purpose", "loan_amount", "interest_rate", "denial_reason-1",
    "property_value", "loan_to_value_ratio", "occupancy_type",
    "lien_status", "income", "debt_to_income_ratio",
}

STAGE_COLUMNS = (
    "source_row", "lei", "state_code", "county_code", "action_code",
    "loan_type_code", "loan_purpose_code", "loan_amount", "interest_rate",
    "denial_reason_1", "property_value", "reported_ltv", "occupancy_type",
    "lien_status", "income_thousands", "dti_band",
)

CREATE_STAGE = """
CREATE TEMP TABLE import_stage (
    source_row bigint PRIMARY KEY,
    lei varchar(20) NOT NULL,
    state_code char(2) NOT NULL,
    county_code char(5),
    action_code smallint NOT NULL,
    loan_type_code smallint NOT NULL,
    loan_purpose_code smallint NOT NULL,
    loan_amount numeric(16,2) NOT NULL,
    interest_rate numeric(12,4),
    denial_reason_1 text,
    property_value numeric(16,2),
    reported_ltv numeric,
    occupancy_type smallint,
    lien_status smallint,
    income_thousands numeric(16,2),
    dti_band text
) ON COMMIT DROP
"""

LOAD_SQL = """
INSERT INTO hmda.lender (lei)
SELECT DISTINCT lei FROM import_stage ON CONFLICT DO NOTHING;

INSERT INTO hmda.state (state_code)
SELECT DISTINCT state_code FROM import_stage ON CONFLICT DO NOTHING;

INSERT INTO hmda.county (county_code, state_code)
SELECT DISTINCT county_code, state_code FROM import_stage
WHERE county_code IS NOT NULL ON CONFLICT DO NOTHING;

INSERT INTO hmda.application (
    batch_id, source_row, lei, state_code, county_code, action_code,
    loan_type_code, loan_purpose_code, loan_amount, interest_rate,
    denial_reason_1
)
SELECT %(batch_id)s, source_row, lei, state_code, county_code, action_code,
       loan_type_code, loan_purpose_code, loan_amount, interest_rate,
       denial_reason_1
FROM import_stage ORDER BY source_row
ON CONFLICT (batch_id, source_row) DO NOTHING;

INSERT INTO hmda.property (
    application_id, property_value, reported_ltv, occupancy_type, lien_status
)
SELECT a.application_id, s.property_value, s.reported_ltv,
       s.occupancy_type, s.lien_status
FROM import_stage s
JOIN hmda.application a ON a.batch_id = %(batch_id)s AND a.source_row = s.source_row
ON CONFLICT (application_id) DO NOTHING;

INSERT INTO hmda.applicant_attributes (application_id, income_thousands, dti_band)
SELECT a.application_id, s.income_thousands, s.dti_band
FROM import_stage s
JOIN hmda.application a ON a.batch_id = %(batch_id)s AND a.source_row = s.source_row
ON CONFLICT (application_id) DO NOTHING;
"""


def optional_text(raw):
    value = (raw or "").strip()
    return None if value.lower() in {"", "na", "exempt"} else value


def optional_decimal(raw, field):
    value = optional_text(raw)
    if value is None:
        return None
    try:
        number = Decimal(value)
    except InvalidOperation as exc:
        raise ValueError(f"{field}: invalid number {value!r}") from exc
    if not number.is_finite():
        raise ValueError(f"{field}: invalid number {value!r}")
    return number


def optional_int(raw, field):
    value = optional_text(raw)
    if value is None:
        return None
    try:
        return int(value)
    except ValueError as exc:
        raise ValueError(f"{field}: invalid integer {value!r}") from exc


def required_int(raw, field):
    number = optional_int(raw, field)
    if number is None:
        raise ValueError(f"{field}: missing")
    return number


def parse_row(row, source_row):
    lei = (row["lei"] or "").strip()
    state_code = (row["state_code"] or "").strip().upper()
    county_code = optional_text(row["county_code"])
    if len(lei) != 20 or len(state_code) != 2:
        raise ValueError("invalid LEI or state code")
    if county_code is not None and (len(county_code) != 5 or not county_code.isdigit()):
        raise ValueError("invalid county code")
    amount = optional_decimal(row["loan_amount"], "loan_amount")
    if amount is None or amount <= 0:
        raise ValueError("loan_amount must be positive")
    return (
        source_row, lei, state_code, county_code,
        required_int(row["action_taken"], "action_taken"),
        optional_int(row["loan_type"], "loan_type"),
        optional_int(row["loan_purpose"], "loan_purpose"), amount,
        optional_decimal(row["interest_rate"], "interest_rate"),
        optional_text(row["denial_reason-1"]),
        optional_decimal(row["property_value"], "property_value"),
        optional_decimal(row["loan_to_value_ratio"], "reported_ltv"),
        optional_int(row["occupancy_type"], "occupancy_type"),
        optional_int(row["lien_status"], "lien_status"),
        optional_decimal(row["income"], "income"),
        optional_text(row["debt_to_income_ratio"]),
    )


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(8 * 1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def copy_csv(conn, path, rejects):
    total = accepted = 0
    rejects.parent.mkdir(parents=True, exist_ok=True)
    with path.open("r", encoding="utf-8-sig", newline="") as source, \
            rejects.open("w", encoding="utf-8", newline="") as bad, \
            conn.cursor() as cursor:
        reader = csv.DictReader(source)
        if not reader.fieldnames or not REQUIRED_FIELDS.issubset(reader.fieldnames):
            missing = REQUIRED_FIELDS - set(reader.fieldnames or [])
            raise ValueError(f"CSV missing columns: {', '.join(sorted(missing))}")
        writer = csv.writer(bad)
        writer.writerow(("source_row", "reason"))
        command = "COPY import_stage (" + ", ".join(STAGE_COLUMNS) + ") FROM STDIN"
        with cursor.copy(command) as copy:
            for total, row in enumerate(reader, 1):
                try:
                    copy.write_row(parse_row(row, total))
                    accepted += 1
                except ValueError as exc:
                    writer.writerow((total, str(exc)))
                if total % 100000 == 0:
                    print(f"Read {total:,} rows", flush=True)
    return total, accepted


def load(path, dsn, source_url, rejects):
    try:
        import psycopg
    except ImportError as exc:
        raise SystemExit("Install python/requirements.txt first") from exc
    path = path.resolve()
    if not path.is_file():
        raise FileNotFoundError(path)
    if path == rejects.resolve():
        raise ValueError("Reject log must be a different file")
    digest = sha256(path)
    with psycopg.connect(dsn, application_name="hmda_import") as conn:
        conn.execute("SET LOCAL statement_timeout = 0")
        existing = conn.execute(
            "SELECT batch_id, row_count FROM hmda.source_batch WHERE source_url=%s AND sha256=%s",
            (source_url, digest),
        ).fetchone()
        if existing:
            if existing[1] > 0:
                print(f"Already loaded: batch_id={existing[0]}, rows={existing[1]}")
                return
            raise ValueError("Incomplete source_batch found; inspect database before retry")
        if conn.execute("SELECT 1 FROM hmda.source_batch LIMIT 1").fetchone():
            raise ValueError("Another source snapshot is loaded; use a new empty database")
        batch_id = conn.execute(
            "INSERT INTO hmda.source_batch (source_url, sha256) VALUES (%s, %s) RETURNING batch_id",
            (source_url, digest),
        ).fetchone()[0]
        conn.execute(CREATE_STAGE)
        total, accepted = copy_csv(conn, path, rejects)
        if accepted == 0:
            raise ValueError("No valid records; see reject log")
        for statement in LOAD_SQL.split(";"):
            statement = statement.strip()
            if statement:
                if "%(batch_id)s" in statement:
                    conn.execute(statement, {"batch_id": batch_id})
                else:
                    conn.execute(statement)
        count = conn.execute(
            "SELECT count(*) FROM hmda.application WHERE batch_id=%s", (batch_id,)
        ).fetchone()[0]
        if count != accepted:
            raise ValueError(f"Loaded {count} applications; expected {accepted}")
        conn.execute(
            "UPDATE hmda.source_batch SET row_count=%s WHERE batch_id=%s",
            (count, batch_id),
        )
    print(f"batch_id={batch_id} sha256={digest} source_rows={total} "
          f"loaded={accepted} rejected={total - accepted} reject_log={rejects}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path, help="Downloaded official HMDA CSV")
    parser.add_argument("--dsn", default=os.environ.get("DATABASE_URL"))
    parser.add_argument("--source-url", default=SOURCE_URL)
    parser.add_argument("--rejects", type=Path)
    args = parser.parse_args()
    if not args.dsn:
        parser.error("Set DATABASE_URL or pass --dsn")
    if args.rejects is None:
        args.rejects = args.csv.parent / "rejected_rows.csv"
    load(args.csv, args.dsn, args.source_url, args.rejects)


if __name__ == "__main__":
    main()
