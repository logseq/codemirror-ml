import unittest

from inventory import token_precedence_equivalent


class TestTokenPrecedence(unittest.TestCase):
    def test_only_duplicate_precedence_entries_are_equivalent(self):
        # Each letter after the length contains one small encoded integer.
        # O is zero. The prefix is referenced by the LR state machine.
        generated = {"tokenPrec": 2, "stateData": "TPQPQ~"}
        for label, state_data, expected in (
            ("duplicate", "UPQPQP~", True),
            ("different order", "TPQQP~", False),
            ("different term", "TPQPR~", False),
            ("different prefix", "TQQPQ~", False),
            ("additional sequence", "UPQPQ~~", False),
        ):
            with self.subTest(label=label):
                published = {"tokenPrec": 2, "stateData": state_data}
                self.assertEqual(token_precedence_equivalent(generated, published), expected)


if __name__ == "__main__":
    unittest.main()
