"""Stand-ins for the dbt_utils macros used by the models, for SQLFluff only.

SQLFluff's jinja templater cannot run dbt packages. These functions return SQL
with the same shape, so the models can be linted without dbt or a connection.
"""


def generate_surrogate_key(field_list):
    parts = [f"coalesce(cast({field} as varchar), '')" for field in field_list]
    return "md5(" + " || '-' || ".join(parts) + ")"


def date_spine(datepart, start_date, end_date):
    return (
        f"select dateadd({datepart}, seq4(), {start_date}) as date_{datepart} "
        "from table(generator(rowcount => 10))"
    )
