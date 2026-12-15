import pytest

from backend.services.ai.review import find_unknown_numbers


def test_find_unknown_numbers_allows_exact_abs_and_rounded_from_snapshot():
    snapshot = {
        "date": "2026-12-14",
        "weekday": "Monday",
        "sessions": [
            {
                "minutes": 50,
                "exercises": [
                    {
                        "name": "5x5 Bench Press",
                        "sets": [{"reps": 5, "weight_kg": 62.5}],
                        "total_lifted_kg": 1850,
                    }
                ],
            }
        ],
        "weight": {"change_kg": -0.6},
        "meals": [{"name": "2 eggs", "is_estimate": True}],
    }

    clean_text = (
        "You trained for 50 min and lifted 1,850 kg across 5x5 Bench Press at 62,5 kg. "
        "Your weight moved by -0.6 kg (a 0.6 kg drop). You ate two eggs."
    )
    assert find_unknown_numbers(clean_text, snapshot) == []

    # Rounded whole numbers from 62.5 (62 or 63) and -0.6 (1) are allowed
    assert find_unknown_numbers("Around 63 kg and 1 kg shift.", snapshot) == []
    assert find_unknown_numbers("Around 62 kg.", snapshot) == []


def test_find_unknown_numbers_rejects_dates_and_booleans_as_number_sources():
    snapshot = {
        "date": "2026-12-14",
        "meals": [{"name": "Oats", "calories": 350, "is_estimate": True}],
    }

    # 14 and 12 and 2026 only come from the date string -> unknown!
    assert find_unknown_numbers("You ate 14 g of sugar.", snapshot) == ["14"]
    assert find_unknown_numbers("Twelve hours later.", snapshot) == ["Twelve"]
    assert find_unknown_numbers("In 2026 you did well.", snapshot) == ["2026"]

    # True (is_estimate) must NOT allow 1
    assert find_unknown_numbers("You did 1 extra meal.", snapshot) == ["1"]


def test_find_unknown_numbers_handles_formats_ranges_and_words():
    snapshot = {
        "sets": 3,
        "reps": 10,
        "calories": 1850,
        "protein_g": 62.5,
    }

    # "3x10" extracts 3 and 10 -> both allowed
    assert find_unknown_numbers("You hit 3x10 with 1,850 kcal and 62.5 g.", snapshot) == []
    # Range "3-10" extracts 3 and 10 (not -10) -> both allowed
    assert find_unknown_numbers("3-10 reps looked solid.", snapshot) == []
    # Words two..twelve checked with word boundaries
    assert find_unknown_numbers("Three sets and ten reps.", snapshot) == []
    assert find_unknown_numbers("Often your intensity is steady.", snapshot) == []
    assert find_unknown_numbers("Try five sets next time.", snapshot) == ["five"]
    # Positive 0.6 does NOT allow -0.6
    assert find_unknown_numbers("Down -62.5 kg.", snapshot) == ["-62.5"]
    # Unknown digits inside "3x12" catches 12
    assert find_unknown_numbers("You did 3x12.", snapshot) == ["12"]
    # "one" is not in words two..twelve
    assert find_unknown_numbers("Pick one habit to keep.", snapshot) == []
