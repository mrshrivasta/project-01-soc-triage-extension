CREATE OR REPLACE VIEW `gdp-event-5y3urd.soc_ops.v_analyst_load` AS
SELECT analyst_id, COUNT(*) AS alerts_handled, SUM(triage_minutes) AS triage_minutes_total,
       ROUND(AVG(triage_minutes),2) AS avg_triage_minutes, ROUND(AVG(escalated),4) AS escalation_rate,
       ROUND(SAFE_DIVIDE(SUM(true_positive),SUM(escalated)),4) AS escalation_precision
FROM `gdp-event-5y3urd.soc_ops.soc_alerts` GROUP BY analyst_id;

CREATE OR REPLACE VIEW `gdp-event-5y3urd.soc_ops.v_alert_fatigue_daily` AS
SELECT DATE(ts) AS day, COUNT(*) AS alerts, SUM(escalated) AS escalations,
       ROUND(1 - SAFE_DIVIDE(SUM(true_positive),COUNT(*)),4) AS false_positive_ratio,
       ROUND(SUM(triage_minutes)/60,2) AS analyst_hours
FROM `gdp-event-5y3urd.soc_ops.soc_alerts` GROUP BY day;

CREATE OR REPLACE VIEW `gdp-event-5y3urd.soc_ops.v_training_features` AS
SELECT severity, category, source, asset_criticality, prior_alerts_24h, enrichment_count,
       triage_minutes, CAST(escalated AS BOOL) AS label
FROM `gdp-event-5y3urd.soc_ops.soc_alerts`;
