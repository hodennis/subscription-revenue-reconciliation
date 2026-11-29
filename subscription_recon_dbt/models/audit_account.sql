WITH evidence AS (
    SELECT customer_id,
           sum(signed_mrr_impact) FILTER (WHERE issue IN ('DUPLICATE_BILLING_ROW', 'ANNUAL_TERM_MISNORMALIZED')) AS original_evidence,
           sum(signed_mrr_impact) FILTER (WHERE issue NOT IN ('DUPLICATE_BILLING_ROW', 'ANNUAL_TERM_MISNORMALIZED')) AS restatement_evidence
    FROM {{ ref('fct_discrepancy_records') }}
    GROUP BY customer_id
)
SELECT r.*,
       coalesce(e.original_evidence, 0) AS original_evidence,
       coalesce(e.restatement_evidence, 0) AS restatement_evidence,
       r.original_close_adjustment - coalesce(e.original_evidence, 0) AS original_unexplained,
       r.restatement_adjustment - coalesce(e.restatement_evidence, 0) AS restatement_unexplained
FROM {{ ref('fct_customer_reconciliation') }} r
LEFT JOIN evidence e USING (customer_id)
