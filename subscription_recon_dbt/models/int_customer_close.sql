SELECT p.month_end, p.knowledge_cutoff, p.close_version, c.customer_id,
       coalesce(sum(s.mrr), 0) AS mrr
FROM {{ ref('int_close_periods') }} p
CROSS JOIN {{ ref('stg_crm_report') }} c
LEFT JOIN {{ ref('int_subscription_close') }} s
  ON s.month_end = p.month_end AND s.knowledge_cutoff = p.knowledge_cutoff
 AND s.close_version = p.close_version AND s.billing_customer_id = c.billing_customer_id
GROUP BY p.month_end, p.knowledge_cutoff, p.close_version, c.customer_id
