import pytest

from app.calculator import project


def test_zero_return_is_just_the_sum():
    series = project(balance=1000, monthly_contribution=100, annual_return=0, years=2)
    assert series[-1]["balance"] == 1000 + 100 * 24


def test_compounds_monthly():
    # 12% a year = 1% a month, compounded 12 times: 1000 * 1.01^12 = 1126.83
    series = project(balance=1000, monthly_contribution=0, annual_return=0.12, years=1)
    assert series[0]["balance"] == pytest.approx(1126.83, abs=0.01)


def test_one_entry_per_year():
    assert len(project(0, 100, 0.05, years=30)) == 30
