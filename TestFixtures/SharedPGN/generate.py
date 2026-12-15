import argparse
import json
from pathlib import Path

here = Path(__file__).resolve().parent
top = here.parent.parent
spec = json.loads((here / "manifest.json").read_text(encoding="utf-8"))

def rust_string(value):
    level = "#"
    while '"'+level in value:
        level += "#"
    return 'r'+level+'"'+value+'"'+level

def swift_source():
    payload = dict(spec)
    payload["cases"] = [
        {**case, "pgn": (here / case["file"]).read_bytes().decode("utf-8")}
        for case in spec["cases"]
    ]
    body = json.dumps(payload, ensure_ascii=True, separators=(",", ":"))
    assert '"###' not in body
    return 'enum SharedPGNFixtureData {\n  static let json = ###"""\n  '+body+'\n  """###\n}\n'

def rust_source():
    rows = []
    for case in spec["cases"]:
        args = [rust_string(case["id"]), 'include_str!("fixtures/' + case["file"] + '")',
                str(case["rust"]).lower(), rust_string(case["body"]),
                rust_string(" ".join(case["uci"])), rust_string(case["placement"])]
        rows.append("    (" + ", ".join(args) + "),")
    values = spec["branch"]
    branch = [values["id"], values["before"], values["alternate"]["uci"],
              values["alternate"]["body"], values["terminal"]["uci"], values["terminal"]["body"]]
    return (
        "const CASES: &[(&str, &str, bool, &str, &str, &str)] = &[\n"
        + "\n".join(rows) + "\n];\n"
        + "const BRANCH: [&str; 6] = [" + ", ".join(map(rust_string, branch)) + "];\n"
    )

parser = argparse.ArgumentParser()
parser.add_argument("--check-swift", action="store_true")
parser.add_argument("--rust-output", type=Path)
args = parser.parse_args()
swift = top / "Tests" / "SharedPGNFixtureData.swift"
contents = swift_source()
if args.check_swift:
    if swift.read_bytes() != contents.encode("utf-8"):
        raise SystemExit("Swift fixture data differs from the PGN files/manifest")
else:
    swift.write_text(contents, encoding="utf-8")
if args.rust_output:
    args.rust_output.write_bytes(rust_source().encode("utf-8"))
