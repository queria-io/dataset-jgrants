"""PR で一覧の TLS 接続が切れたときに限り、前回の生 JSON で dbt を検査する。"""

import json
import os
import ssl
from urllib.error import URLError

from pipelines import jgrants


def build():
    try:
        listed = jgrants.list_subsidies()
    except (URLError, ssl.SSLEOFError) as error:
        if os.getenv("GITHUB_EVENT_NAME") != "pull_request" or not isinstance(
            getattr(error, "reason", error), ssl.SSLEOFError
        ):
            raise
        rows = jgrants.previous_rows()
        if not rows:
            raise ValueError("公開済みの詳細がありません") from error
        for key, row in rows.items():
            item = json.loads(row["list_json"])
            detail = json.loads(row["detail_json"])
            if item["id"] != key or detail["id"] != key or jgrants.fingerprint(item) != row["fingerprint"]:
                raise ValueError(f"{key}: 一覧と詳細の再利用に失敗しました") from error
        print(f"::warning::一覧の TLS 接続が切れたため公開済みの {len(rows)} 件で検査します")
        return jgrants.write_rows(rows, jgrants.OUTPUT)
    return jgrants.download_jgrants(listed=listed)


if __name__ == "__main__":
    build()
