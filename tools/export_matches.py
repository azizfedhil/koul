#!/usr/bin/env python3
"""Downloads every match record into a JSON Lines file, one match per line.

    SUPABASE_SECRET_KEY=... python3 tools/export_matches.py [matches.jsonl]

The key is in Supabase > Project Settings > API Keys (a "secret" key, or the
legacy service_role one). It can read and change everything: never commit it.

Each line is one match; scripts/coup/match_log.gd builds it. To train on it:
- "moves" are in order. For each, "seat" chose "move" seeing the other fields,
  plus its own earlier moves and everyone's public ones.
- "all_hands" was hidden from that player: use it as a label (was the claim a
  lie?), never as an input.
- Skip moves with "auto" true (timeouts and dropped players), and filter on
  players[seat]["bot"] to learn from people only.
- "winners" is empty when "finished" is false (the match was left early).
- Anyone holding the app's public key can upload, so drop records that look wrong.
"""
import json
import os
import sys
import urllib.request

URL = "https://rcxaxblhgpauodmcfetb.supabase.co/rest/v1/koul_match_data"


def main():
    key = os.environ.get("SUPABASE_SECRET_KEY")
    if not key:
        sys.exit("Set SUPABASE_SECRET_KEY first.")
    headers = {"apikey": key}
    if key.startswith("eyJ"):  # legacy keys are tokens and go here too
        headers["Authorization"] = "Bearer " + key
    path = sys.argv[1] if len(sys.argv) > 1 else "matches.jsonl"
    count = 0
    with open(path, "w", encoding="utf-8") as out:
        while True:
            query = f"?select=data&order=created_at,id&limit=500&offset={count}"
            with urllib.request.urlopen(urllib.request.Request(URL + query, headers=headers)) as reply:
                rows = json.load(reply)
            if not rows:
                break
            for row in rows:
                out.write(json.dumps(row["data"], ensure_ascii=False) + "\n")
            count += len(rows)
    print(f"{count} matches written to {path}")


if __name__ == "__main__":
    main()
