WITH original AS (
    SELECT month_end, knowledge_cutoff, customer_id, mrr
    FROM {{ ref('int_customer_close') }}
    WHERE close_version = 'ORIGINAL'
)
SELECT c.customer_id, c.billing_customer_id, c.report_month_end, c.report_cutoff,
       v.knowledge_cutoff AS corrected_cutoff,
       c.reported_mrr_usd, o.mrr AS same_cutoff_billing_mrr,
       v.closing_mrr AS corrected_mrr,
       o.mrr - c.reported_mrr_usd AS original_close_adjustment,
       v.closing_mrr - o.mrr AS restatement_adjustment,
       v.closing_mrr - c.reported_mrr_usd AS total_adjustment
FROM {{ ref('stg_crm_report') }} c
JOIN original o
  ON o.customer_id = c.customer_id AND o.month_end = c.report_month_end
 AND o.knowledge_cutoff = c.report_cutoff
LEFT JOIN {{ ref('fct_customer_month') }} v
  ON v.customer_id = c.customer_id AND v.month_end = c.report_month_end
