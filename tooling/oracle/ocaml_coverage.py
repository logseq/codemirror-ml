#!/usr/bin/env python3
"""Validate the OCaml case ledger and emit a JSON report of pinned upstream cases."""

import argparse
from collections import Counter, defaultdict
from pathlib import Path
import json
import re

from upstream_inventory import BEGIN, END, counts, matrix_table, release_cases

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = "test/oracle/codemirror-upstream-manifest.json"
LEDGER = "test/oracle/codemirror-ocaml-coverage.json"
LANGUAGE_INVENTORY = "test/oracle/codemirror-language-packages.json"
MATRIX = "docs/parity-matrix.md"
COVERAGE_BEGIN = "<!-- BEGIN GENERATED OCAML CASE COVERAGE -->"
COVERAGE_END = "<!-- END GENERATED OCAML CASE COVERAGE -->"
STATUSES = ("covered", "adapted", "blocked", "out_of_scope", "missing")
TARGETS = ("native", "melange-node", "melange-browser")
CLAIM_FIELDS = {
    "covered": ["cases", "status", "targets", "registration.file",
                "registration.binding", "registration.key"],
    "blocked": ["cases", "status", "reason"],
    "out_of_scope": ["cases", "status", "reason"],
}
CLAIM_FIELDS["adapted"] = CLAIM_FIELDS["covered"] + ["reason"]


class LedgerError(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise LedgerError(message)


def fields(value, required, optional=()):
    require(isinstance(value, dict), "entry must be an object")
    missing = sorted(set(required) - value.keys())
    unexpected = sorted(value.keys() - set(required) - set(optional))
    require(not missing and not unexpected,
            f"missing fields: {missing}; unexpected fields: {unexpected}")


def nonempty(value, key):
    require(isinstance(value, str) and value.strip(), f"{key} must be a nonempty string")
    return value


def unique_strings(value, key):
    require(isinstance(value, list) and value, f"{key} must be a nonempty array")
    for item in value:
        nonempty(item, key)
    require(len(set(value)) == len(value), f"{key} contains duplicates")
    return value


def load_json(path):
    def unique_pairs(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, f"{path.name}: duplicate JSON key {key!r}")
            result[key] = value
        return result

    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_pairs)


def section(matrix, begin, end):
    require(matrix.count(begin) == matrix.count(end) == 1 and matrix.index(begin) < matrix.index(end),
            f"{MATRIX}: missing, duplicated or misordered markers for {begin}")
    return matrix.index(begin) + len(begin), matrix.index(end)


# Tokenize only what is necessary to find and read literal registrations.
# Strings, characters and nested comments are opaque to delimiter matching.
OCAML_TOKEN = re.compile(
    r"(?P<space>\s+)|(?P<comment>\(\*|\*\))|(?P<string>\"(?:[^\"\\]|\\[\s\S])*\")"
    r"|(?P<quoted>\{(?P<tag>[a-z_]*)\|[\s\S]*?\|(?P=tag)\})"
    r"|(?P<char>'(?:[^'\\\n]|\\(?:[0-9]{3}|x[0-9a-fA-F]{2}|o[0-7]{3}|.))')"
    r"|(?P<word>[A-Za-z_][A-Za-z0-9_']*|[0-9]+)|(?P<other>.)"
)
OPEN = {"(": ")", "[": "]", "{": "}"}
CLOSE = set(OPEN.values())


def title_literal(value):
    def check_escape(match):
        escape = match[0]
        if "\n" in escape:
            return ""
        require(escape[1] in '"\\nrtb', f"unsupported OCaml title escape {escape!r}")
        return escape

    return json.loads(re.sub(r"\\(?:\r?\n[ \t]*|[^\r\n])", check_escape, value))


def ocaml_tokens(source):
    tokens = []
    block_depth = 0
    line, line_start = 1, 0
    for token in OCAML_TOKEN.finditer(source):
        kind, value = token.lastgroup, token.group()
        if kind == "comment":
            block_depth += 1 if value == "(*" else -1
            require(block_depth >= 0, "unbalanced OCaml comment")
        elif not block_depth and kind != "space":
            require(value != '"', "unsupported or unterminated OCaml string")
            if kind in ("quoted", "char"):
                kind = "opaque"
            tokens.append((kind, value, line, token.start() == line_start))
        if "\n" in value:
            line += value.count("\n")
            line_start = token.end() - len(value.rsplit("\n", 1)[1])
    require(block_depth == 0, "unterminated OCaml comment")
    return tokens


def literal_entries(tokens, binding):
    starts = [
        i for i in range(len(tokens) - 1)
        if tokens[i][1] == "let" and tokens[i + 1][1] == binding
    ]
    require(len(starts) == 1, f"expected exactly one let binding named {binding}")
    start = starts[0] + 2
    shape = f"{binding} must be a standalone literal tuple or list of tuples"
    require(start < len(tokens) and tokens[start][1] in (":", "="), shape)
    # A suite binding may have a type signature before its '='.
    while start < len(tokens) and tokens[start][1] != "=" and not tokens[start][3]:
        start += 1
    require(start + 1 < len(tokens) and tokens[start][1] == "="
            and tokens[start + 1][1] in ("[", "("), shape)
    opener = tokens[start + 1][1]
    entries, entry, stack = [], [], [OPEN[opener]]
    for index in range(start + 2, len(tokens)):
        token = tokens[index]
        value = token[1]
        if value in OPEN:
            stack.append(OPEN[value])
        elif value in CLOSE:
            require(stack and stack.pop() == value, shape)
            if not stack:
                if entry:
                    entries.append(entry)
                rest = tokens[index + 1:]
                if tokens[starts[0]][3]:
                    require(not rest or rest[0][3] and rest[0][1] in
                            ("let", "module", "type", "exception", "open", "include", "external"), shape)
                else:
                    require(rest and rest[0][1] == "in", shape)
                return entries
        if opener == "[" and value == ";" and len(stack) == 1:
            require(entry, shape)
            entries.append(entry)
            entry = []
        else:
            entry.append(token)
    raise LedgerError(shape)


def registrants(tokens, binding, key):
    names = defaultdict(list)
    for entry in literal_entries(tokens, binding):
        if entry[0][1] == "(" and entry[-1][1] == ")":
            depth = 1
            for _, value, _, _ in entry[1:-1]:
                depth += (value == "(") - (value == ")")
                require(depth > 0, f"{binding}: expected a literal tuple")
            entry = entry[1:-1]
        require(len(entry) >= 3 and entry[1][1] == ",",
                f"{binding}: expected a literal tuple key at OCaml line {entry[0][2] if entry else '?'}")
        kind, value, line, _ = entry[0]
        if key == "line":
            require(kind == "word" and value.isascii() and value.isdecimal() and int(value) > 0,
                    f"{binding}: expected a positive line key at OCaml line {line}")
            name = int(value)
        else:
            require(kind == "string", f"{binding}: expected a literal title at OCaml line {line}")
            try:
                name = title_literal(value)
            except ValueError as exc:
                raise LedgerError(f"{binding}: cannot read title at OCaml line {line}: {exc}") from exc
        names[name].append(line)
    return names


def source_file(root, file, suffix=".ml"):
    nonempty(file, "file")
    path = Path(file)
    require(file.startswith("test/") and path.as_posix() == file and ".." not in path.parts
            and path.suffix == suffix, f"expected a repository-relative {'OCaml' if suffix == '.ml' else suffix} file under test/: {file}")
    path = (root / path).resolve()
    require(path.is_relative_to((root / "test").resolve()) and path.is_file(),
            f"{'OCaml' if suffix == '.ml' else 'test'} file does not exist: {file}")
    return path


def upstream_cases(manifest):
    require(type(manifest["schema_version"]) is int and manifest["schema_version"] == 1,
            "unsupported upstream manifest schema_version")
    suites, packages, ids = {}, {}, set()
    for package in manifest["packages"]:
        name = package["workspace"]
        require(name not in packages, f"duplicate upstream package {name}")
        packages[name] = package["commit"]
        for file in package["files"]:
            if file["kind"] != "suite":
                continue
            key = name, file["path"]
            require(key not in suites, f"duplicate upstream suite {key}")
            require(file["runner"] in ("node", "browser"), f"{key}: unknown upstream runner")
            cases = file["cases"]
            expected = release_cases(name, package["commit"], file["path"], cases)
            require(all(all(case[field] == value for field, value in reference.items())
                        for case, reference in zip(cases, expected)), f"{key}: invalid pinned case identity")
            for case in cases:
                require(case["id"] not in ids, f"duplicate upstream case {case['id']}")
                ids.add(case["id"])
            suites[key] = file
    require(manifest["summary"] == counts(manifest["packages"]), "inconsistent upstream summary")
    return packages, suites


def claim_cases(selection, cases, commit):
    if selection == "all":
        require(cases, "all selector requires a nonempty upstream suite")
        return cases
    ids = unique_strings(selection, "cases")
    by_id = {case["id"]: case for case in cases}
    for case_id in ids:
        require(case_id in by_id, f"unknown case {case_id} in suite at {commit}")
    return [by_id[case_id] for case_id in ids]


def check_claim(root, claim, selected, suite, cache, mapped, registrations):
    status = claim.get("status")
    require(isinstance(status, str) and status in CLAIM_FIELDS, f"unknown status {status!r}")
    needs_registration = status in ("covered", "adapted")
    required = ["cases", "status"]
    if status != "covered":
        required.append("reason")
    if needs_registration:
        required += ["registration", "targets"]
    fields(claim, required)
    reason = {"reason": nonempty(claim["reason"], "reason")} if "reason" in claim else {}
    if not needs_registration:
        for case in selected:
            require(case["id"] not in mapped, f"duplicate case {case['id']}")
            mapped[case["id"]] = {"status": status, **reason}
        return

    targets = unique_strings(claim["targets"], "targets")
    require(set(targets) <= set(TARGETS), f"unknown targets: {targets}")
    require(status != "covered" or suite["runner"] != "browser" or "melange-browser" in targets,
            "direct browser coverage requires the melange-browser target; model tests may be adapted")
    registration = claim["registration"]
    fields(registration, ("file", "binding", "key"), ("name", "prefix"))
    file, binding, key = (nonempty(registration[name], name) for name in ("file", "binding", "key"))
    require(key in ("title", "line"), f"unknown registration key: {key}")
    require("name" not in registration or
            (key == "title" and len(selected) == 1 and "prefix" not in registration),
            "registration.name requires one case, key title, and no prefix")
    require("prefix" not in registration or key == "title", "registration.prefix requires key title")
    name = nonempty(registration["name"], "name") if "name" in registration else None
    prefix = nonempty(registration["prefix"], "prefix") if "prefix" in registration else ""
    path = source_file(root, file)
    cache_key = path, binding, key
    if cache_key not in cache:
        try:
            cache[cache_key] = registrants(ocaml_tokens(path.read_text(encoding="utf-8")), binding, key)
        except LedgerError as exc:
            raise LedgerError(f"{file}: {exc}") from exc
    names = cache[cache_key]
    if key == "line":
        line_counts = Counter(case["line"] for case in suite["cases"])

    for case in selected:
        case_id = case["id"]
        require(case_id not in mapped, f"duplicate case {case_id}")
        require(not case["pending"] or status != "covered",
                f"{case_id}: pending upstream registration cannot be marked covered")
        if key == "line":
            require(line_counts[case["line"]] == 1,
                    f"{case_id}: upstream source line is ambiguous; add an exact title mapping")
            lookup = case["line"]
        else:
            require(case["title"].startswith(prefix), f"{case_id}: upstream title lacks prefix {prefix!r}")
            lookup = name if name is not None else case["title"][len(prefix):]
        matches = names.get(lookup, [])
        require(len(matches) == 1, f"{file} {binding}: {lookup!r} has {len(matches)} matches for {case_id}")
        line = matches[0]
        identity = path, binding, lookup
        previous = registrations.get(identity)
        require(previous is None or previous == status == "adapted",
                f"{file} {binding}: reused direct registration {lookup!r} for {case_id}")
        registrations[identity] = status
        mapped[case_id] = {
            "status": status, **reason, "targets": targets,
            "registration": {"file": file, "binding": binding, "key": key, "value": lookup, "line": line},
        }


def validate_ledger(root, ledger, packages, suites):
    fields(ledger, ("schema_version", "suites"), ("supplemental", "lezer_dependency_suites"))
    require(type(ledger["schema_version"]) is int and ledger["schema_version"] == 1,
            "unsupported coverage ledger schema_version")
    require(isinstance(ledger["suites"], list), "suites must be an array")
    seen, mapped, reviews, cache, registrations = set(), {}, {}, {}, {}
    for index, entry in enumerate(ledger["suites"]):
        try:
            fields(entry, ("package", "path", "commit", "claims"), ("review",))
            key = nonempty(entry["package"], "package"), nonempty(entry["path"], "path")
            require(key in suites, f"unknown upstream suite {key}")
            require(key not in seen, f"duplicate suite {key}")
            seen.add(key)
            commit = packages[key[0]]
            require(entry["commit"] == commit, f"{key}: expected pinned commit {commit}")
            require(isinstance(entry["claims"], list), "claims must be an array")
            suite = suites[key]
            if "review" in entry:
                review = entry["review"]
                fields(review, ("reason", "files"))
                nonempty(review["reason"], "review.reason")
                for file in unique_strings(review["files"], "review.files"):
                    source_file(root, file)
                reviews[key] = review
            require(entry["claims"] or key in reviews, "supply claims or an unresolved review note")
            for claim in entry["claims"]:
                require(isinstance(claim, dict) and "cases" in claim, "claim must have cases")
                selected = claim_cases(claim["cases"], suite["cases"], commit)
                check_claim(root, claim, selected, suite, cache, mapped, registrations)
            if key in reviews:
                require(any(case["id"] not in mapped for case in suite["cases"]),
                        "review note has no remaining missing cases")
        except LedgerError as exc:
            raise LedgerError(f"{LEDGER} suites[{index}]: {exc}") from exc
    return mapped, reviews


def registered_titles(root, registration, tokens):
    fields(registration, ("file", "binding"))
    path = source_file(root, registration["file"])
    binding = nonempty(registration["binding"], "binding")
    if path not in tokens:
        tokens[path] = ocaml_tokens(path.read_text(encoding="utf-8"))
    names = registrants(tokens[path], binding, "title")
    require(names and all(len(lines) == 1 for lines in names.values()),
            f"{binding}: expected unique registered titles")
    return [{"title": title, "line": lines[0]} for title, lines in names.items()]


def lezer_registration(root, registration, tokens):
    if "fixture" not in registration:
        cases = registered_titles(root, registration, tokens)
        return registration["file"], registration["binding"], cases
    fields(registration, ("fixture",))
    file = registration["fixture"]
    path = source_file(root, file, ".txt")
    cases = [
        {"title": line[2:], "line": number}
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1)
        if line.startswith("# ")
    ]
    require(cases and len({case["title"] for case in cases}) == len(cases),
            f"{file}: expected unique fixture titles")
    return file, None, cases


def validate_lezer_dependencies(root, entries):
    group = "lezer_dependency_suites"
    require(isinstance(entries, list), f"{group} must be an array")
    if not entries:
        return []
    pins = {
        entry["npm_package"]: entry["commit"]
        for entry in load_json(root / LANGUAGE_INVENTORY)["lezer_packages"]
    }
    seen, results, tokens = set(), [], {}
    for index, entry in enumerate(entries):
        try:
            fields(entry, ("package", "commit", "targets", "registration", "case_count"))
            package = nonempty(entry["package"], "package")
            require(package in pins and entry["commit"] == pins[package],
                    f"expected a pinned package commit for {package}")
            targets = unique_strings(entry["targets"], "targets")
            require(set(targets) <= set(TARGETS), "unknown target")
            registration = entry["registration"]
            file, binding, cases = lezer_registration(root, registration, tokens)
            identity = package, file, binding
            require(identity not in seen, f"duplicate suite {identity}")
            seen.add(identity)
            count = entry["case_count"]
            require(type(count) is int and len(cases) == count,
                    f"{identity}: case_count {count} differs from {len(cases)} registered titles")
            results.append({**entry, "cases": cases})
        except LedgerError as exc:
            raise LedgerError(f"{LEDGER} {group}[{index}]: {exc}") from exc
    return results


def validate_supplemental(root, entries, packages):
    require(isinstance(entries, list), "supplemental must be an array")
    supplemental, tokens = {}, {}
    for entry in entries:
        fields(entry, ("package", "commit", "targets", "registration", "scope", "gap"),
               ("additional_suites",))
        package = nonempty(entry["package"], "supplemental.package")
        require(package in packages and entry["commit"] == packages[package],
                f"supplemental {package}: expected a pinned package and commit")
        require(package not in supplemental, f"duplicate supplemental package {package}")
        targets = unique_strings(entry["targets"], "targets")
        require(set(targets) <= set(TARGETS), f"unknown targets: {targets}")
        cases = registered_titles(root, entry["registration"], tokens)
        nonempty(entry["scope"], "scope")
        nonempty(entry["gap"], "gap")
        result = {**entry, "cases": cases}
        if "additional_suites" in entry:
            additional = entry["additional_suites"]
            require(isinstance(additional, list), "additional_suites must be an array")
            suites = []
            seen = {(entry["registration"]["file"], entry["registration"]["binding"])}
            for suite in additional:
                fields(suite, ("targets", "registration"))
                suite_targets = unique_strings(suite["targets"], "targets")
                require(set(suite_targets) <= set(TARGETS), f"unknown targets: {suite_targets}")
                suite_cases = registered_titles(root, suite["registration"], tokens)
                identity = suite["registration"]["file"], suite["registration"]["binding"]
                require(identity not in seen, f"duplicate supplemental registration {identity}")
                seen.add(identity)
                suites.append({**suite, "cases": suite_cases})
            result["additional_suites"] = suites
        supplemental[package] = result
    return supplemental


def summarize(cases):
    counter = Counter(case["status"] for case in cases)
    return {status: counter[status] for status in STATUSES}


def build_report(root, packages, suites, mapped, reviews):
    results = {name: {"package": name, "commit": commit, "suites": []} for name, commit in packages.items()}
    requirements = []
    for (name, path), suite in suites.items():
        cases = [{**case, **mapped.get(case["id"], {"status": "missing"})} for case in suite["cases"]]
        totals = summarize(cases)
        results[name]["suites"].append({
            "path": path, "runner": suite["runner"], "counts": totals, "cases": cases,
        })
        if totals["missing"]:
            review = reviews.get((name, path))
            candidates = sorted({file.relative_to(root).as_posix()
                                 for folder in (root / "test/upstream" / name, root / "test" / name)
                                 for file in folder.rglob("*.ml")})
            if review:
                candidates = sorted(set(candidates) | set(review["files"]))
            requirements.append({
                "package": name, "commit": packages[name], "path": path, "runner": suite["runner"],
                "case_ids": [case["id"] for case in cases if case["status"] == "missing"],
                "reason": review["reason"] if review else "No validated ledger claim for these case IDs.",
                "candidate_files": candidates,
                "ledger": LEDGER, "required_fields": CLAIM_FIELDS,
            })
    all_cases = []
    for package in results.values():
        cases = [case for suite in package["suites"] for case in suite["cases"]]
        package["counts"] = summarize(cases)
        all_cases.extend(cases)
    return {
        "schema_version": 1, "counts": summarize(all_cases), "packages": list(results.values()),
        "manual_requirements": requirements,
    }


def coverage_table(report):
    rows = [
        "| Upstream workspace | Covered | Adapted | Blocked | Out of scope | Missing |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ]
    for package in report["packages"]:
        totals = package["counts"]
        if any(totals.values()):
            columns = " | ".join(str(totals[status]) for status in STATUSES)
            rows.append(f"| {package['package']} | {columns} |")
    columns = " | ".join(str(report["counts"][status]) for status in STATUSES)
    rows.append(f"| **Total** | {columns} |")
    return "\n".join(rows)


def validate(root, write_matrix=False):
    manifest = load_json(root / MANIFEST)
    packages, suites = upstream_cases(manifest)
    matrix_path = root / MATRIX
    matrix = matrix_path.read_text(encoding="utf-8")
    start, stop = section(matrix, BEGIN, END)
    require(matrix[start:stop] == f"\n\n{matrix_table(manifest['packages'])}\n\n",
            f"{MATRIX}: release inventory differs from the pinned manifest")
    ledger = load_json(root / LEDGER)
    mapped, reviews = validate_ledger(root, ledger, packages, suites)
    supplemental = validate_supplemental(root, ledger.get("supplemental", []), packages)
    report = build_report(root, packages, suites, mapped, reviews)
    for package in report["packages"]:
        if package["package"] in supplemental:
            package["supplemental"] = supplemental[package["package"]]
    report["lezer_dependency_suites"] = validate_lezer_dependencies(
        root, ledger.get("lezer_dependency_suites", [])
    )
    start, stop = section(matrix, COVERAGE_BEGIN, COVERAGE_END)
    expected = f"\n\n{coverage_table(report)}\n\n"
    if matrix[start:stop] != expected:
        require(write_matrix, f"{MATRIX}: stale OCaml case coverage table; rerun with --write-matrix")
        matrix_path.write_text(matrix[:start] + expected + matrix[stop:], encoding="utf-8")
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write-matrix", action="store_true", help="refresh the generated OCaml coverage table")
    parser.add_argument("--require-complete-ledger", action="store_true", help="exit 2 for unclassified cases")
    args = parser.parse_args()
    try:
        report = validate(ROOT, write_matrix=args.write_matrix)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        print(json.dumps({"schema_version": 1, "error": str(exc)}))
        return 1
    print(json.dumps(report, indent=2))
    return 2 if args.require_complete_ledger and report["counts"]["missing"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
