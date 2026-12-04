"""Checks for the public HMDA fields used by the loader."""

import unittest
from decimal import Decimal

from load_data import parse_row


class ParseRowTests(unittest.TestCase):
    def setUp(self):
        self.row = {
            "lei": "ABCDEFGHIJKLMNOPQRST",
            "state_code": "CA",
            "county_code": "06037",
            "action_taken": "1",
            "loan_type": "1",
            "loan_purpose": "1",
            "loan_amount": "405000",
            "interest_rate": "6.625",
            "denial_reason-1": "NA",
            "property_value": "505000",
            "loan_to_value_ratio": "80.25",
            "occupancy_type": "1",
            "lien_status": "1",
            "income": "125",
            "debt_to_income_ratio": "30%-<36%",
        }

    def test_units_and_leading_zero_county(self):
        values = parse_row(self.row, 7)
        self.assertEqual(values[0], 7)
        self.assertEqual(values[3], "06037")
        self.assertEqual(values[7], Decimal("405000"))
        self.assertEqual(values[14], Decimal("125"))  # Thousands of dollars.
        self.assertEqual(values[15], "30%-<36%")

    def test_missing_numbers_do_not_become_zero(self):
        self.row["property_value"] = "NA"
        self.row["interest_rate"] = "Exempt"
        values = parse_row(self.row, 1)
        self.assertIsNone(values[8])
        self.assertIsNone(values[10])

    def test_invalid_loan_amount_is_rejected(self):
        self.row["loan_amount"] = "NA"
        with self.assertRaisesRegex(ValueError, "loan_amount must be positive"):
            parse_row(self.row, 1)


if __name__ == "__main__":
    unittest.main()
