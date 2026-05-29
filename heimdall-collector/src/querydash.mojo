"""querydash — read-side helpers for the dashboard. sort_column is the
injection guard for the ?sort= query param: a SQL column name cannot be a bound
parameter, so it must be whitelisted to a known set."""


def sort_column(key: String) -> String:
    """Map a user-supplied sort key to an allowed column. Anything not in the
    whitelist (incl. injection attempts) falls back to rss_kb."""
    if key == "pid":
        return String("pid")
    if key == "comm":
        return String("comm")
    return String("rss_kb")


def sort_dir(key: String) -> String:
    """Return the SQL sort direction for a given sort key.
    Numeric columns sort DESC (largest first); text columns sort ASC."""
    if key == "pid":
        return String("ASC")
    if key == "comm":
        return String("ASC")
    return String("DESC")
