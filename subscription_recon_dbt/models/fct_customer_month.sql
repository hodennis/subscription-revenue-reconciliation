{{ config(materialized='table') }}

WITH snapshots AS (
    SELECT month_end, customer_id, knowledge_cutoff, mrr AS closing_mrr
    FROM {{ ref('int_customer_close') }}
    WHERE close_version = 'RESTATED'
),
opening AS (
    SELECT *,
           lag(closing_mrr) OVER customer_history AS opening_mrr,
           bool_or(closing_mrr > 0) OVER (
               customer_history ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
           ) AS previously_active
    FROM snapshots
    WINDOW customer_history AS (PARTITION BY customer_id ORDER BY month_end)
)
SELECT month_end, customer_id, knowledge_cutoff, opening_mrr::numeric(12, 2) AS opening_mrr,
       closing_mrr::numeric(12, 2) AS closing_mrr,
       CASE
           WHEN opening_mrr = 0 AND closing_mrr > 0 AND previously_active THEN 'REACTIVATION'
           WHEN opening_mrr = 0 AND closing_mrr > 0 THEN 'NEW'
           WHEN opening_mrr > 0 AND closing_mrr = 0 THEN 'CHURN'
           WHEN closing_mrr > opening_mrr THEN 'EXPANSION'
           WHEN closing_mrr < opening_mrr THEN 'CONTRACTION'
           ELSE 'NO_CHANGE'
       END AS movement_type
FROM opening
WHERE month_end >= DATE '2025-01-01'
