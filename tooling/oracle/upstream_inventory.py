"""Build and inventory the pinned CodeMirror 6 oracle workspace."""

import argparse
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
import csv
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile


TOOLING = Path(__file__).resolve().parent
ROOT = TOOLING.parents[1]
ORACLE = ROOT / "test" / "oracle"
PINS = TOOLING / "upstream-pins.json"
LOCK = ORACLE / "codemirror-upstream-npm-lock.json"
CAPTURE = ORACLE / "codemirror-upstream-case-ledger.csv"
MANIFEST = ORACLE / "codemirror-upstream-manifest.json"
MATRIX = ROOT / "docs" / "parity-matrix.md"
UPSTREAM = "https://code.haverbeke.berlin/codemirror"
RUNNERS = ("node", "browser")
BEGIN = "<!-- BEGIN GENERATED UPSTREAM RELEASE INVENTORY -->"
END = "<!-- END GENERATED UPSTREAM RELEASE INVENTORY -->"


def run(*args, cwd=None):
    return subprocess.check_output(args, cwd=cwd)


def git(path, *args):
    return run("git", "-C", path, *args)


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def verify_checkout(path, commit):
    if not path.is_dir() or Path(git(path, "rev-parse", "--show-toplevel").decode().strip()).resolve() != path:
        raise ValueError(f"Missing upstream checkout at {path}. Run with --prepare.")
    actual = git(path, "rev-parse", "HEAD").decode().strip()
    if actual != commit:
        raise ValueError(f"{path}: expected {commit}, found {actual}")
    if git(path, "status", "--porcelain", "--untracked-files=no"):
        raise ValueError(f"Tracked changes in upstream checkout {path}")


def prepare_checkout(path, repository, commit, tag=None):
    if not path.exists():
        with tempfile.TemporaryDirectory(prefix=".oracle-", dir=path.parent) as scratch:
            clone = Path(scratch) / "clone"
            url = f"{UPSTREAM}/{repository}"
            ref = f"refs/tags/{tag}:refs/tags/{tag}" if tag else commit
            run("git", "init", "--quiet", clone)
            git(clone, "remote", "add", "origin", url)
            git(clone, "fetch", "--quiet", "--depth=1", "origin", ref)
            git(clone, "checkout", "--quiet", "--detach", "FETCH_HEAD")
            verify_checkout(clone, commit)
            clone.rename(path)
    verify_checkout(path, commit)


def verify_or_prepare(workspace, pins, prepare):
    if prepare:
        workspace.parent.mkdir(parents=True, exist_ok=True)
        prepare_checkout(workspace, "dev", pins["dev"])

        def clone(item):
            name, pin = item
            prepare_checkout(workspace / name, pin.get("repository", name), pin["commit"], pin["tag"])

        with ThreadPoolExecutor(max_workers=8) as pool:
            list(pool.map(clone, pins["packages"].items()))
        locked = workspace / "package-lock.json"
        if locked.exists() and locked.read_bytes() != LOCK.read_bytes():
            raise ValueError(f"{locked}: use a workspace with the committed oracle lock")
        locked.write_bytes(LOCK.read_bytes())
        subprocess.run(["npm", "ci", "--ignore-scripts", "--no-audit", "--no-fund"], cwd=workspace, check=True)
    else:
        verify_checkout(workspace, pins["dev"])
        for name, pin in pins["packages"].items():
            verify_checkout(workspace / name, pin["commit"])
    locked = workspace / "package-lock.json"
    if not locked.is_file() or locked.read_bytes() != LOCK.read_bytes() or not (workspace / "node_modules").is_dir():
        raise ValueError("Missing or changed npm workspace installation. Run with --prepare.")


def release_cases(package, commit, path, registrations):
    occurrences = Counter()
    cases = []
    for row in sorted(registrations, key=lambda case: (case["line"], case["title"])):
        line, title = row["line"], row["title"]
        occurrences[line, title] += 1
        occurrence = occurrences[line, title]
        key = json.dumps([package, commit, path, line, title, occurrence], ensure_ascii=True, separators=(",", ":"))
        cases.append({
            "id": "cm6:" + sha256(key.encode("utf-8")),
            "line": line,
            "title": title,
            "occurrence": occurrence,
            "pending": row["pending"],
        })
    return cases


def tracked_test_paths(repo):
    raw = git(repo, "ls-tree", "-r", "-z", "--name-only", "HEAD", "--", "test")
    return sorted(path for path in raw.decode().split("\0") if path)


def source_file(repo, path, base_url, commit):
    source = git(repo, "show", f"HEAD:{path}")
    return {
        "path": path,
        "sha256": sha256(source),
        "source_url": f"{base_url}/src/commit/{commit}/{path}",
    }


def release_packages(workspace, pins, discovery):
    if set(discovery["packages"]) != set(pins["packages"]) or len(discovery["packages"]) != len(pins["packages"]):
        raise ValueError("Upstream dev package discovery disagrees with the package pins")

    discovered_files = {}
    for runner, files in discovery["files"].items():
        for path in files:
            if path in discovered_files:
                raise ValueError(f"Duplicate discovered suite: {path}")
            discovered_files[path] = runner
    registrations = defaultdict(list)
    for row in discovery["cases"]:
        if discovered_files.get(row["file"]) != row["runner"]:
            raise ValueError(f"Unexpected registration source or runner: {row}")
        registrations[row["file"]].append(row)

    packages = []
    seen = set()
    for name in discovery["packages"]:
        repo = workspace / name
        pin = pins["packages"][name]
        repository = pin.get("repository", name)
        url = f"{UPSTREAM}/{repository}"
        commit = pin["commit"]
        package_json = json.loads(git(repo, "show", "HEAD:package.json"))
        if package_json["version"] != pin["tag"]:
            raise ValueError(f"{name}: package.json version differs from pinned tag")
        package = {
            "workspace": name, "npm_package": package_json["name"], "repository": url,
            "tag": pin["tag"], "commit": commit, "files": [],
        }
        for path in tracked_test_paths(repo):
            item = source_file(repo, path, url, commit)
            match = re.fullmatch(r"test/(web)?test-.*\.ts", path)
            if match:
                expected = "browser" if match[1] else "node"
                relative = f"{name}/{path}"
                if discovered_files.get(relative) != expected or not registrations[relative]:
                    raise ValueError(f"Tracked suite did not register in {expected}: {relative}")
                seen.add(relative)
                item.update(kind="suite", runner=expected,
                            cases=release_cases(name, commit, path, registrations[relative]))
                if relative == "autocomplete/test/webtest-autocomplete.ts":
                    if len(item["cases"]) != 1:
                        raise ValueError("Expected one enclosing autocomplete registration")
                    item["cases"][0]["named_scenarios"] = discovery["autocompleteScenarios"]
            else:
                item["kind"] = "support" if path.endswith((".ts", ".js")) else "fixture"
            package["files"].append(item)
        packages.append(package)
    extra = set(discovered_files) - seen
    if extra:
        raise ValueError(f"Upstream runner loaded untracked suite files: {', '.join(sorted(extra))}")
    return packages


def compare_capture(packages):
    """Compare registration identities across revisions, keeping run evidence in the CSV."""
    with CAPTURE.open(encoding="utf-8", newline="") as file:
        rows = list(csv.DictReader(file))
    provenance = defaultdict(set)
    historical = Counter()
    outcomes = {engine: Counter() for engine in ("node", "chrome", "firefox")}
    for row in rows:
        package = row["package"]
        match = re.fullmatch(rf"{re.escape(UPSTREAM)}/([^/]+)/src/commit/([a-f0-9]{{40}})/(.+)#L(\d+)",
                             row["upstream_source"])
        expected_repo = "basic-setup" if package == "codemirror" else package
        if (not match or match[1] != expected_repo or match[3] != row["source_file"] or
                match[4] != row["line"] or row["runner"] not in RUNNERS):
            raise ValueError(f"Invalid historical capture provenance: {row}")
        provenance[package].add(match[2])
        historical[package, row["runner"], row["source_file"], row["mocha_full_title"]] += 1
        for engine, counts in outcomes.items():
            result = row[f"{engine}_capture"]
            if result:
                counts[result] += 1

    release = Counter(
        (package["workspace"], file["runner"], file["path"], case["title"])
        for package in packages for file in package["files"] if file["kind"] == "suite"
        for case in file["cases"]
    )
    intersection = release & historical
    historical_only = historical - release
    release_only = release - historical
    comparison = {}
    for package in packages:
        name = package["workspace"]
        if name not in provenance and not any(key[0] == name for key in release):
            continue
        comparison[name] = {
            "source_commits": sorted(provenance[name]),
            "matched": sum(count for key, count in intersection.items() if key[0] == name),
            "historical_only": sum(count for key, count in historical_only.items() if key[0] == name),
            "release_only": sum(count for key, count in release_only.items() if key[0] == name),
        }
    return {
        "path": CAPTURE.relative_to(ROOT).as_posix(),
        "sha256": sha256(CAPTURE.read_bytes()),
        "matching_fields": ["workspace", "runner", "path", "title"],
        "rows": len(rows),
        "outcomes": {engine: dict(sorted(counts.items())) for engine, counts in outcomes.items()},
        "matched": sum(intersection.values()),
        "historical_only": sum(historical_only.values()),
        "release_only": sum(release_only.values()),
        "packages": comparison,
    }


def counts(packages):
    summary = {runner: {"files": 0, "cases": 0, "pending": 0} for runner in RUNNERS}
    assets = Counter({"support": 0, "fixture": 0})
    tested = 0
    for package in packages:
        has_cases = False
        for file in package["files"]:
            if file["kind"] == "suite":
                row = summary[file["runner"]]
                row["files"] += 1
                row["cases"] += len(file["cases"])
                row["pending"] += sum(case["pending"] for case in file["cases"])
                has_cases = True
            else:
                assets[file["kind"]] += 1
        tested += has_cases
    return {"packages": len(packages), "packages_with_suites": tested, **summary, **assets}


def matrix_table(packages):
    lines = [
        "| Upstream repository | Release | Commit | Node files / cases | Browser files / cases | Support / fixture files |",
        "| --- | --- | --- | ---: | ---: | ---: |",
    ]
    for package in packages:
        name = package["repository"].rsplit("/", 1)[-1]
        if name != package["workspace"]:
            name = f"`{name}` (`{package['workspace']}` package)"
        else:
            name = f"`{name}`"
        commit = package["commit"]
        commit_link = f"[`{commit}`]({package['repository']}/commit/{commit})"
        results = counts([package])
        node, browser = (f"{results[runner]['files']} / {results[runner]['cases']}" for runner in RUNNERS)
        lines.append(f"| {name} | `{package['tag']}` | {commit_link} | {node} | {browser} | "
                     f"{results['support']} / {results['fixture']} |")
    results = counts(packages)
    node, browser = (f"{results[runner]['files']} / {results[runner]['cases']}" for runner in RUNNERS)
    lines.append(f"| **Total** | | | **{node}** | **{browser}** | "
                 f"**{results['support']} / {results['fixture']}** |")
    return "\n".join(lines)


def outputs(manifest):
    current = MATRIX.read_text(encoding="utf-8")
    before, begin, body = current.partition(BEGIN)
    _, end, after = body.partition(END)
    if not begin or not end or BEGIN in body or END in after:
        raise ValueError("Missing or duplicated release inventory markers in the parity matrix")
    yield MANIFEST, json.dumps(manifest, ensure_ascii=True, indent=2) + "\n"
    yield MATRIX, f"{before}{begin}\n\n{matrix_table(manifest['packages'])}\n\n{end}{after}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workspace", type=Path, required=True, help="external directory for upstream dev and packages")
    parser.add_argument("--prepare", action="store_true", help="clone missing checkouts and run locked npm ci")
    parser.add_argument("--browser", choices=("chrome", "firefox"), default="chrome")
    parser.add_argument("--check", action="store_true", help="fail if tracked outputs differ")
    args = parser.parse_args()
    workspace = args.workspace.resolve()
    if workspace == ROOT or ROOT in workspace.parents:
        parser.error("--workspace must be outside the codemirror-ml checkout")
    pins = json.loads(PINS.read_text(encoding="utf-8"))
    verify_or_prepare(workspace, pins, args.prepare)
    discovery = json.loads(run("node", TOOLING / "discover_upstream_cases.cjs", workspace, args.browser))
    packages = release_packages(workspace, pins, discovery)
    manifest = {
        "schema_version": 1,
        "dev": {"repository": f"{UPSTREAM}/dev", "commit": pins["dev"]},
        "npm_lock": {"path": LOCK.relative_to(ROOT).as_posix(), "sha256": sha256(LOCK.read_bytes())},
        "summary": counts(packages),
        "historical_capture": compare_capture(packages),
        "packages": packages,
    }
    stale = []
    for file, content in outputs(manifest):
        if args.check:
            if not file.exists() or file.read_bytes() != content.encode("utf-8"):
                stale.append(file.relative_to(ROOT).as_posix())
        else:
            file.write_bytes(content.encode("utf-8"))
    if stale:
        raise ValueError(f"Stale oracle outputs: {', '.join(stale)}")
    summary = manifest["summary"]
    differences = manifest["historical_capture"]
    print(f"{summary['packages']} packages, {summary['packages_with_suites']} with suites")
    for runner in RUNNERS:
        row = summary[runner]
        print(f"{runner}: {row['cases']} cases in {row['files']} suites ({row['pending']} pending)")
    print(f"{summary['support']} support files, {summary['fixture']} fixture files")
    print(f"Historical title reconciliation: {differences['matched']} matched, "
          f"{differences['historical_only']} historical only, {differences['release_only']} release only")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error))
