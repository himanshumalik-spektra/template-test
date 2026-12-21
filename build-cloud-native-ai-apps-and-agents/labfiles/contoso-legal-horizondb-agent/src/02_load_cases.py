"""Exercise 3, Task 1: load the Washington case-law dataset into HorizonDB.

data/cases.csv holds one JSON document per row. The script streams it into a
staging table (temp_cases, kept for the citation graph) with COPY, then uses
jsonb operators in SQL to fill the typed table public.cases.
"""
import psycopg

from lab_config import CSV_PATH, DB_CONFIG, banner

if not CSV_PATH.exists():
    raise FileNotFoundError(f"Could not find the dataset at {CSV_PATH}.")

banner("Load data/cases.csv into public.cases")
print(f"CSV file: {CSV_PATH}")

with psycopg.connect(**DB_CONFIG, autocommit=True) as conn, conn.cursor() as cur:
    cur.execute("DROP TABLE IF EXISTS cases;")
    cur.execute("DROP TABLE IF EXISTS temp_cases;")
    cur.execute("""
        CREATE TABLE cases(
            id            SERIAL PRIMARY KEY,
            name          TEXT,
            decision_date DATE,
            court_level   TEXT,
            opinion       TEXT
        );
    """)
    cur.execute("CREATE TABLE temp_cases(data jsonb);")

    # Stream the CSV in 8 KB pieces: COPY is much faster than row-by-row INSERTs
    with open(CSV_PATH, "r", encoding="utf-8") as f:
        with cur.copy("COPY temp_cases (data) FROM STDIN WITH (FORMAT csv, HEADER true)") as copy:
            while chunk := f.read(8192):
                copy.write(chunk)
    print("Raw JSON loaded into temp_cases.")

    # Shape the JSON into columns on the server: no parsing in Python
    cur.execute("""
        INSERT INTO cases
        SELECT
            (data#>>'{id}')::int                AS id,
            (data#>>'{name_abbreviation}')::text AS name,
            (data#>>'{decision_date}')::date     AS decision_date,
            (data#>>'{court,name}')::text        AS court_level,
            array_to_string(
                ARRAY(SELECT jsonb_path_query(data, '$.casebody.opinions[*].text') #>> '{}'),
                E'\\n\\n'
            ) AS opinion
        FROM temp_cases;
    """)
    cur.execute("""
        SELECT setval(pg_get_serial_sequence('cases', 'id'), COALESCE(max(id), 1), max(id) IS NOT NULL)
        FROM cases;
    """)

    cur.execute("SELECT count(*) FROM cases;")
    print(f"Rows in public.cases: {cur.fetchone()[0]}")
    cur.execute("""
        SELECT court_level, count(*), min(decision_date), max(decision_date)
        FROM cases GROUP BY court_level ORDER BY 2 DESC;
    """)
    print("\nCases by court:")
    for court, n, first, last in cur.fetchall():
        print(f"  {court:<32} {n:>4} cases  ({first} to {last})")

print("\nDone. Next: python 03_build_ai_pipeline.py")
