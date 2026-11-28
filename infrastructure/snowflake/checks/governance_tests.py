"""Governance acceptance tests T-G1 to T-G7 (docs/governance/data-governance.md, 6.1).

Connects as the developer (key pair, same settings as dbt) and switches roles
with USE ROLE / USE SECONDARY ROLES NONE, so each test sees exactly the
privileges of one role. Prints a Markdown table for the evidence file.
Personal data is never printed: masking is checked with patterns and counts.

Run: make governance-test   (T-G8, Power BI, is checked in Stage 8)
"""

from __future__ import annotations

import os
import sys
from collections.abc import Callable

import snowflake.connector
from snowflake.connector.errors import ProgrammingError

# RLIKE matches the WHOLE value, so each pattern describes the full string
MASKED_EMAIL = r"^\\*{5}@.+$"
MASKED_PHONE = r"^\\*{3}-\\*{3}-[0-9]{4}$"


def connect() -> snowflake.connector.SnowflakeConnection:
    return snowflake.connector.connect(
        account=os.environ["SNOWFLAKE_ACCOUNT"],
        user=os.environ["DBT_SNOWFLAKE_USER"],
        private_key_file=os.environ["DBT_PRIVATE_KEY_PATH"],
        warehouse="TRANSFORM_WH",
    )


def as_role(cursor, role: str, warehouse: str | None) -> None:
    cursor.execute(f"use role {role}")
    cursor.execute("use secondary roles none")  # only this role's privileges
    if warehouse:  # metadata commands (SHOW) need no warehouse
        cursor.execute(f"use warehouse {warehouse}")


def denied(cursor, sql: str) -> tuple[bool, str]:
    """The statement must fail with an authorization error."""
    try:
        cursor.execute(sql)
    except ProgrammingError as error:
        return True, f"denied ({error.errno})"
    return False, "statement succeeded"


def masking(cursor, expect_masked: bool) -> tuple[bool, str]:
    cursor.execute(
        f"""select count(*),
                   count_if(rlike(email, '{MASKED_EMAIL}')),
                   count_if(rlike(phone, '{MASKED_PHONE}')),
                   count_if(phone is not null)
            from analytics.marts.dim_customer
            where customer_key <> '-1'"""
    )
    rows, masked_emails, masked_phones, phones = cursor.fetchone()
    detail = f"{rows} rows · masked emails {masked_emails} · masked phones {masked_phones}/{phones}"
    if expect_masked:
        return masked_emails == rows and masked_phones == phones and rows > 0, detail
    return masked_emails == 0 and masked_phones == 0 and rows > 0, detail


def service_users(cursor) -> tuple[bool, str]:
    cursor.execute("show users like '%_SVC'")
    names = [c[0] for c in cursor.description]
    users = [dict(zip(names, row, strict=True)) for row in cursor.fetchall()]
    ok = bool(users) and all(
        u["type"] == "SERVICE"
        and u["has_password"] == "false"
        and u["has_rsa_public_key"] == "true"
        for u in users
    )
    return ok, ", ".join(f"{u['name']}: {u['type']}, password {u['has_password']}" for u in users)


def main() -> int:
    tests: list[tuple[str, str, str | None, str, Callable]] = [
        (
            "T-G1",
            "ANALYST",
            "REPORTING_WH",
            "read RAW.CRM.CUSTOMER_CONTACTS",
            lambda c: denied(c, "select 1 from raw.crm.customer_contacts limit 1"),
        ),
        (
            "T-G2",
            "ANALYST",
            "REPORTING_WH",
            "read ANALYTICS.STAGING",
            lambda c: denied(c, "select 1 from analytics.staging.stg_ecommerce__orders limit 1"),
        ),
        (
            "T-G3",
            "ANALYST",
            "REPORTING_WH",
            "email and phone in DIM_CUSTOMER are masked",
            lambda c: masking(c, expect_masked=True),
        ),
        (
            "T-G4",
            "TRANSFORMER",
            "TRANSFORM_WH",
            "email and phone in DIM_CUSTOMER are clear",
            lambda c: masking(c, expect_masked=False),
        ),
        (
            "T-G5",
            "TRANSFORMER",
            "TRANSFORM_WH",
            "create a table in ANALYTICS.MARTS",
            lambda c: denied(c, "create table analytics.marts.governance_test (id int)"),
        ),
        (
            "T-G6",
            "LOADER",
            "INGEST_WH",
            "read ANALYTICS.MARTS",
            lambda c: denied(c, "select 1 from analytics.marts.dim_customer limit 1"),
        ),
        (
            "T-G7",
            "USERADMIN",
            None,
            "service users have no password (key pair only)",
            service_users,
        ),
    ]
    print("| ID | Role | Check | Result | Detail |\n|---|---|---|---|---|")
    failures = 0
    with connect() as conn, conn.cursor() as cursor:
        for test_id, role, warehouse, check, run in tests:
            as_role(cursor, role, warehouse)
            ok, detail = run(cursor)
            failures += not ok
            print(
                f"| {test_id} | `{role}` | {check} | {'✅ pass' if ok else '❌ FAIL'} | {detail} |"
            )
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
