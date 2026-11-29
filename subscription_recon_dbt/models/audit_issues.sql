SELECT issue, count(*) AS evidence_rows, count(DISTINCT customer_id) AS customers,
       sum(signed_mrr_impact) AS net_impact, sum(abs(signed_mrr_impact)) AS gross_impact
FROM {{ ref('fct_discrepancy_records') }}
GROUP BY issue
UNION ALL
SELECT 'UNEXPLAINED_ORIGINAL', count(*), count(*),
       sum(original_unexplained), sum(abs(original_unexplained))
FROM {{ ref('audit_account') }}
WHERE original_unexplained <> 0
HAVING count(*) > 0
UNION ALL
SELECT 'UNEXPLAINED_RESTATEMENT', count(*), count(*),
       sum(restatement_unexplained), sum(abs(restatement_unexplained))
FROM {{ ref('audit_account') }}
WHERE restatement_unexplained <> 0
HAVING count(*) > 0
