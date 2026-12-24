# The QA posture contract (`QA_STATUS` / `EVIDENCE`)

QA is a first-class, recorded decision, not something review has to catch. A `qa:browser` run ends by STATING its posture in a fixed format. Nothing enforces it; it is the record of what was checked.

The postures are **two-phase**: Development QA is verified in a dev / preview environment before the PR merges; Production QA is verified live after deploy. The legacy flat `verified` stays valid as an alias for `dev_verified`. The two-phase QA plan itself (Development + Production checklists) is authored into the PR body by `/qa:plan`; the posture line below states which phase you verified.

## The postures

```
QA_STATUS: dev_verified
EVIDENCE: <command run / URL hit / screenshot path / test name proving you exercised the Development QA Plan live in dev / preview>
# `verified` is the same posture.

QA_STATUS: prod_verified
EVIDENCE: <live check proving the Production QA Plan passed after deploy (build-procedure step 11)>

QA_STATUS: awaiting_human
DRIVER: <roster id, usually mujtaba>
CHECK: <the exact thing the human must do, and what they should see>
PHASE: <dev or prod>      # only a human can do the last check; nothing failed
EVIDENCE: <the rows you ran; unless PHASE is plainly dev, cite the exact production artifact>

QA_STATUS: blocked
REASON: <what prevents QA right now>

QA_STATUS: skip_requested
REASON: <why QA is not feasible>          # needs no approval

QA_STATUS: skip_approved
QA_SKIP_APPROVED_BY: <github-handle> <YYYY-MM-DD> <why QA is not feasible / not needed>
```

## Intermediate postures

The full contract for every posture is `docs/qa-status-postures.md` at the qa plugin's root.

If QA is genuinely infeasible, state `skip_requested` + `REASON` and carry on. Use `skip_approved` only when a human signed off on their own.

`awaiting_human` ends the turn honestly while the human's check is pending. Leave that check's Dev QA box unchecked until they report back. Run every check you can before handing off; `CHECK:` names only what no agent can do. Unless the handoff is plainly `PHASE: dev`, cite the plan's exact production artifact on an `EVIDENCE:` line; one naming only a base or proxy artifact does not meet the bar. While waiting, write "I'll mark it verified once you confirm", never the literal `QA_STATUS: prod_verified` line.

## Honesty (non-negotiable)

Nothing verifies your evidence. That makes honesty your job. Emit `QA_STATUS: verified` ONLY when you actually drove the real UI and observed the outcome. Never from a dry run, a code read, or an endpoint-only check. If you got partway, emit `blocked` with what you reached. A fabricated `verified` defeats the entire point.

## What good evidence looks like

Cite real, checkable artifacts, mirroring the report's scenario table:

```
QA_STATUS: verified
EVIDENCE: drove /suggest-intros/ live via abrowser for all 3 scenarios + the 🔍 company-blanked probe; observed 302 -> /preview/ (scenario 1) and 302 -> /complete/ (probe) via location.pathname; screenshots in ~/.gstack/projects/<slug>/qa-quincey/reports/; 72 targeted tests green.
```
