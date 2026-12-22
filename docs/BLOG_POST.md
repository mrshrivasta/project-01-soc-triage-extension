# From Churn to Alert Fatigue: Retargeting the Gemini Data Science Agent at the SOC

**Code Vipassana Season 17 — Skill Ville Challenge submission**
Author: Karanam Shrivasta · GitHub: [mrshrivasta](https://github.com/mrshrivasta)

## Why this extension

Project 1 of Season 17 builds end-to-end churn and revenue models with the
Gemini Data Science Agent. The shape of that problem — a wide event table, a
binary outcome, an asymmetric cost between false positives and false negatives —
is the shape of security-operations triage. So instead of bringing another
retail dataset, I brought a SOC dataset and kept the agentic workflow intact.

Retail churn asks: *which customer leaves?*
SOC triage asks: *which alert deserves a human?*

Same agent, same stack, different blast radius.

## The dataset

20,000 synthetic SOC alerts in BigQuery as `soc_ops.soc_alerts` — one row per
alert: source, severity, category, assigned analyst, triage minutes, enrichment
count, prior alert volume in the preceding 24 hours, asset criticality, whether
it was escalated, whether it was ultimately a true positive.

Escalation rate tracks severity as you'd expect:

| severity | alerts | escalation rate |
|---|---|---|
| critical | 5,001 | 0.675 |
| high | 4,933 | 0.499 |
| medium | 5,037 | 0.317 |
| low | 5,029 | 0.128 |

Base escalation rate across the corpus is roughly 40%. The generator also
encodes alert fatigue deliberately: escalation probability *falls* as the
analyst's prior-24h alert count rises. That was the term I wanted the agent to
recover.

## What I added on top of the lab

### 1. Three analytics views

`v_analyst_load` aggregates per analyst and exposes escalation *precision* —
the difference between an analyst who escalates a lot and one who escalates
well. `v_alert_fatigue_daily` pairs daily false-positive ratio against total
analyst hours. `v_training_features` is the flat feature table, with
`true_positive` removed; leaving it in would have leaked the outcome and
produced a flattering AUC that costs you a production incident.

### 2. A BQML escalation classifier

```sql
CREATE OR REPLACE MODEL `soc_ops.escalation_clf`
OPTIONS(model_type='LOGISTIC_REG', input_label_cols=['label'],
        auto_class_weights=TRUE) AS
SELECT * FROM `soc_ops.v_training_features`;
```

Evaluation on the held-out split:

| metric | value |
|---|---|
| precision | 0.602 |
| recall | 0.720 |
| accuracy | 0.684 |
| F1 | 0.656 |
| log loss | 0.582 |
| ROC AUC | 0.759 |

That is a modest model, and it should be. Against a ~40% base rate, accuracy of
0.684 is a real but unspectacular lift, and AUC 0.759 is what you get when the
signal is genuine and the noise is also genuine. A number closer to 0.99 would
have been evidence of leakage, not of skill.

### 3. What drives escalation

`ML.WEIGHTS` on the numeric features:

| feature | weight |
|---|---|
| asset_criticality | +0.2054 |
| prior_alerts_24h | **-0.0207** |
| triage_minutes | +0.0174 |
| enrichment_count | -0.0071 |

Asset criticality dominates, which is unsurprising. The interesting coefficient
is the negative one: the more alerts an analyst has already seen in the last 24
hours, the *less* likely the next alert is to be escalated. The model recovered
the fatigue term. In plain terms, the same alert gets escalated less often when
the analyst is already buried. The model does not fix that — it makes it
measurable.

### 4. A scored triage queue, and an honest threshold

`ML.PREDICT` writes `alert_triage_scores`, turning the backlog into a ranked
queue instead of a timestamped list. The sweep:

| threshold | queue size | queue fraction | true-positive recall |
|---|---|---|---|
| 0.2 | 16,993 | 0.850 | 0.946 |
| 0.3 | 14,641 | 0.732 | 0.881 |
| 0.4 | 12,416 | 0.621 | 0.793 |
| 0.5 | 9,995 | 0.500 | 0.685 |
| 0.6 | 7,109 | 0.355 | 0.521 |
| 0.7 | 4,113 | 0.206 | 0.324 |

I had set out to find a cut-off that halves the queue while losing under 5% of
true positives. **No such threshold exists in this data.** The cut-off that
halves the queue (0.5) costs 31.5% of true positives. The nearest defensible
trade is **0.3**: it removes 27% of the queue at the cost of 11.9% of true
positives.

Whether that is acceptable is an operational decision, not a modelling one — it
depends on what a missed true positive costs relative to an analyst-hour. The
model's job is to price the trade, not to make it. Reporting the threshold
without its recall cost would have been the more impressive and less useful
result.

### 5. A negative result worth reporting

`v_analyst_load` was built to find load imbalance. It found none: escalation
precision across all twelve analysts falls in a narrow 0.701–0.727 band, with
alert volume between 1,651 and 1,701 and average triage time between 28.5 and
29.3 minutes.

That is correct, and it is a property of the data, not of the view. The
generator assigns analysts uniformly at random, so there is no per-analyst
signal to recover. The view works; this corpus has nothing for it to say. On
real SOC data, where shift patterns and tier assignment are anything but
uniform, it would. I'm reporting the flat result rather than reaching for a
narrative, because a view that "finds" structure in uniform random data is a
view you cannot trust on real data either.

### 6. A reusable Agent Skill

`.agents/skills/soc-triage-dsa/SKILL.md` packages the workflow — dataset
contract, view definitions, the six-step sequence, starter prompts, and the
guardrails. Point it at any SOC table matching the contract and the workflow
runs.

## Reproducing it

Clone the base repo, run `infra/01` and `infra/02`, then the extension block in
`extension/`: it creates the dataset, generates and loads the CSV, builds the
views, trains and evaluates the model, and writes the scored queue. Teardown is
`infra/99_cleanup.sh` plus `bq rm -r -f -d $PROJECT_ID:soc_ops`.

## Guardrails worth keeping

- Never feed the outcome column back in as a feature.
- State the base rate before quoting any accuracy figure.
- Every threshold recommendation ships with its recall cost.
- Report the negative result when the data has nothing to say.
- Synthetic data proves the pipeline, never the finding.

## Links

- Base repo: `AbiramiSukumaran/project-01-data-science-agent`
- Extension: `extension/` and `.agents/skills/soc-triage-dsa/`
