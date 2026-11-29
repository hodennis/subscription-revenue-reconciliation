{{ config(tags=['fixture_only']) }}

WITH totals AS (
    SELECT sum(reported_mrr_usd) AS published,
           sum(same_cutoff_billing_mrr) AS original_clean,
           sum(corrected_mrr) AS corrected
    FROM {{ ref('fct_customer_reconciliation') }}
)
SELECT * FROM totals
WHERE ROW(published, original_clean, corrected) IS DISTINCT FROM ROW(710, 620, 460)
