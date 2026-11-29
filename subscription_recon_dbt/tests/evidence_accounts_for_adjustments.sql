{{ config(tags=['fixture_only']) }}

WITH evidence AS (
    SELECT customer_id,
           sum(signed_mrr_impact) FILTER (WHERE issue IN ('DUPLICATE_BILLING_ROW', 'ANNUAL_TERM_MISNORMALIZED')) AS duplicate,
           sum(signed_mrr_impact) FILTER (WHERE issue NOT IN ('DUPLICATE_BILLING_ROW', 'ANNUAL_TERM_MISNORMALIZED')) AS later
    FROM {{ ref('fct_discrepancy_records') }}
    GROUP BY customer_id
)
SELECT coalesce(r.customer_id, e.customer_id) AS customer_id
FROM {{ ref('fct_customer_reconciliation') }} r
FULL JOIN evidence e USING (customer_id)
WHERE r.original_close_adjustment IS DISTINCT FROM coalesce(e.duplicate, 0)
   OR r.restatement_adjustment IS DISTINCT FROM coalesce(e.later, 0)
