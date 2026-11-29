import unittest

from upstream_inventory import release_cases


class CaseIdentityTest(unittest.TestCase):
    def test_repeated_registrations_keep_distinct_deterministic_ids(self):
        same = {"line": 12, "title": "suite repeats a title", "pending": False}
        other = {"line": 21, "title": same["title"], "pending": False}
        args = ("sample", "a" * 40, "test/test-repeat.ts")
        cases = release_cases(*args, [same, other, same])

        self.assertEqual([(case["line"], case["occurrence"]) for case in cases],
                         [(12, 1), (12, 2), (21, 1)])
        self.assertEqual(len({case["id"] for case in cases}), 3)
        self.assertEqual(cases, release_cases(*args, [other, same, same]))
