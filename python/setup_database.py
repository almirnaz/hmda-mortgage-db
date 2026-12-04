"""Install the project into an empty PostgreSQL database."""

import argparse
import os
from pathlib import Path

import psycopg

from load_data import SOURCE_URL, load


ROOT = Path(__file__).resolve().parents[1]


def run_sql(conn, filename):
    sql = (ROOT / 'sql' / filename).read_text(encoding='utf-8')
    conn.execute(sql)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dsn', default=os.environ.get('DATABASE_URL'))
    parser.add_argument('--csv', type=Path,
                        default=ROOT / 'data/raw/hmda_2024_ca_tx.csv')
    args = parser.parse_args()
    if not args.dsn:
        parser.error('Set DATABASE_URL or pass --dsn')
    if not args.csv.is_file():
        parser.error(f'CSV not found: {args.csv}')

    with psycopg.connect(args.dsn) as conn:
        if conn.execute("SELECT to_regnamespace('hmda')").fetchone()[0]:
            parser.error('Database is not empty: use a new empty database')
        run_sql(conn, 'schema.sql')
        run_sql(conn, 'seed.sql')

    load(args.csv, args.dsn, SOURCE_URL, ROOT / 'results/rejected_rows.csv')

    with psycopg.connect(args.dsn) as conn:
        conn.execute('REFRESH MATERIALIZED VIEW hmda.mv_lender_outcomes')
        run_sql(conn, 'triggers_functions.sql')
        run_sql(conn, 'roles.sql')
        run_sql(conn, 'indexes.sql')
    print('Database is ready. Run: python python/db_access.py quality')


if __name__ == '__main__':
    main()
