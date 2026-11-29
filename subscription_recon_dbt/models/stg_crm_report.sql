SELECT customer_id, billing_customer_id, report_month_end, report_cutoff, reported_mrr_usd
FROM {{ source('training_exports', 'crm_export') }}
