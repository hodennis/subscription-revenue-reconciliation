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
FROM {{ ref('audit_account') }}
GROUP BY report_month_end, report_cutoff, corrected_cutoff
