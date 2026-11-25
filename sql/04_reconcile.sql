BEGIN;

CREATE OR REPLACE VIEW analytics.customer_reconciliation AS
WITH scope AS (
    SELECT DISTINCT report_month_end, report_cutoff FROM raw.crm_export
),
original AS (
    SELECT m.customer_id, m.mrr
    FROM scope c
    CROSS JOIN LATERAL analytics.customer_mrr_at(c.report_month_end, c.report_cutoff) m
)
SELECT c.customer_id, c.billing_customer_id, c.report_month_end, c.report_cutoff,
       v.knowledge_cutoff AS corrected_cutoff,
       c.reported_mrr_usd, o.mrr AS same_cutoff_billing_mrr,
       v.closing_mrr AS corrected_mrr,
       o.mrr - c.reported_mrr_usd AS original_close_adjustment,
       v.closing_mrr - o.mrr AS restatement_adjustment,
       v.closing_mrr - c.reported_mrr_usd AS total_adjustment
FROM raw.crm_export c
JOIN original o USING (customer_id)
LEFT JOIN analytics.customer_month v
  ON v.customer_id = c.customer_id AND v.month_end = c.report_month_end;

CREATE OR REPLACE VIEW analytics.discrepancy_records_v1 AS
WITH scope AS (
    SELECT DISTINCT report_month_end, report_cutoff, corrected_cutoff
    FROM analytics.customer_reconciliation
),
original AS (
    SELECT c.*, s.*
    FROM scope c
    CROSS JOIN LATERAL analytics.subscription_state_at(c.report_month_end, c.report_cutoff) s
),
corrected AS (
    SELECT c.*, s.*
    FROM scope c
    CROSS JOIN LATERAL analytics.subscription_state_at(c.report_month_end, c.corrected_cutoff) s
),
duplicate_events AS (
    SELECT c.customer_id, o.subscription_id,
           'DUPLICATE_BILLING_ROW' AS issue, o.event_id,
           string_agg(b.export_row_id, ', ' ORDER BY b.export_row_id) AS source_rows,
           o.effective_date, o.ingested_on,
           o.mrr * count(*) AS before_mrr, o.mrr AS after_mrr
    FROM original o
    JOIN raw.crm_export c USING (billing_customer_id)
    JOIN raw.billing_export b ON b.event_id = o.event_id
    WHERE o.mrr > 0
    GROUP BY c.customer_id, o.subscription_id, o.event_id, o.effective_date, o.ingested_on, o.mrr
    HAVING count(*) > 1
),
late_events AS (
    SELECT c.customer_id, r.subscription_id,
           CASE WHEN r.status = 'CANCELED' AND coalesce(o.mrr, 0) > 0 THEN 'LATE_CANCELLATION'
                WHEN r.status = 'ACTIVE' AND r.mrr < o.mrr THEN 'BACKDATED_DOWNGRADE'
                ELSE 'LATE_STATE_CHANGE' END AS issue,
           r.event_id, string_agg(b.export_row_id, ', ' ORDER BY b.export_row_id) AS source_rows,
           r.effective_date, r.ingested_on,
           coalesce(o.mrr, 0) AS before_mrr, r.mrr AS after_mrr
    FROM corrected r
    LEFT JOIN original o USING (subscription_id)
    JOIN raw.crm_export c ON c.billing_customer_id = r.billing_customer_id
    JOIN raw.billing_export b ON b.event_id = r.event_id
    WHERE r.ingested_on > r.report_cutoff AND r.mrr <> coalesce(o.mrr, 0)
    GROUP BY c.customer_id, r.subscription_id, r.status, r.event_id,
             r.effective_date, r.ingested_on, o.mrr, r.mrr
),
evidence AS (
    SELECT * FROM duplicate_events
    UNION ALL
    SELECT * FROM late_events
)
SELECT *, after_mrr - before_mrr AS signed_mrr_impact
FROM evidence;

CREATE OR REPLACE VIEW analytics.discrepancy_records_source AS
SELECT * FROM analytics.discrepancy_records_v1;

CREATE MATERIALIZED VIEW IF NOT EXISTS analytics.discrepancy_records_snapshot AS
SELECT * FROM analytics.discrepancy_records_source
WITH NO DATA;

REFRESH MATERIALIZED VIEW analytics.discrepancy_records_snapshot;
ANALYZE analytics.discrepancy_records_snapshot;

CREATE OR REPLACE VIEW analytics.discrepancy_records AS
SELECT * FROM analytics.discrepancy_records_snapshot;

COMMIT;
