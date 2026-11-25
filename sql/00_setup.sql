CREATE SCHEMA IF NOT EXISTS raw;
CREATE SCHEMA IF NOT EXISTS analytics;

CREATE TABLE IF NOT EXISTS raw.billing_export (
    export_row_id text PRIMARY KEY,
    event_id text NOT NULL,
    subscription_id text NOT NULL,
    billing_customer_id text NOT NULL,
    effective_date date NOT NULL,
    event_seq integer NOT NULL CHECK (event_seq > 0),
    ingested_on date NOT NULL,
    status text NOT NULL CHECK (status IN ('ACTIVE', 'CANCELED')),
    recurring_amount_usd numeric(12, 2) NOT NULL CHECK (recurring_amount_usd >= 0),
    term_months integer NOT NULL CHECK (term_months IN (1, 12)),
    CHECK (status <> 'CANCELED' OR recurring_amount_usd = 0)
);

CREATE TABLE IF NOT EXISTS raw.crm_export (
    customer_id text PRIMARY KEY,
    billing_customer_id text NOT NULL UNIQUE,
    report_month_end date NOT NULL,
    report_cutoff date NOT NULL CHECK (report_cutoff >= report_month_end),
    reported_mrr_usd numeric(12, 2) NOT NULL CHECK (reported_mrr_usd >= 0)
);
