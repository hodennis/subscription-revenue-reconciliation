WITH calendar(month_end) AS (
    VALUES (DATE '2024-12-31'), (DATE '2025-01-31'),
           (DATE '2025-02-28'), (DATE '2025-03-31')
)
SELECT month_end, DATE '2025-04-05' AS knowledge_cutoff, 'RESTATED' AS close_version
FROM calendar
UNION ALL
SELECT DISTINCT report_month_end, report_cutoff, 'ORIGINAL'
FROM {{ ref('stg_crm_report') }}
