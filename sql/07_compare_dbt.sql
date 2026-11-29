DO $$
BEGIN
    IF EXISTS (
        (SELECT * FROM analytics.customer_month EXCEPT ALL SELECT * FROM dbt_recon.fct_customer_month)
        UNION ALL
        (SELECT * FROM dbt_recon.fct_customer_month EXCEPT ALL SELECT * FROM analytics.customer_month)
    ) THEN
        RAISE EXCEPTION 'PostgreSQL and dbt differ for customer_month';
    END IF;

    IF EXISTS (
        (SELECT * FROM analytics.mrr_bridge EXCEPT ALL SELECT * FROM dbt_recon.fct_mrr_bridge)
        UNION ALL
        (SELECT * FROM dbt_recon.fct_mrr_bridge EXCEPT ALL SELECT * FROM analytics.mrr_bridge)
    ) THEN
        RAISE EXCEPTION 'PostgreSQL and dbt differ for mrr_bridge';
    END IF;

    IF EXISTS (
        (SELECT * FROM analytics.customer_reconciliation EXCEPT ALL SELECT * FROM dbt_recon.fct_customer_reconciliation)
        UNION ALL
        (SELECT * FROM dbt_recon.fct_customer_reconciliation EXCEPT ALL SELECT * FROM analytics.customer_reconciliation)
    ) THEN
        RAISE EXCEPTION 'PostgreSQL and dbt differ for customer_reconciliation';
    END IF;

    IF EXISTS (
        (SELECT * FROM analytics.discrepancy_records EXCEPT ALL SELECT * FROM dbt_recon.fct_discrepancy_records)
        UNION ALL
        (SELECT * FROM dbt_recon.fct_discrepancy_records EXCEPT ALL SELECT * FROM analytics.discrepancy_records)
    ) THEN
        RAISE EXCEPTION 'PostgreSQL and dbt differ for discrepancy_records';
    END IF;
END
$$;

SELECT 'PASS: all four PostgreSQL and dbt outputs match' AS result;
