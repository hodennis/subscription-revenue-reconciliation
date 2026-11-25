DO $$
BEGIN
    IF (SELECT count(*) FROM raw.billing_export) <> 15
       OR (SELECT count(*) FROM analytics.billing_events) <> 14
       OR (SELECT count(*) FROM analytics.customer_month) <> 18 THEN
        RAISE EXCEPTION 'Unexpected fixture source or customer-month row counts';
    END IF;

    IF EXISTS (
        WITH expected(month_end, opening_mrr, new_mrr, expansion_mrr, contraction_mrr,
                      churn_mrr, reactivation_mrr, closing_mrr, nrr) AS (
            VALUES
                (DATE '2025-01-31', 565,  0, 50,    0, -60,  0, 555, 0.982301),
                (DATE '2025-02-28', 555, 90,  0, -105, -80,  0, 460, 0.666667),
                (DATE '2025-03-31', 460,  0,  0,    0,   0, 60, 520, 1.000000)
        )
        SELECT 1 FROM expected e
        FULL JOIN analytics.mrr_bridge a USING (month_end)
        WHERE ROW(e.opening_mrr, e.new_mrr, e.expansion_mrr, e.contraction_mrr, e.churn_mrr,
                  e.reactivation_mrr, e.closing_mrr, e.nrr)
              IS DISTINCT FROM
              ROW(a.opening_mrr, a.new_mrr, a.expansion_mrr, a.contraction_mrr, a.churn_mrr,
                  a.reactivation_mrr, a.closing_mrr, a.nrr)
           OR a.bridge_residual <> 0
    ) THEN
        RAISE EXCEPTION 'A monthly bridge differs from the hand-calculated control';
    END IF;

    IF EXISTS (
        WITH cohort AS (
            SELECT month_end,
                   round(sum(closing_mrr) / sum(opening_mrr), 6) AS direct_nrr
            FROM analytics.customer_month
            WHERE opening_mrr > 0
            GROUP BY month_end
        )
        SELECT 1 FROM analytics.mrr_bridge b
        LEFT JOIN cohort c USING (month_end)
        WHERE b.nrr IS DISTINCT FROM c.direct_nrr
    ) THEN
        RAISE EXCEPTION 'The movement-based NRR differs from the opening cohort calculation';
    END IF;

    IF ROW(
        (SELECT sum(reported_mrr_usd) FROM analytics.customer_reconciliation),
        (SELECT sum(same_cutoff_billing_mrr) FROM analytics.customer_reconciliation),
        (SELECT sum(corrected_mrr) FROM analytics.customer_reconciliation)
    ) IS DISTINCT FROM ROW(710, 620, 460) THEN
        RAISE EXCEPTION 'The reconciliation does not reproduce the 710 -> 620 -> 460 tie-out';
    END IF;

    IF EXISTS (
        WITH evidence AS (
            SELECT customer_id,
                   sum(signed_mrr_impact) FILTER (WHERE issue = 'DUPLICATE_BILLING_ROW') AS duplicate,
                   sum(signed_mrr_impact) FILTER (WHERE issue <> 'DUPLICATE_BILLING_ROW') AS later
            FROM analytics.discrepancy_records
            GROUP BY customer_id
        )
        SELECT 1 FROM analytics.customer_reconciliation r
        LEFT JOIN evidence e USING (customer_id)
        WHERE r.original_close_adjustment IS DISTINCT FROM coalesce(e.duplicate, 0)
           OR r.restatement_adjustment IS DISTINCT FROM coalesce(e.later, 0)
    ) THEN
        RAISE EXCEPTION 'Record-level evidence does not explain each customer adjustment';
    END IF;

    IF EXISTS (
        WITH expected(customer_id, issue, event_id, source_rows, signed_mrr_impact) AS (
            VALUES
                ('B', 'BACKDATED_DOWNGRADE', 'ev-b-backdated', 'row-13', -80),
                ('C', 'LATE_CANCELLATION', 'ev-c-late-cancel', 'row-12', -80),
                ('E', 'DUPLICATE_BILLING_ROW', 'ev-e-start', 'row-09, row-10', -90)
        ),
        actual AS (
            SELECT customer_id, issue, event_id, source_rows, signed_mrr_impact
            FROM analytics.discrepancy_records
        )
        (SELECT * FROM expected EXCEPT ALL SELECT * FROM actual)
        UNION ALL
        (SELECT * FROM actual EXCEPT ALL SELECT * FROM expected)
    ) THEN
        RAISE EXCEPTION 'Unexpected discrepancy records';
    END IF;
END
$$;

SELECT 'PASS: source grain, MRR bridge, opening cohort NRR, and evidence tie-out' AS result;
