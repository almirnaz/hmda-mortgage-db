"""Small command-line examples of reading and checking the HMDA database."""

import argparse
import json
import os
from decimal import Decimal
from pathlib import Path

import pandas as pd
import psycopg


def as_dict(cursor):
    row = cursor.fetchone()
    return dict(zip((column.name for column in cursor.description), row)) if row else None


def get_application(conn, application_id):
    cursor = conn.execute(
        """SELECT a.application_id, a.lei, a.state_code, a.county_code,
                  a.action_code, a.loan_amount, a.interest_rate,
                  p.property_value, p.reported_ltv,
                  x.income_thousands, x.dti_band
           FROM hmda.application a
           JOIN hmda.property p USING (application_id)
           JOIN hmda.applicant_attributes x USING (application_id)
           WHERE a.application_id = %s""",
        (application_id,),
    )
    return as_dict(cursor)


def quality(conn):
    cursor = conn.execute(
        """SELECT count(*) AS applications,
                  count(*) FILTER (WHERE p.property_value IS NULL) AS missing_property_value,
                  count(*) FILTER (WHERE p.reported_ltv IS NULL) AS missing_ltv,
                  count(*) FILTER (WHERE x.income_thousands IS NULL) AS missing_income,
                  count(*) FILTER (WHERE a.interest_rate IS NULL) AS missing_interest_rate
           FROM hmda.application a
           JOIN hmda.property p USING (application_id)
           JOIN hmda.applicant_attributes x USING (application_id)"""
    )
    result = as_dict(cursor)
    result["source_rows_loaded"] = int(conn.execute(
        "SELECT COALESCE(sum(row_count), 0) FROM hmda.source_batch"
    ).fetchone()[0])
    result["property_rows"] = conn.execute(
        "SELECT count(*) FROM hmda.property"
    ).fetchone()[0]
    result["applicant_rows"] = conn.execute(
        "SELECT count(*) FROM hmda.applicant_attributes"
    ).fetchone()[0]
    result["duplicate_source_keys"] = conn.execute(
        """SELECT count(*) FROM (
               SELECT batch_id, source_row FROM hmda.application
               GROUP BY batch_id, source_row HAVING count(*) > 1
           ) AS duplicates"""
    ).fetchone()[0]
    return result


def export_summary(conn, path):
    cursor = conn.execute(
        """SELECT lei, state_code, applications, originated,
                  approved_not_accepted, denied, denial_pct,
                  known_income, avg_income_thousands,
                  known_property_values, avg_property_value,
                  avg_reported_ltv, extreme_ltv_count
           FROM hmda.mv_lender_outcomes ORDER BY lei, state_code"""
    )
    frame = pd.DataFrame(cursor.fetchall(), columns=[c.name for c in cursor.description])
    path.parent.mkdir(parents=True, exist_ok=True)
    frame.to_csv(path, index=False)
    return len(frame)


def rollback_demo(conn, application_id):
    source = conn.execute(
        """SELECT batch_id, lei, state_code, county_code, action_code,
                  loan_type_code, loan_purpose_code, loan_amount, interest_rate,
                  denial_reason_1
           FROM hmda.application WHERE application_id=%s""",
        (application_id,),
    ).fetchone()
    if source is None:
        raise ValueError(f"No application {application_id}")
    next_row = conn.execute(
        "SELECT max(source_row) + 1 FROM hmda.application WHERE batch_id=%s",
        (source[0],),
    ).fetchone()[0]
    before = conn.execute("SELECT count(*) FROM hmda.application").fetchone()[0]
    try:
        with conn.transaction():
            conn.execute(
                """INSERT INTO hmda.application
                   (batch_id, source_row, lei, state_code, county_code,
                    action_code, loan_type_code, loan_purpose_code, loan_amount,
                    interest_rate, denial_reason_1)
                   VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)""",
                (source[0], next_row, *source[1:]),
            )
            raise RuntimeError("Intentional error to demonstrate rollback")
    except RuntimeError:
        pass
    after = conn.execute("SELECT count(*) FROM hmda.application").fetchone()[0]
    if after != before:
        raise AssertionError("Rollback failed")
    return {"application_id": application_id, "unchanged_after_rollback": True}


def default_json(value):
    if isinstance(value, Decimal):
        return str(value)
    raise TypeError(type(value).__name__)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dsn", default=os.environ.get("DATABASE_URL"))
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("quality")
    get = sub.add_parser("get")
    get.add_argument("application_id", type=int)
    export = sub.add_parser("export")
    export.add_argument("csv", type=Path)
    rollback = sub.add_parser("rollback-demo")
    rollback.add_argument("application_id", type=int)
    args = parser.parse_args()
    if not args.dsn:
        parser.error("Set DATABASE_URL or pass --dsn")
    with psycopg.connect(args.dsn, application_name="hmda_db_access") as conn:
        if args.command == "quality":
            result = quality(conn)
        elif args.command == "get":
            result = get_application(conn, args.application_id)
        elif args.command == "export":
            result = {"exported_rows": export_summary(conn, args.csv), "csv": str(args.csv)}
        else:
            result = rollback_demo(conn, args.application_id)
    print(json.dumps(result, ensure_ascii=False, indent=2, default=default_json))


if __name__ == "__main__":
    main()
