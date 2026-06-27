-- =============================================================================
-- 01_schema.sql
-- High-Performance SQL Analytics: Schema Initialization
-- PostgreSQL 15+
-- =============================================================================

-- Enable necessary extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

-- =============================================================================
-- TABLE: users
-- Tracks user signups, cohorts, and referral graph edges
-- =============================================================================
CREATE TABLE IF NOT EXISTS users (
    user_id      INT           PRIMARY KEY,
    email        VARCHAR(255)  NOT NULL UNIQUE,
    cohort_month DATE          NOT NULL,           -- Stored as YYYY-MM-01
    referred_by  INT           NULL REFERENCES users(user_id) ON DELETE SET NULL
);

-- =============================================================================
-- TABLE: orders
-- Tracks individual transactions per user
-- =============================================================================
CREATE TABLE IF NOT EXISTS orders (
    order_id    UUID          PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id     INT           NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    product_id  INT           NOT NULL,
    amount      NUMERIC(12,2) NOT NULL CHECK (amount > 0),
    status      VARCHAR(50)   NOT NULL CHECK (status IN ('pending', 'completed', 'refunded', 'cancelled')),
    created_at  TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- =============================================================================
-- INDEXES (baseline — performance indexes added after benchmarking)
-- =============================================================================
-- Initial indexes for foreign key integrity only
CREATE INDEX IF NOT EXISTS idx_orders_user_id ON orders(user_id);
CREATE INDEX IF NOT EXISTS idx_users_referred_by ON users(referred_by);

-- =============================================================================
-- Updated_at trigger
-- =============================================================================
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_orders_updated_at
    BEFORE UPDATE ON orders
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

\echo 'Schema created successfully.'
