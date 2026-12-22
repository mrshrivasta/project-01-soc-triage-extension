-- Top escalation drivers
SELECT * FROM ML.WEIGHTS(MODEL `soc_ops.escalation_clf`);
-- Threshold sweep
SELECT t AS threshold,
       COUNTIF(escalation_probability >= t) AS queue_size,
       ROUND(COUNTIF(escalation_probability >= t)/COUNT(*),3) AS queue_fraction
FROM `soc_ops.alert_triage_scores`, UNNEST([0.2,0.3,0.4,0.5,0.6,0.7]) t
GROUP BY t ORDER BY t;
