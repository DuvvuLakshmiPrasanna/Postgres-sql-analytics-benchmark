#!/usr/bin/env python3
"""
seed.py — High-Performance SQL Analytics Seeder
Generates 200,000 users and 1,000,000 orders with realistic distributions.

Data characteristics:
- Users: spread across 24 cohort months with realistic referral chains
- Orders: power-law distribution (Zipf) for user_id → realistic Pareto behavior
- Statuses: weighted toward 'completed' (70%), with tail statuses
- Amounts: log-normal distribution (realistic e-commerce spend)
"""

import os
import sys
import time
import random
import logging
import numpy as np
import psycopg2
from psycopg2.extras import execute_values
from datetime import datetime, timezone, timedelta
from dateutil.relativedelta import relativedelta
from faker import Faker

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%H:%M:%S",
)
log = logging.getLogger("seeder")

DB_CONFIG = {
    "host":     os.getenv("POSTGRES_HOST", "localhost"),
    "port":     int(os.getenv("POSTGRES_PORT", 5432)),
    "user":     os.getenv("POSTGRES_USER", "analytics"),
    "password": os.getenv("POSTGRES_PASSWORD", "analytics_secret"),
    "dbname":   os.getenv("POSTGRES_DB", "analyticsdb"),
}

NUM_USERS  = 200_000
NUM_ORDERS = 1_000_000
BATCH_SIZE = 5_000

STATUSES  = ["completed", "completed", "completed", "completed",
             "completed", "completed", "completed",   # 70% completed
             "pending", "pending",                     # 20% pending
             "refunded", "cancelled"]                  # 10% other

fake = Faker()
rng  = np.random.default_rng(42)

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def get_connection(retries: int = 10, delay: int = 5):
    """Retry-aware connection factory."""
    for attempt in range(1, retries + 1):
        try:
            conn = psycopg2.connect(**DB_CONFIG)
            log.info("Connected to PostgreSQL on attempt %d.", attempt)
            return conn
        except psycopg2.OperationalError as exc:
            log.warning("Attempt %d/%d failed: %s", attempt, retries, exc)
            if attempt == retries:
                raise
            time.sleep(delay)


def already_seeded(conn) -> bool:
    """Return True if data already exists (idempotent re-runs)."""
    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM users;")
        count = cur.fetchone()[0]
    if count >= NUM_USERS:
        log.info("Database already seeded (%d users found). Skipping.", count)
        return True
    return False


def generate_cohort_months(n: int = 24):
    """Return list of DATE values for the last n months, normalized to 1st."""
    now   = datetime.now(tz=timezone.utc)
    start = now - relativedelta(months=n - 1)
    months = []
    for i in range(n):
        m = start + relativedelta(months=i)
        months.append(m.replace(day=1, hour=0, minute=0, second=0, microsecond=0).date())
    return months


def zipf_weights(n: int, exponent: float = 1.2) -> np.ndarray:
    """Generate normalized Zipf/power-law weights for n items."""
    ranks   = np.arange(1, n + 1, dtype=float)
    weights = 1.0 / np.power(ranks, exponent)
    return weights / weights.sum()

# ---------------------------------------------------------------------------
# Seeding functions
# ---------------------------------------------------------------------------

def seed_users(conn, cohort_months):
    log.info("Seeding %d users …", NUM_USERS)
    rows = []

    # First 1000 users: no referral (bootstrap)
    # Remaining users may be referred by earlier users (graph edges)
    for uid in range(1, NUM_USERS + 1):
        email        = f"user_{uid}_{fake.unique.random_int(min=1000, max=9999999)}@example.com"
        cohort_month = random.choice(cohort_months)

        if uid <= 1000:
            referred_by = None
        elif random.random() < 0.35:          # 35% have a referral
            referred_by = random.randint(1, uid - 1)
        else:
            referred_by = None

        rows.append((uid, email, cohort_month, referred_by))

        if len(rows) >= BATCH_SIZE:
            with conn.cursor() as cur:
                execute_values(
                    cur,
                    "INSERT INTO users (user_id, email, cohort_month, referred_by) VALUES %s ON CONFLICT DO NOTHING",
                    rows,
                )
            conn.commit()
            rows = []
            if uid % 50_000 == 0:
                log.info("  users: %d / %d", uid, NUM_USERS)

    if rows:
        with conn.cursor() as cur:
            execute_values(
                cur,
                "INSERT INTO users (user_id, email, cohort_month, referred_by) VALUES %s ON CONFLICT DO NOTHING",
                rows,
            )
        conn.commit()

    log.info("Users seeded.")


def seed_orders(conn):
    log.info("Seeding %d orders …", NUM_ORDERS)

    # Power-law weights: user 1 gets the most orders, user 200000 very few
    weights = zipf_weights(NUM_USERS)

    now   = datetime.now(tz=timezone.utc)
    start = now - timedelta(days=720)          # 2 years of order history

    rows = []
    for i in range(1, NUM_ORDERS + 1):
        user_id    = int(rng.choice(NUM_USERS, p=weights)) + 1   # 1-indexed
        product_id = int(rng.integers(1, 5001))                  # 5000 products
        amount     = round(float(rng.lognormal(mean=3.5, sigma=1.2)), 2)
        amount     = max(0.01, min(amount, 50_000.00))            # clamp
        status     = random.choice(STATUSES)
        created_at = start + timedelta(seconds=int(rng.integers(0, int((now - start).total_seconds()))))

        rows.append((user_id, product_id, amount, status, created_at, created_at))

        if len(rows) >= BATCH_SIZE:
            with conn.cursor() as cur:
                execute_values(
                    cur,
                    """INSERT INTO orders (user_id, product_id, amount, status, created_at, updated_at)
                       VALUES %s""",
                    rows,
                )
            conn.commit()
            rows = []
            if i % 100_000 == 0:
                log.info("  orders: %d / %d", i, NUM_ORDERS)

    if rows:
        with conn.cursor() as cur:
            execute_values(
                cur,
                """INSERT INTO orders (user_id, product_id, amount, status, created_at, updated_at)
                   VALUES %s""",
                rows,
            )
        conn.commit()

    log.info("Orders seeded.")


def create_performance_indexes(conn):
    """Add the performance-critical indexes documented in Phase 3 Step 2."""
    log.info("Creating performance indexes …")
    ddl = [
        # Covering index: supports window partition + ordering for Q1
        "CREATE INDEX IF NOT EXISTS idx_orders_user_created ON orders(user_id, created_at);",
        # Supports Q2 cohort partitioning
        "CREATE INDEX IF NOT EXISTS idx_users_cohort ON users(cohort_month);",
        # Supports Q1 daily aggregation (created_at range scans)
        "CREATE INDEX IF NOT EXISTS idx_orders_created_at ON orders(created_at);",
        # Partial index for completed orders (Q5 accuracy)
        "CREATE INDEX IF NOT EXISTS idx_orders_completed ON orders(user_id, amount) WHERE status = 'completed';",
    ]
    with conn.cursor() as cur:
        for stmt in ddl:
            cur.execute(stmt)
    conn.commit()
    log.info("Performance indexes created.")


def run_analyze(conn):
    """Update planner statistics after bulk load."""
    log.info("Running ANALYZE …")
    old_isolation = conn.isolation_level
    conn.set_isolation_level(0)   # AUTOCOMMIT required for VACUUM/ANALYZE
    with conn.cursor() as cur:
        cur.execute("ANALYZE users;")
        cur.execute("ANALYZE orders;")
    conn.set_isolation_level(old_isolation)
    log.info("ANALYZE complete.")


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------

def main():
    try:
        from dateutil.relativedelta import relativedelta  # noqa: F401
    except ImportError:
        import subprocess, sys
        subprocess.check_call([sys.executable, "-m", "pip", "install", "python-dateutil"])
        from dateutil.relativedelta import relativedelta  # noqa: F401

    conn = get_connection()

    if already_seeded(conn):
        conn.close()
        sys.exit(0)

    cohort_months = generate_cohort_months(24)

    t0 = time.time()
    seed_users(conn, cohort_months)
    seed_orders(conn)
    create_performance_indexes(conn)
    run_analyze(conn)
    elapsed = time.time() - t0

    log.info("Seeding complete in %.1f seconds.", elapsed)

    # Quick validation
    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM users;")
        u = cur.fetchone()[0]
        cur.execute("SELECT COUNT(*) FROM orders;")
        o = cur.fetchone()[0]
    log.info("Final counts — users: %d, orders: %d", u, o)

    if u < 200_000 or o < 1_000_000:
        log.error("Insufficient data generated! users=%d orders=%d", u, o)
        sys.exit(1)

    conn.close()
    log.info("Done.")


if __name__ == "__main__":
    main()
