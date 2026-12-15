# bidama-degrau

degrau (one stair step): the escalation policy over model grades. Work starts
at the cheapest grade and climbs one step per typed gate refusal; the step
carries the gate's reason and the artifact's hash, never a transcript. Above
the last grade stands the human: `step_up` answers `:human` there.

## Use

In a project's Bluefile:

```
source("bidama-degrau", "github:pleme-io/bidama-degrau", "bidamas")
```

Then run `blue lock .` and load it from a `.b` file:

```
use("degrau", %i[budget_problems escalation_for grade grades])
```

## The words

- `degrau::grade(name, model, budget_micros, retries)` — one model grade.
- `degrau::grades(gs)` — model grades ordered cheapest first, checked:
  problems raise one error at the boundary (`degrau::problems` is the data
  form).
- `degrau::step_up(grades, current_name)` — the next grade, or `:human` past
  the top.
- `degrau::escalation_for(grades, from_name, reason, artifact_b3)` — the
  record of one climb.
- `degrau::budget_problems(grade, attempts)` — `[:over_budget, why]` as data
  when the attempts' `kazu::sum` spends past the grade's budget.

## Retired words

From 0.1.1, `tier` is `grade` and `ladder` is `grades` (`bidamas/NAMES.md`).
An old caller gets the error with its fix; `blue check --fix` rewrites it.
