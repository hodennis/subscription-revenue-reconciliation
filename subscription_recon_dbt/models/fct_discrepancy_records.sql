WITH scope AS (
    SELECT DISTINCT report_month_end, report_cutoff, corrected_cutoff
    FROM {{ ref('fct_customer_reconciliation') }}
),
original AS (
    SELECT s.*
    FROM {{ ref('int_subscription_close') }} s
    JOIN scope c
      ON s.month_end = c.report_month_end AND s.knowledge_cutoff = c.report_cutoff
    WHERE s.close_version = 'ORIGINAL'
),
corrected AS (
    SELECT c.report_cutoff, s.*
    FROM {{ ref('int_subscription_close') }} s
    JOIN scope c
      ON s.month_end = c.report_month_end AND s.knowledge_cutoff = c.corrected_cutoff
    WHERE s.close_version = 'RESTATED'
),
duplicate_events AS (
    SELECT c.customer_id, o.subscription_id,
           'DUPLICATE_BILLING_ROW' AS issue, o.event_id,
           string_agg(b.export_row_id, ', ' ORDER BY b.export_row_id) AS source_rows,
           o.effective_date, o.ingested_on,
           o.mrr * count(*) AS before_mrr, o.mrr AS after_mrr
    FROM original o
    JOIN {{ ref('stg_crm_report') }} c USING (billing_customer_id)
    JOIN {{ source('training_exports', 'billing_export') }} b ON b.event_id = o.event_id
    WHERE o.mrr > 0
    GROUP BY c.customer_id, o.subscription_id, o.event_id, o.effective_date, o.ingested_on, o.mrr
    HAVING count(*) > 1
),
annual_states AS (
    SELECT original.*,
           count(*) OVER (PARTITION BY billing_customer_id) AS active_subscriptions
    FROM original
    WHERE status = 'ACTIVE'
),
duplicate_impact AS (
    SELECT customer_id, sum(after_mrr - before_mrr) AS signed_impact
    FROM duplicate_events
    GROUP BY customer_id
),
annual_evidence AS (
    SELECT r.customer_id, o.subscription_id, 'ANNUAL_TERM_MISNORMALIZED' AS issue,
           o.event_id, string_agg(b.export_row_id, ', ' ORDER BY b.export_row_id) AS source_rows,
           o.effective_date, o.ingested_on,
           b.recurring_amount_usd AS before_mrr, o.mrr AS after_mrr
    FROM annual_states o
    JOIN {{ ref('stg_crm_report') }} r ON r.billing_customer_id = o.billing_customer_id
    LEFT JOIN duplicate_impact d USING (customer_id)
    JOIN {{ source('training_exports', 'billing_export') }} b ON b.event_id = o.event_id
    WHERE o.active_subscriptions = 1
      AND b.term_months = 12
      AND o.mrr > 0
      AND r.reported_mrr_usd + coalesce(d.signed_impact, 0) = b.recurring_amount_usd
    GROUP BY r.customer_id, o.subscription_id, o.event_id, o.effective_date, o.ingested_on,
             b.recurring_amount_usd, o.mrr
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
    JOIN {{ ref('stg_crm_report') }} c ON c.billing_customer_id = r.billing_customer_id
    JOIN {{ source('training_exports', 'billing_export') }} b ON b.event_id = r.event_id
    WHERE r.ingested_on > r.report_cutoff AND r.mrr <> coalesce(o.mrr, 0)
    GROUP BY c.customer_id, r.subscription_id, r.status, r.event_id,
             r.effective_date, r.ingested_on, o.mrr, r.mrr
),
evidence AS (
    SELECT * FROM duplicate_events
    UNION ALL
    SELECT * FROM late_events
    UNION ALL
    SELECT * FROM annual_evidence
)
SELECT *, after_mrr - before_mrr AS signed_mrr_impact
FROM evidence
