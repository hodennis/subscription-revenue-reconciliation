BEGIN;

CREATE OR REPLACE VIEW analytics.discrepancy_records_source AS
WITH scope AS (
    SELECT DISTINCT report_month_end, report_cutoff FROM raw.crm_export
),
original AS (
    SELECT s.*
    FROM scope c
    CROSS JOIN LATERAL analytics.subscription_state_at(c.report_month_end, c.report_cutoff) s
),
annual_states AS (
    SELECT original.*,
           count(*) OVER (PARTITION BY billing_customer_id) AS active_subscriptions
    FROM original
    WHERE status = 'ACTIVE'
),
duplicate_impact AS (
    SELECT customer_id, sum(signed_mrr_impact) AS signed_impact
    FROM analytics.discrepancy_records_v1
    WHERE issue = 'DUPLICATE_BILLING_ROW'
    GROUP BY customer_id
),
annual_evidence AS (
    SELECT r.customer_id, o.subscription_id, 'ANNUAL_TERM_MISNORMALIZED' AS issue,
           o.event_id, string_agg(b.export_row_id, ', ' ORDER BY b.export_row_id) AS source_rows,
           o.effective_date, o.ingested_on,
           b.recurring_amount_usd AS before_mrr, o.mrr AS after_mrr
    FROM annual_states o
    JOIN raw.crm_export r ON r.billing_customer_id = o.billing_customer_id
    LEFT JOIN duplicate_impact d USING (customer_id)
    JOIN raw.billing_export b ON b.event_id = o.event_id
    WHERE o.active_subscriptions = 1
      AND b.term_months = 12
      AND o.mrr > 0
      AND r.reported_mrr_usd + coalesce(d.signed_impact, 0) = b.recurring_amount_usd
    GROUP BY r.customer_id, o.subscription_id, o.event_id, o.effective_date, o.ingested_on,
             b.recurring_amount_usd, o.mrr
)
SELECT * FROM analytics.discrepancy_records_v1
UNION ALL
SELECT *, after_mrr - before_mrr AS signed_mrr_impact FROM annual_evidence;

REFRESH MATERIALIZED VIEW analytics.discrepancy_records_snapshot;
ANALYZE analytics.discrepancy_records_snapshot;

COMMIT;
