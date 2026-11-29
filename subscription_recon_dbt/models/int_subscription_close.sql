WITH candidates AS (
    SELECT p.month_end, p.knowledge_cutoff, p.close_version,
           b.subscription_id, b.billing_customer_id, b.event_id, b.effective_date,
           b.ingested_on, b.status, b.recurring_amount_usd, b.term_months,
           row_number() OVER (
               PARTITION BY p.close_version, p.month_end, p.knowledge_cutoff, b.subscription_id
               ORDER BY b.effective_date DESC, b.event_seq DESC
           ) AS state_rank
    FROM {{ ref('int_close_periods') }} p
    JOIN {{ ref('stg_billing_events') }} b
      ON b.effective_date <= p.month_end AND b.ingested_on <= p.knowledge_cutoff
)
SELECT month_end, knowledge_cutoff, close_version, subscription_id, billing_customer_id,
       event_id, effective_date, ingested_on, status,
       CASE WHEN status = 'ACTIVE' THEN round(recurring_amount_usd / term_months, 2)
            ELSE 0::numeric END AS mrr
FROM candidates
WHERE state_rank = 1
