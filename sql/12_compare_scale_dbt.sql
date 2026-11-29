\ir 07_compare_dbt.sql

DO $$
DECLARE
    relation_name text;
    differs boolean;
BEGIN
    FOREACH relation_name IN ARRAY ARRAY['retention_metrics', 'audit_account', 'audit_summary', 'audit_issues']
    LOOP
        EXECUTE format(
            'SELECT EXISTS (
                (SELECT * FROM analytics.%1$I EXCEPT ALL SELECT * FROM dbt_recon.%1$I)
                UNION ALL
                (SELECT * FROM dbt_recon.%1$I EXCEPT ALL SELECT * FROM analytics.%1$I)
            )', relation_name
        ) INTO differs;
        IF differs THEN
            RAISE EXCEPTION 'PostgreSQL and dbt differ for %', relation_name;
        END IF;
    END LOOP;
END
$$;

SELECT 'PASS: all eight scale outputs agree between PostgreSQL and dbt' AS result;
