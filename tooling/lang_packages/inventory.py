"""Generate the pinned CodeMirror language and theme inventory."""

import argparse
import base64
from concurrent.futures import ThreadPoolExecutor
import hashlib
import io
import json
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile
from urllib.request import urlopen


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE.parent / "oracle"))
import upstream_inventory as oracle


LEZER_UPSTREAM = "https://code.haverbeke.berlin/lezer"
LEZER_PINS = HERE / "lezer-source-pins.json"
LOCAL_PINS = HERE / "local-build-pins.json"
MANIFEST = oracle.ORACLE / "codemirror-language-packages.json"
COMMON_LEZER = {"@lezer/common", "@lezer/lr", "@lezer/highlight"}
BUILD_TOOLS = ("acorn", "@codemirror/buildhelper", "@lezer/generator", *sorted(COMMON_LEZER))
HIGHLIGHT = re.compile(r"\b(?:(?:styleTags|HighlightStyle\.define|Tag\.define)\s*\(|style:\s*(?:\{|t\.))")
MIXING = re.compile(r"\b(?:parseMixed|configureNesting|parseCode)\s*\(")


def json_bytes(value, pretty=False):
    options = {"indent": 2} if pretty else {"separators": (",", ":")}
    return (json.dumps(value, ensure_ascii=True, **options) + "\n").encode("ascii")


def is_official_language(workspace):
    return workspace.startswith("lang-") or workspace in {"legacy-modes", "theme-one-dark"}


def outside_repo(path):
    path = path.resolve()
    if path == ROOT or ROOT in path.parents:
        raise ValueError(f"Use a location outside the CodeMirror ML repository: {path}")
    return path


def lezer_checkout(root, name, pin, prepare):
    slug = name.split("/")[1]
    path = root / slug
    url = f"{LEZER_UPSTREAM}/{pin.get('repository', slug)}"
    commit = pin["commit"]
    if prepare and not path.exists():
        with tempfile.TemporaryDirectory(prefix=".source-", dir=root) as scratch:
            clone = Path(scratch) / "clone"
            oracle.run("git", "init", "--quiet", clone)
            oracle.git(clone, "fetch", "--quiet", "--depth=1", url, commit)
            oracle.git(clone, "checkout", "--quiet", "--detach", "FETCH_HEAD")
            oracle.verify_checkout(clone, commit)
            clone.rename(path)
    oracle.verify_checkout(path, commit)
    return path, url


def tracked_sources(repo):
    file_names = oracle.git(repo, "ls-tree", "-rz", "--name-only", "HEAD").decode().split("\0")
    files = [path for path in file_names if path and (
        path.startswith(("src/", "mode/", "test/")) or path.endswith(".grammar")
        or path in {"package.json", "LICENSE", "LICENSE.md", "COPYING"}
        or path.startswith(("build.", "rollup.config."))
    )]
    if any("\n" in path for path in files):
        raise ValueError(f"{repo}: unsupported newline in a tracked path")
    requests = "".join(f"HEAD:{path}\n" for path in files).encode()
    result = subprocess.run(["git", "-C", repo, "cat-file", "--batch"],
                            input=requests, capture_output=True, check=True)
    stream = io.BytesIO(result.stdout)
    blobs = {}
    for path in files:
        _, kind, size = stream.readline().split()
        if kind != b"blob":
            raise ValueError(f"{repo}: {path} is not a blob")
        blobs[path] = stream.read(int(size))
        if stream.read(1) != b"\n":
            raise ValueError(f"{repo}: truncated blob {path}")
    return blobs


def locked_package(lock, name, workspace=None):
    entry = lock.get(f"{workspace}/node_modules/{name}") if workspace else None
    entry = entry or lock[f"node_modules/{name}"]
    if entry.get("link"):
        return {"workspace": entry["resolved"], "version": lock[entry["resolved"]]["version"]}
    return {key: entry[key] for key in ("version", "resolved", "integrity")}


def dependencies(metadata, lock, workspace=None):
    return {
        key: {name: {"range": spec, **locked_package(lock, name, workspace)}
              for name, spec in sorted(metadata[key].items())}
        for key in ("dependencies", "devDependencies", "peerDependencies", "optionalDependencies")
        if metadata.get(key)
    }


def source_role(path):
    if path.endswith(".grammar"):
        return "grammar"
    if path.endswith(".d.ts"):
        return "declaration"
    if path.startswith(("build.", "rollup.config.")):
        return "build"
    if re.search(r"\.(?:[cm]?js|ts)$", path):
        return "module"
    return "other"


def locations(blobs, pattern):
    matches = []
    for path, blob in blobs.items():
        if path.startswith("test/") or source_role(path) != "module":
            continue
        lines = [i for i, line in enumerate(blob.decode().splitlines(), 1) if pattern.search(line)]
        if lines:
            matches.append({"path": path, "lines": lines})
    return matches


def source_inventory(blobs, metadata, url, commit):
    def file(path):
        return {"path": path, "sha256": oracle.sha256(blobs[path])}

    sources = [
        {**file(path), "role": source_role(path)}
        for path in blobs if path.startswith(("src/", "mode/")) or source_role(path) in {"grammar", "build"}
    ]
    result = {
        "repository": url,
        "commit": commit,
        "license": {
            "id": metadata.get("license"),
            "files": [file(path) for path in ("LICENSE", "LICENSE.md", "COPYING") if path in blobs]
        },
        "package_json_sha256": file("package.json")["sha256"],
        "sources": sources,
        "entry_points": {key: metadata[key] for key in ("main", "module", "types", "exports") if key in metadata},
        "build_scripts": metadata.get("scripts", {}),
        "highlight_sources": locations(blobs, HIGHLIGHT),
        "mixed_parser_sources": locations(blobs, MIXING),
    }
    stream_modes = [source["path"] for source in sources
                    if source["path"].startswith("mode/") and source["role"] == "module"]
    if stream_modes:
        result["stream_mode_subpaths"] = [f"./{path[:-3]}" for path in stream_modes]
        result["stream_token_sources"] = stream_modes
    return result


def official_tests(blobs, package):
    paths = {path: blob for path, blob in blobs.items() if path.startswith("test/")}
    tests = package["files"]
    if set(paths) != {test["path"] for test in tests}:
        raise ValueError(f"{package['workspace']}: tracked test paths differ from release oracle")
    counts = {key: {"files": 0, "cases": 0, "pending": 0} for key in oracle.RUNNERS}
    files = []
    for test in tests:
        item = {key: test[key] for key in ("path", "kind", "sha256")}
        if oracle.sha256(paths[item["path"]]) != item["sha256"]:
            raise ValueError(f"{package['workspace']}: changed test {item['path']}")
        if item["kind"] == "suite":
            lane = test["runner"]
            item.update(runner=lane, cases=len(test["cases"]),
                        pending=sum(case["pending"] for case in test["cases"]))
            counts[lane]["files"] += 1
            counts[lane]["cases"] += item["cases"]
            counts[lane]["pending"] += item["pending"]
        files.append(item)
    return {"runners": counts, "files": files}


def read_parser_artifacts(cache, package, artifact, module_path, prepare):
    archive = cache / f"{package.replace('/', '-')}-{artifact['version']}.tgz"
    if prepare and not archive.exists():
        with urlopen(artifact["resolved"], timeout=45) as response:
            data = response.read()
    else:
        data = archive.read_bytes()
    actual = "sha512-" + base64.b64encode(hashlib.sha512(data).digest()).decode()
    if actual != artifact["integrity"]:
        raise ValueError(f"{package}: npm tarball SHA-512 mismatch")
    if not archive.exists():
        write_atomic(archive, data)
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as tar:
        paths = [module_path, *sorted(
            name.removeprefix("package/") for name in tar.getnames()
            if re.fullmatch(r"package/src/[^/]*(?:parser|\.grammar)(?:\.terms)?\.js", name)
        )]
        modules = {}
        for path in paths:
            member = tar.getmember(f"package/{path}")
            if not member.isfile():
                raise ValueError(f"{package}: expected a regular npm module at {path}")
            modules[path] = tar.extractfile(member).read()
    return modules


def gram_inputs(blobs):
    return [{"path": path, "source": blob.decode()} for path, blob in blobs.items()
            if path.endswith(".grammar")]


def parse_bundle(record, blobs, cache, prepare):
    module_path = record["entry_points"]["module"]
    modules = read_parser_artifacts(cache, record["npm_package"], record["npm_artifact"], module_path, prepare)
    record["published_parser_modules"] = [
        {"path": path, "sha256": oracle.sha256(blob), "kind": (
            "esm_bundle" if path == module_path else "terms" if path.endswith(".terms.js") else "parser"
        )}
        for path, blob in modules.items()
    ]
    terms = next((blob.decode() for path, blob in modules.items() if path.endswith(".terms.js")), None)
    return {
        "package": record["npm_package"], "bundle": modules[module_path].decode(),
        "grammars": gram_inputs(blobs), "published_terms": terms,
    }


def blockage(code, **details):
    return {"code": code, **details}


SPECIAL_PACKAGES = {
    "lang-markdown": ("handwritten_markdown_parser", "port_incremental_markdown_and_extensions"),
    "legacy-modes": ("stream_modes", "port_stream_mode_state_machines"),
    "theme-one-dark": ("editor_theme", "port_theme_styles_and_highlight_precedence"),
}


def official_record(package, workspace, pins, local_pins, lock, cache, prepare):
    name = package["workspace"]
    path = workspace / name
    pin = pins[name]
    version, commit = pin["tag"], pin["commit"]
    oracle.verify_checkout(path, commit)
    blobs = tracked_sources(path)
    metadata = json.loads(blobs["package.json"])
    url = f"{oracle.UPSTREAM}/{pin.get('repository', name)}"
    if (metadata["version"], metadata["name"], url, version, commit) != (
            package["tag"], package["npm_package"], package["repository"], package["tag"], package["commit"]):
        raise ValueError(f"{name}: source metadata differs from the release oracle")
    deps = dependencies(metadata, lock, name)
    parser_dependencies = sorted(
        dep for dep in deps.get("dependencies", {}) if dep.startswith("@lezer/") and dep not in COMMON_LEZER
    )
    have_grammar = bool(gram_inputs(blobs))
    if have_grammar != (name in local_pins):
        raise ValueError(f"{name}: update local npm artifact pins to match the grammar roster")
    kind, blocker = SPECIAL_PACKAGES.get(name, ("lr_language", "port_codemirror_language_adapter"))
    record = {
        "workspace": name, "npm_package": metadata["name"], "version": version, "kind": kind,
        **source_inventory(blobs, metadata, url, commit),
        "dependencies": deps,
        "parser_dependencies": parser_dependencies,
        "tests": official_tests(blobs, package),
        "parser_assets": [],
        "blockages": [],
    }
    record["blockages"].append(blockage(blocker, source_paths=[
        file["path"] for file in record["sources"] if file["role"] == "module"
    ]))
    if have_grammar:
        record["npm_artifact"] = {
            "version": version,
            "resolved": f"https://registry.npmjs.org/{metadata['name']}/-/{name}-{version}.tgz",
            **local_pins[name]
        }
        return record, parse_bundle(record, blobs, cache, prepare)
    return record, None


def lezer_record(name, pin, root, lock, cache, prepare):
    path, url = lezer_checkout(root, name, pin, prepare)
    blobs = tracked_sources(path)
    metadata = json.loads(blobs["package.json"])
    locked = locked_package(lock, name)
    if (metadata["name"], metadata["version"]) != (name, pin["version"]) or locked["version"] != pin["version"]:
        raise ValueError(f"{name}: Lezer release source and oracle lock disagree")
    record = {
        "npm_package": name, "version": pin["version"],
        **source_inventory(blobs, metadata, url, pin["commit"]),
        "npm_artifact": locked,
        "dependency_ranges": {
            key: metadata[key] for key in ("dependencies", "devDependencies", "peerDependencies")
            if metadata.get(key)
        },
        "upstream_test_sources": [
            {"path": path, "sha256": oracle.sha256(blob)} for path, blob in blobs.items()
            if path.startswith("test/")
        ],
        "parser_assets": [],
        "blockages": [],
    }
    if name == "@lezer/generator":
        record["kind"] = "build_tool"
        return record, None
    if name == "@lezer/markdown":
        record["kind"] = "handwritten_markdown_parser"
        record["blockages"].append(blockage("no_lr_tables_handwritten_markdown"))
        return record, None
    record["kind"] = "lr_grammar"
    return record, parse_bundle(record, blobs, cache, prepare)


def write_atomic(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as output:
        temporary = Path(output.name)
        try:
            output.write(data)
            output.close()
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def decode_u16_table(encoded):
    """Decode a v14 string for artifact comparison only."""
    data = []
    current = 0
    pending = False
    for char in encoded:
        if char == "~" and not pending:
            data.append(0xFFFF)
            continue
        code = ord(char)
        if not 32 <= code <= 125 or code in (34, 92):
            raise ValueError("Invalid character in serialized LR table")
        digit = code - 32 - (code > 34) - (code > 92)
        current = current * 46 + digit % 46
        pending = digit < 46
        if not pending:
            data.append(current)
            current = 0
    if pending or not data or data[0] != len(data) - 1 or any(n > 0xFFFF for n in data[1:]):
        raise ValueError("Invalid serialized LR table length or data")
    return data[1:]


def token_precedence_equivalent(generated, published):
    """Recognize a duplicate in the trailing token precedence list only."""
    offset = generated["tokenPrec"]
    first, second = [decode_u16_table(spec["stateData"]) for spec in (generated, published)]
    if offset >= min(len(first), len(second)) or first[:offset] != second[:offset]:
        return False
    if first[-1] != 0xFFFF or second[-1] != 0xFFFF:
        return False
    one, two = first[offset:-1], second[offset:-1]
    if 0xFFFF in one or 0xFFFF in two:
        return False
    # Lezer's overrides compares the positions of first occurrences and treats
    # absent terms specially. Dropping repeated entries preserves that ordering.
    return list(dict.fromkeys(one)) == list(dict.fromkeys(two))


def parser_assets(record, result):
    published = result["published"]
    generated = result["generated"]
    if len(published) != len(generated) or not published:
        raise ValueError(f"{record['npm_package']}: published and generated LR parser counts differ")
    namespace = record["npm_package"].removeprefix("@")
    used = set()
    for path, parser in generated.items():
        # Published bundles rename local bindings. All literal data and ordered
        # binding slots must still agree, including specialization lookup maps.
        def difference(other):
            tables = parser["tables"]
            second = other["tables"]
            return sorted(
                key for key in tables.keys() | second.keys()
                if (list(tables[key].items()) != list(second[key].items()) if key == "topRules"
                    else tables.get(key) != second.get(key))
            )

        candidates = [(difference(other), index, other)
                      for index, other in enumerate(published) if index not in used]
        differing, index, other = min(candidates, key=lambda candidate: len(candidate[0]))
        used.add(index)
        equivalent_precedence = differing == ["stateData"] and token_precedence_equivalent(
            parser["tables"], other["tables"]
        )
        file_name = f"{namespace}/{Path(path).stem}.lr.json"
        use_generated = not differing or equivalent_precedence
        published_terms_match = None
        if result["published_terms"] is not None:
            published_terms_match = result["published_terms"] == parser["terms"]
            if not published_terms_match:
                use_generated = False
        selected = parser if use_generated else other
        data = {
            "schema_version": 1, "package": record["npm_package"], "source_commit": record["commit"],
            "grammar": path, "origin": "generated_grammar" if use_generated else "published_module",
            "tables": selected["tables"],
            "terms": parser["terms"] if use_generated else result["published_terms"],
            "bindings": selected["bindings"],
        }
        blockages = [
            blockage("unported_lr_binding", id=i, **binding)
            for i, binding in enumerate(selected["bindings"])
        ]
        if data["terms"] is None:
            blockages.append(blockage("unverified_generated_terms_for_published_tables", fields=differing))
        blob = json_bytes(data)
        record["parser_assets"].append({
            "path": file_name, "grammar": path, "origin": data["origin"], "bytes": len(blob),
            "sha256": oracle.sha256(blob), "lr_format": selected["tables"]["version"],
            "top_rules": list(selected["tables"]["topRules"]),
            "generated_modules": [
                {"path": f"{path}.js", "sha256": parser["parser_sha256"]},
                {"path": f"{path}.terms.js", "sha256": parser["terms_sha256"]},
            ],
            "published_comparison": {
                "binding": other["name"], "line": other["line"],
                "differing_fields": differing,
                "static_tables": ("duplicate_token_precedence_entries" if equivalent_precedence
                                  else "identical" if not differing else "different"),
                "standalone_terms_match": published_terms_match,
            },
            "status": "data_with_blockages" if blockages else "static_data",
            "blockages": blockages,
        })
        yield file_name, blob


def generate(workspace, lezer, cache, prepare):
    pins = json.loads(oracle.PINS.read_bytes())
    local_pins = json.loads(LOCAL_PINS.read_bytes())
    lezer_pins = json.loads(LEZER_PINS.read_bytes())
    lock = json.loads(oracle.LOCK.read_bytes())["packages"]
    manifest = json.loads(oracle.MANIFEST.read_bytes())
    if manifest["dev"]["commit"] != pins["dev"] or manifest["npm_lock"]["sha256"] != oracle.sha256(oracle.LOCK.read_bytes()):
        raise ValueError("The release manifest disagrees with the harness or npm lock")
    if prepare and not (workspace / "node_modules").is_dir():
        oracle.verify_or_prepare(workspace, pins, True)
    oracle.verify_checkout(workspace, pins["dev"])
    if (workspace / "package-lock.json").read_bytes() != oracle.LOCK.read_bytes():
        raise ValueError("The upstream workspace must use the committed oracle lock")
    roster = [p for p in manifest["packages"] if is_official_language(p["workspace"])]
    if {p["workspace"] for p in roster} != {p for p in pins["packages"] if is_official_language(p)}:
        raise ValueError("The release manifest disagrees with the language package roster")
    with ThreadPoolExecutor(max_workers=8) as pool:
        official_future = [pool.submit(official_record, p, workspace, pins["packages"], local_pins, lock, cache, prepare)
                           for p in roster]
        lezer_future = [pool.submit(lezer_record, name, pin, lezer, lock, cache, prepare)
                        for name, pin in lezer_pins.items()]
        official = [pending.result() for pending in official_future]
        parser_dependencies = [pending.result() for pending in lezer_future]
    required = {name for record, _ in official for name in record["parser_dependencies"]} | {"@lezer/generator"}
    if required != lezer_pins.keys():
        raise ValueError("The Lezer source pins disagree with the package parser dependency roster")
    jobs = [(record, job) for record, job in official + parser_dependencies if job]
    output = subprocess.run(
        ["node", HERE / "lr_data.cjs", workspace], input=json_bytes([job for _, job in jobs]),
        stdout=subprocess.PIPE, check=True,
    )
    assets = {}
    results = json.loads(output.stdout)
    if len(results) != len(jobs):
        raise ValueError("Parser extraction did not return a result for every input")
    for (record, _), result in zip(jobs, results):
        for name, data in parser_assets(record, result):
            if name in assets:
                raise ValueError(f"Duplicate parser data asset {name}")
            assets[name] = data
    official = [record for record, _ in official]
    parser_dependencies = [record for record, _ in parser_dependencies]
    counts = oracle.counts(roster)
    return assets, {
        "schema_version": 1,
        "inputs": {
            **{str(path.relative_to(ROOT)): oracle.sha256(path.read_bytes())
               for path in (oracle.MANIFEST, oracle.PINS, oracle.LOCK, LEZER_PINS, LOCAL_PINS)},
            "dev_commit": pins["dev"],
        },
        "toolchain": {name: locked_package(lock, name) for name in BUILD_TOOLS},
        "summary": {
            "official_packages": len(official),
            "official_tests": {lane: counts[lane] for lane in oracle.RUNNERS},
            "official_test_fixtures": counts["fixture"],
            "official_test_support_files": counts["support"],
            "local_lr_assets": sum(len(p["parser_assets"]) for p in official),
            "dependency_lr_assets": sum(len(p["parser_assets"]) for p in parser_dependencies),
            "generated_asset_bytes": sum(map(len, assets.values())),
        },
        "packages": official,
        "lezer_packages": parser_dependencies,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workspace", type=Path, required=True, help="Prepared CodeMirror release oracle workspace")
    parser.add_argument("--lezer-sources", type=Path, required=True, help="Directory for pinned Lezer source checkouts")
    parser.add_argument("--output-dir", type=Path, required=True, help="Output directory for LR data")
    parser.add_argument("--prepare", action="store_true", help="Prepare the pinned Git and npm inputs")
    parser.add_argument("--check", action="store_true", help="Compare all outputs byte-for-byte without rewriting")
    args = parser.parse_args()
    workspace, lezer, output = map(outside_repo, (args.workspace, args.lezer_sources, args.output_dir))
    cache = lezer / "tarballs"
    if args.prepare:
        cache.mkdir(parents=True, exist_ok=True)
    assets, manifest = generate(workspace, lezer, cache, args.prepare)
    outputs = {output / path: data for path, data in assets.items()}
    outputs[MANIFEST] = json_bytes(manifest, pretty=True)
    for path, data in outputs.items():
        if args.check:
            if not path.is_file() or path.read_bytes() != data:
                raise ValueError(f"Missing or changed output {path}")
        else:
            write_atomic(path, data)
    summary = manifest["summary"]
    print(f"{'Verified' if args.check else 'Generated'} {summary['official_packages']} official packages, "
          f"{summary['official_tests']['node']['cases']} Node and {summary['official_tests']['browser']['cases']} "
          f"browser cases, {len(assets)} LR assets ({summary['generated_asset_bytes']} bytes)")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
