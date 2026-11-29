WITH cohort AS (
    SELECT month_end,
           round(sum(closing_mrr) / sum(opening_mrr), 6) AS direct_nrr
    FROM {{ ref('fct_customer_month') }}
    WHERE opening_mrr > 0
    GROUP BY month_end
)
SELECT b.month_end, b.bridge_residual, b.nrr, c.direct_nrr
FROM {{ ref('fct_mrr_bridge') }} b
LEFT JOIN cohort c USING (month_end)
WHERE b.bridge_residual IS DISTINCT FROM 0
   OR b.nrr IS DISTINCT FROM c.direct_nrr
