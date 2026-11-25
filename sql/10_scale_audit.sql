CREATE OR REPLACE VIEW analytics.audit_account AS
WITH evidence AS (
    SELECT customer_id,
           sum(signed_mrr_impact) FILTER (WHERE issue IN ('DUPLICATE_BILLING_ROW', 'ANNUAL_TERM_MISNORMALIZED')) AS original_evidence,
           sum(signed_mrr_impact) FILTER (WHERE issue NOT IN ('DUPLICATE_BILLING_ROW', 'ANNUAL_TERM_MISNORMALIZED')) AS restatement_evidence
    FROM analytics.discrepancy_records
    GROUP BY customer_id
)
SELECT r.*,
       coalesce(e.original_evidence, 0) AS original_evidence,
       coalesce(e.restatement_evidence, 0) AS restatement_evidence,
       r.original_close_adjustment - coalesce(e.original_evidence, 0) AS original_unexplained,
       r.restatement_adjustment - coalesce(e.restatement_evidence, 0) AS restatement_unexplained
FROM analytics.customer_reconciliation r
LEFT JOIN evidence e USING (customer_id);

CREATE OR REPLACE VIEW analytics.audit_summary AS
SELECT report_month_end, report_cutoff, corrected_cutoff, count(*) AS customers,
       sum(reported_mrr_usd) AS published_mrr,
       sum(same_cutoff_billing_mrr) AS clean_original_mrr,
       sum(corrected_mrr) AS corrected_mrr,
       sum(original_evidence) AS original_explained,
       sum(restatement_evidence) AS restatement_explained,
       sum(original_unexplained) AS original_unexplained_net,
       sum(abs(original_unexplained)) AS original_unexplained_gross,
       count(*) FILTER (WHERE original_unexplained <> 0) AS original_unexplained_accounts,
       sum(restatement_unexplained) AS restatement_unexplained_net,
       sum(abs(restatement_unexplained)) AS restatement_unexplained_gross
FROM analytics.audit_account
GROUP BY report_month_end, report_cutoff, corrected_cutoff;

CREATE OR REPLACE VIEW analytics.audit_issues AS
SELECT issue, count(*) AS evidence_rows, count(DISTINCT customer_id) AS customers,
       sum(signed_mrr_impact) AS net_impact, sum(abs(signed_mrr_impact)) AS gross_impact
FROM analytics.discrepancy_records
GROUP BY issue
UNION ALL
SELECT 'UNEXPLAINED_ORIGINAL', count(*), count(*),
       sum(original_unexplained), sum(abs(original_unexplained))
FROM analytics.audit_account
WHERE original_unexplained <> 0
HAVING count(*) > 0
UNION ALL
SELECT 'UNEXPLAINED_RESTATEMENT', count(*), count(*),
       sum(restatement_unexplained), sum(abs(restatement_unexplained))
FROM analytics.audit_account
WHERE restatement_unexplained <> 0
HAVING count(*) > 0;

DO $$
BEGIN
    IF (SELECT count(*) FROM analytics.audit_account) <> (SELECT count(*) FROM raw.crm_export)
       OR (SELECT count(*) FROM analytics.customer_month) <> 3 * (SELECT count(*) FROM raw.crm_export)
       OR (SELECT count(*) FROM analytics.audit_summary) <> 1
       OR EXISTS (
           SELECT 1 FROM analytics.audit_summary
           WHERE corrected_mrr IS DISTINCT FROM (
               SELECT closing_mrr FROM analytics.mrr_bridge WHERE month_end = report_month_end
           )
       ) THEN
        RAISE EXCEPTION 'Generated data failed account, month, or corrected MRR coverage';
    END IF;

    IF EXISTS (
        SELECT 1 FROM analytics.retention_metrics r
        JOIN analytics.mrr_bridge b USING (month_end)
        WHERE b.bridge_residual IS DISTINCT FROM 0 OR b.nrr IS DISTINCT FROM r.nrr
           OR r.grr NOT BETWEEN 0 AND 1 OR r.logo_retention NOT BETWEEN 0 AND 1
           OR r.grr > r.nrr
    ) THEN
        RAISE EXCEPTION 'Generated data failed the monthly bridge or retention checks';
    END IF;

    IF EXISTS (
        SELECT 1 FROM analytics.audit_account
        WHERE total_adjustment IS NULL
           OR total_adjustment <> original_close_adjustment + restatement_adjustment
    ) THEN
        RAISE EXCEPTION 'Generated data failed its per-account restatement checks';
    END IF;
END
$$;

SELECT * FROM analytics.audit_summary;
SELECT * FROM analytics.audit_issues ORDER BY gross_impact DESC, issue;
