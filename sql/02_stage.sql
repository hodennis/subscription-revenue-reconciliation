BEGIN;

CREATE OR REPLACE VIEW analytics.billing_events AS
SELECT DISTINCT event_id, subscription_id, billing_customer_id, effective_date,
       event_seq, ingested_on, status, recurring_amount_usd, term_months
FROM raw.billing_export;

DO $$
BEGIN
    IF EXISTS (
        SELECT event_id FROM analytics.billing_events
        GROUP BY event_id HAVING count(*) > 1
    ) THEN
        RAISE EXCEPTION 'Conflicting payloads share a billing event ID';
    END IF;

    IF EXISTS (
        SELECT subscription_id, effective_date, event_seq
        FROM analytics.billing_events
        GROUP BY subscription_id, effective_date, event_seq HAVING count(*) > 1
    ) THEN
        RAISE EXCEPTION 'Multiple states share a subscription date and sequence';
    END IF;

    IF EXISTS (
        SELECT subscription_id FROM analytics.billing_events
        GROUP BY subscription_id HAVING count(DISTINCT billing_customer_id) > 1
    ) THEN
        RAISE EXCEPTION 'A subscription is linked to multiple billing customers';
    END IF;

    IF EXISTS (
        SELECT 1 FROM analytics.billing_events b
        LEFT JOIN raw.crm_export c USING (billing_customer_id)
        WHERE c.customer_id IS NULL
    ) THEN
        RAISE EXCEPTION 'A billing customer is missing from the crosswalk';
    END IF;

    IF (SELECT count(*) FROM (
        SELECT DISTINCT report_month_end, report_cutoff FROM raw.crm_export
    ) scope) <> 1 OR EXISTS (
        SELECT 1 FROM raw.crm_export
        WHERE report_month_end <> (date_trunc('month', report_month_end)
                                   + interval '1 month - 1 day')::date
    ) THEN
        RAISE EXCEPTION 'The CRM export must contain one calendar month end and one cutoff';
    END IF;
END
$$;

COMMIT;

SELECT (SELECT count(*) FROM raw.billing_export) AS raw_rows,
       (SELECT count(*) FROM analytics.billing_events) AS staged_events;
