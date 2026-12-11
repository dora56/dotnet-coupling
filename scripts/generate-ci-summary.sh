#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: scripts/generate-ci-summary.sh [--coupling-dir DIR] [--semantic-dir DIR]

Prints a GitHub-flavored markdown summary for coupling and semantic self reports.
EOF
}

coupling_dir=""
semantic_dir=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --semantic-dir)
      semantic_dir="${2:-}"
      shift 2
      ;;
    --coupling-dir)
      coupling_dir="${2:-}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

python3 - "$coupling_dir" "$semantic_dir" <<'PY'
from __future__ import annotations

import json
import pathlib
import sys

coupling_dir = pathlib.Path(sys.argv[1]) if sys.argv[1] else None
semantic_dir = pathlib.Path(sys.argv[2]) if sys.argv[2] else None
coupling_sarif_files = sorted(coupling_dir.rglob("*.sarif")) if coupling_dir and coupling_dir.exists() else []
hotspot_files = sorted(
    {
        path
        for pattern in ("*hotspot*.txt", "*hotspots*.txt")
        for path in coupling_dir.rglob(pattern)
    }
) if coupling_dir and coupling_dir.exists() else []
semantic_files = sorted(semantic_dir.rglob("semantic-self-report.json")) if semantic_dir and semantic_dir.exists() else []

semantic_result = "not available for this run"
semantic_report = None
if semantic_files:
    semantic_report = json.loads(semantic_files[0].read_text())
    grade = semantic_report["grade"]["letter"]
    issues = semantic_report.get("issues", [])
    critical = sum(issue.get("severity") == "Critical" for issue in issues)
    high = sum(issue.get("severity") == "High" for issue in issues)
    medium = sum(issue.get("severity") == "Medium" for issue in issues)
    semantic_result = f"Grade {grade} / {critical} Critical / {high} High / {medium} Medium"
coupling_result = (
    f"{len(coupling_sarif_files)} SARIF / {len(hotspot_files)} hotspots artifact(s)"
    if coupling_sarif_files or hotspot_files
    else "not available for this run"
)

hotspot_excerpt = []
if hotspot_files:
    hotspot_excerpt = hotspot_files[0].read_text().splitlines()[:20]

print("## CI Report")
print()
print("| Area | Result |")
print("| --- | --- |")
print(f"| Coupling feedback | {coupling_result} |")
print(f"| Semantic self | {semantic_result} |")
print()
print("### Coupling Feedback")
print()
if not coupling_sarif_files and not hotspot_files:
    print("- Status: not available for this run")
else:
    print(f"- SARIF artifacts: {len(coupling_sarif_files)}")
    print(f"- Hotspots artifacts: {len(hotspot_files)}")
    if hotspot_excerpt:
        print()
        print("```text")
        print("\n".join(hotspot_excerpt))
        print("```")
print()
print("### Notes")
print()
print("- The summary is written from the coupling feedback and semantic self artifacts.")
if coupling_sarif_files or hotspot_files:
    print("- Coupling feedback is generated from the packaged CLI and uploaded as SARIF / hotspots artifacts.")
else:
    print("- Coupling feedback is reported as unavailable when the artifact job is skipped, cancelled, or cannot upload artifacts.")
print()
print("### Semantic Self")
print()
if semantic_report is None:
    print("- Status: not available for this run")
else:
    print(f"- {semantic_result}")
    print("- The baseline gate rejects new High or Critical issues against origin/main.")
PY
