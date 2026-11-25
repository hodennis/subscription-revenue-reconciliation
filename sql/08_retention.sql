CREATE OR REPLACE VIEW analytics.retention_metrics AS
SELECT month_end,
       sum(opening_mrr) AS opening_mrr,
       sum(closing_mrr) AS closing_mrr,
       count(*) FILTER (WHERE opening_mrr > 0) AS opening_logos,
       count(*) FILTER (WHERE opening_mrr > 0 AND closing_mrr > 0) AS retained_logos,
       round(sum(closing_mrr) FILTER (WHERE opening_mrr > 0)
             / nullif(sum(opening_mrr), 0), 6) AS nrr,
       round(sum(least(opening_mrr, closing_mrr)) FILTER (WHERE opening_mrr > 0)
             / nullif(sum(opening_mrr), 0), 6) AS grr,
       round(count(*) FILTER (WHERE opening_mrr > 0 AND closing_mrr > 0)::numeric
             / nullif(count(*) FILTER (WHERE opening_mrr > 0), 0), 6) AS logo_retention
FROM analytics.customer_month
GROUP BY month_end;
