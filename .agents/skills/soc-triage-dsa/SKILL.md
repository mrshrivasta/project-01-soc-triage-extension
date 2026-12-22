---
name: soc-triage-dsa
description: Use when analysing SOC alert data in BigQuery - models alert escalation likelihood, analyst load, and alert-fatigue trends with the Gemini Data Science Agent. Triggers on "SOC alerts", "alert triage", "alert fatigue", "analyst load", "escalation model".
---

# SOC Triage Data Science Agent

An extension of the Code Vipassana S17 Project 1 pattern: the churn/revenue
workflow retargeted from retail customers to security operations alerts.

## Dataset contract
`soc_ops.soc_alerts` — one row per alert:
alert_id, ts, source, severity, category, analyst_id, triage_minutes,
enrichment_count, prior_alerts_24h, asset_criticality, escalated, true_positive

## Views
- `v_analyst_load` — per-analyst volume, triage minutes, escalation precision
- `v_alert_fatigue_daily` — daily volume, false-positive ratio, analyst hours
- `v_training_features` — flat feature table with boolean `label`

## Workflow
1. Profile: distribution of severity x category, daily volume trend.
2. Fatigue check: false_positive_ratio vs analyst_hours in `v_alert_fatigue_daily`.
3. Load balance: outliers in `v_analyst_load` by escalation_precision.
4. Model: BQML LOGISTIC_REG on `v_training_features` with auto_class_weights.
5. Score: write `alert_triage_scores`, rank queue by escalation_probability.
6. Report: top drivers via ML.WEIGHTS, recommended triage threshold.

## Prompts
- "Profile the SOC alert dataset and flag the noisiest source/category pairs."
- "Which analysts show high volume but low escalation precision?"
- "Train an escalation classifier and report precision/recall by severity."
- "Recommend a probability cut-off that halves queue volume without losing
  more than 5% of true positives."

## Guardrails
- Never treat `true_positive` as an input feature; it leaks the outcome.
- Report class imbalance before quoting accuracy.
- All thresholds must be stated with the recall cost they imply.
