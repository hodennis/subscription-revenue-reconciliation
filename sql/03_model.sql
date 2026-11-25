BEGIN;

CREATE OR REPLACE FUNCTION analytics.subscription_state_at(
    p_month_end date, p_cutoff date
)
RETURNS TABLE (
    subscription_id text, billing_customer_id text, event_id text,
    effective_date date, ingested_on date, status text, mrr numeric
)
LANGUAGE sql STABLE AS $$
    SELECT DISTINCT ON (b.subscription_id)
           b.subscription_id, b.billing_customer_id, b.event_id,
           b.effective_date, b.ingested_on, b.status,
           CASE WHEN b.status = 'ACTIVE'
                THEN round(b.recurring_amount_usd / b.term_months, 2)
                ELSE 0::numeric END
    FROM analytics.billing_events b
    WHERE b.effective_date <= p_month_end AND b.ingested_on <= p_cutoff
    ORDER BY b.subscription_id, b.effective_date DESC, b.event_seq DESC
$$;

CREATE OR REPLACE FUNCTION analytics.customer_mrr_at(
    p_month_end date, p_cutoff date
)
RETURNS TABLE (customer_id text, mrr numeric)
LANGUAGE sql STABLE AS $$
    SELECT c.customer_id, coalesce(sum(s.mrr), 0)
    FROM raw.crm_export c
    LEFT JOIN analytics.subscription_state_at(p_month_end, p_cutoff) s
      USING (billing_customer_id)
    GROUP BY c.customer_id
$$;

CREATE TABLE IF NOT EXISTS analytics.customer_month (
    month_end date NOT NULL,
    customer_id text NOT NULL,
    knowledge_cutoff date NOT NULL,
    opening_mrr numeric(12, 2) NOT NULL,
    closing_mrr numeric(12, 2) NOT NULL,
    movement_type text NOT NULL,
    PRIMARY KEY (month_end, customer_id)
);

TRUNCATE analytics.customer_month;

INSERT INTO analytics.customer_month (
    month_end, customer_id, knowledge_cutoff, opening_mrr, closing_mrr, movement_type
)
WITH calendar(month_end) AS (
    VALUES (DATE '2024-12-31'), (DATE '2025-01-31'),
           (DATE '2025-02-28'), (DATE '2025-03-31')
),
snapshots AS (
    SELECT cal.month_end, c.customer_id, DATE '2025-04-05' AS knowledge_cutoff,
           c.mrr AS closing_mrr
    FROM calendar cal
    CROSS JOIN LATERAL analytics.customer_mrr_at(cal.month_end, DATE '2025-04-05') c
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
SELECT month_end, customer_id, knowledge_cutoff, opening_mrr, closing_mrr,
       CASE
           WHEN opening_mrr = 0 AND closing_mrr > 0 AND previously_active THEN 'REACTIVATION'
           WHEN opening_mrr = 0 AND closing_mrr > 0 THEN 'NEW'
           WHEN opening_mrr > 0 AND closing_mrr = 0 THEN 'CHURN'
           WHEN closing_mrr > opening_mrr THEN 'EXPANSION'
           WHEN closing_mrr < opening_mrr THEN 'CONTRACTION'
           ELSE 'NO_CHANGE'
       END
FROM opening
WHERE month_end >= DATE '2025-01-01';

CREATE OR REPLACE VIEW analytics.mrr_bridge AS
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
    FROM analytics.customer_month
    GROUP BY month_end
)
SELECT *,
       round((opening_mrr + expansion_mrr + contraction_mrr + churn_mrr)
             / nullif(opening_mrr, 0), 6) AS nrr,
       closing_mrr - (opening_mrr + new_mrr + expansion_mrr + contraction_mrr
                      + churn_mrr + reactivation_mrr) AS bridge_residual
FROM movements;

COMMIT;
