"""前回公開した詳細 (subsidy.details) を、公開中の最新のバージョンから FDL_WORKING のカタログに写す。

PR のビルド確認用。Sync では dataset-shared の scripts/build-fdl.sh が作業用のカタログを用意する。
"""

import os
from pathlib import Path

import duckdb

PUBLISHED = "https://data.queria.io/datasets/queria/jgrants/metadata.db"

working = Path(os.environ["FDL_WORKING"])
working.parent.mkdir(parents=True, exist_ok=True)
con = duckdb.connect()
con.execute("INSTALL ducklake; LOAD ducklake; INSTALL httpfs; LOAD httpfs; INSTALL sqlite; LOAD sqlite;")
con.execute(f"ATTACH 'ducklake:{PUBLISHED}' AS published (READ_ONLY)")
con.execute(
    f"ATTACH 'ducklake:{working}' AS working (META_TYPE 'sqlite', DATA_PATH '{working.parent}/previous/')"
)
con.execute("CREATE SCHEMA working.subsidy")
con.execute("CREATE TABLE working.subsidy.details AS FROM published.subsidy.details")
