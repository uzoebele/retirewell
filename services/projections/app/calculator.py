"""Pure math, no I/O, so it is trivial to unit test in CI."""


def project(balance: float, monthly_contribution: float, annual_return: float,
            years: int) -> list[dict]:
    """Grow `balance` monthly for `years`, adding `monthly_contribution` each month.

    Returns one entry per year with the end-of-year balance.
    """
    monthly_rate = annual_return / 12
    series = []
    for year in range(1, years + 1):
        for _ in range(12):
            balance = balance * (1 + monthly_rate) + monthly_contribution
        series.append({"year": year, "balance": round(balance, 2)})
    return series
