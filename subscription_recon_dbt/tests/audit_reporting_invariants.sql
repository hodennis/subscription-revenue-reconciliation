WITH expected AS (
    SELECT (SELECT count(*) FROM {{ ref('stg_crm_report') }}) AS accounts,
           (SELECT count(*) FROM {{ ref('audit_account') }}) AS audited
),
failures AS (
    SELECT 'account_coverage' AS check_name
    FROM expected
    WHERE accounts = 0 OR accounts IS DISTINCT FROM audited
       OR (SELECT count(*) FROM {{ ref('audit_summary') }}) <> 1
    UNION ALL
    SELECT 'reconciliation_arithmetic'
    FROM {{ ref('audit_summary') }} s
    LEFT JOIN {{ ref('fct_mrr_bridge') }} b ON b.month_end = s.report_month_end
    WHERE s.corrected_mrr IS NULL
       OR s.published_mrr + s.original_explained + s.original_unexplained_net
          IS DISTINCT FROM s.clean_original_mrr
       OR s.clean_original_mrr + s.restatement_explained + s.restatement_unexplained_net
          IS DISTINCT FROM s.corrected_mrr
       OR b.closing_mrr IS DISTINCT FROM s.corrected_mrr
    UNION ALL
    SELECT 'retention_bounds'
    FROM {{ ref('retention_metrics') }}
    WHERE grr NOT BETWEEN 0 AND 1 OR logo_retention NOT BETWEEN 0 AND 1 OR grr > nrr
)
SELECT * FROM failures
