SELECT month_end, customer_id, count(*) AS row_count
FROM {{ ref('fct_customer_month') }}
GROUP BY month_end, customer_id
HAVING count(*) <> 1
