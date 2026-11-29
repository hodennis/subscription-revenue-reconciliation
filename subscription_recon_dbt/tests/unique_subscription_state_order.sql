SELECT subscription_id, effective_date, event_seq, count(*) AS row_count
FROM {{ ref('stg_billing_events') }}
GROUP BY subscription_id, effective_date, event_seq
HAVING count(*) > 1
