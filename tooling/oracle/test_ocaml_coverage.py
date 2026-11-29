import copy
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from ocaml_coverage import LEDGER, MANIFEST, MATRIX, validate, LedgerError
from upstream_inventory import BEGIN, END, counts, matrix_table, release_cases


class CoverageContractTest(unittest.TestCase):
    def test_exact_partition_and_rejection_of_inconsistent_evidence(self):
        commit = "a" * 40
        suite = "test/test-example.ts"
        cases = release_cases("example", commit, suite, [
            {"line": n, "title": "suite " + title, "pending": False}
            for n, title in enumerate(("direct", "adapted", "blocked", "missing", "excluded"), 10)
        ])
        packages = [{
            "workspace": "example", "tag": "1.0.0", "commit": commit,
            "repository": "https://example.com/example",
            "files": [{"kind": "suite", "runner": "node", "path": suite, "cases": cases}],
        }]
        source = "test/upstream/example/cases.ml"
        source_text = (
            '(* let tests = [("suite blocked", fake)] *)\n'
            'let tests : (string * (unit -> unit)) list =\n'
            '  [ ("suite direct", fun () -> ignore [1; 2]);\n'
            '    "suite \\' + '\n' + '      adapted", (fun () -> ()) ]\n'
        )
        direct = {
            "cases": [cases[0]["id"]], "status": "covered", "targets": ["native"],
            "registration": {"file": source, "binding": "tests", "key": "title"},
        }
        adapted = {
            **direct, "cases": [cases[1]["id"]], "status": "adapted", "reason": "Fake clock.",
        }
        blocked = {"cases": [cases[2]["id"]], "status": "blocked", "reason": "Needs DOM."}
        excluded = {
            "cases": [cases[4]["id"]], "status": "out_of_scope", "reason": "Legacy feature.",
        }
        ledger = {"schema_version": 1, "suites": [{
            "package": "example", "path": suite, "commit": commit,
            "claims": [direct, adapted, blocked, excluded],
        }]}
        matrix = (
            f"{BEGIN}\n\n{matrix_table(packages)}\n\n{END}\n"
            "<!-- BEGIN GENERATED OCAML CASE COVERAGE -->\n"
            "<!-- END GENERATED OCAML CASE COVERAGE -->\n"
        )

        with TemporaryDirectory() as directory:
            root = Path(directory)
            for relative in (MANIFEST, MATRIX, source):
                (root / relative).parent.mkdir(parents=True, exist_ok=True)
            (root / MANIFEST).write_text(json.dumps({
                "schema_version": 1, "packages": packages, "summary": counts(packages),
            }), encoding="utf-8")
            (root / LEDGER).write_text(json.dumps(ledger), encoding="utf-8")
            (root / MATRIX).write_text(matrix, encoding="utf-8")
            (root / source).write_text(source_text, encoding="utf-8")
            report = validate(root, write_matrix=True)
            self.assertEqual(report, validate(root))
            totals = report["packages"][0]["counts"]
            self.assertEqual(
                totals, dict.fromkeys(("covered", "adapted", "blocked", "out_of_scope", "missing"), 1)
            )
            requirement = report["manual_requirements"][0]
            self.assertEqual(requirement["case_ids"], [cases[3]["id"]])
            self.assertIn(source, requirement["candidate_files"])
            self.assertIn("registration.binding", requirement["required_fields"]["covered"])

            def mutate_claim(ledger, index, **fields):
                ledger["suites"][0]["claims"][index].update(fields)

            changes = (
                ("duplicate case", lambda data: data["suites"][0]["claims"].append(blocked)),
                ("unknown case", lambda data: mutate_claim(data, 0, cases=["cm6:" + "0" * 64])),
                ("unexpected fields", lambda data: mutate_claim(data, 2, targets=["native"])),
                ("must be a nonempty string", lambda data: mutate_claim(data, 1, reason=" ")),
                ("has 0 matches", lambda data: mutate_claim(data, 0, cases=[cases[3]["id"]])),
                ("unknown registration key", lambda data: mutate_claim(
                    data, 0, registration={**direct["registration"], "key": "guess"})),
            )
            for error, change in changes:
                with self.subTest(error=error):
                    invalid = copy.deepcopy(ledger)
                    change(invalid)
                    (root / LEDGER).write_text(json.dumps(invalid), encoding="utf-8")
                    with self.assertRaisesRegex(LedgerError, error):
                        validate(root)

            (root / LEDGER).write_text(json.dumps(ledger), encoding="utf-8")
            (root / source).write_text(source_text.rstrip() + " @ extra\n", encoding="utf-8")
            with self.assertRaisesRegex(LedgerError, "literal"):
                validate(root)
            (root / source).write_text(source_text, encoding="utf-8")
            (root / MATRIX).write_text(matrix, encoding="utf-8")
            with self.assertRaisesRegex(LedgerError, "OCaml case coverage"):
                validate(root)
            (root / MATRIX).write_text(matrix.replace("1 / 5", "1 / 6"), encoding="utf-8")
            with self.assertRaisesRegex(LedgerError, "release inventory"):
                validate(root, write_matrix=True)


if __name__ == "__main__":
    unittest.main()
