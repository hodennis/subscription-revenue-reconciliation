SELECT DISTINCT event_id, subscription_id, billing_customer_id, effective_date,
       event_seq, ingested_on, status, recurring_amount_usd, term_months
FROM {{ source('training_exports', 'billing_export') }}
