WITH movements AS (
    SELECT month_end,
           sum(opening_mrr) AS opening_mrr,
           sum(CASE WHEN movement_type = 'NEW' THEN closing_mrr - opening_mrr ELSE 0 END)
               AS new_mrr,
           sum(CASE WHEN movement_type = 'EXPANSION' THEN closing_mrr - opening_mrr ELSE 0 END)
               AS expansion_mrr,
           sum(CASE WHEN movement_type = 'CONTRACTION' THEN closing_mrr - opening_mrr ELSE 0 END)
               AS contraction_mrr,
           sum(CASE WHEN movement_type = 'CHURN' THEN closing_mrr - opening_mrr ELSE 0 END)
               AS churn_mrr,
           sum(CASE WHEN movement_type = 'REACTIVATION' THEN closing_mrr - opening_mrr ELSE 0 END)
               AS reactivation_mrr,
           sum(closing_mrr) AS closing_mrr
    FROM {{ ref('fct_customer_month') }}
    GROUP BY month_end
)
SELECT *,
       round((opening_mrr + expansion_mrr + contraction_mrr + churn_mrr)
             / nullif(opening_mrr, 0), 6) AS nrr,
       closing_mrr - (opening_mrr + new_mrr + expansion_mrr + contraction_mrr
                      + churn_mrr + reactivation_mrr) AS bridge_residual
FROM movements
