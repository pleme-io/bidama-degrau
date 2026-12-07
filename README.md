# bidama-degrau

degrau (one stair step): the tier ladder — escalation policy. Work starts at
the cheapest tier and climbs one step per typed gate refusal; the step carries
the gate's reason and the artifact's hash, never a transcript. Above the last
tier stands the human: `step_up` answers `:human` there.

## Use

In a project's Bluefile:

```
source("bidama-degrau", "github:pleme-io/bidama-degrau", "bidamas")
```

Then run `blue lock .` and load it from a `.b` file:

```
use("degrau", %i[budget_problems escalation_for ladder tier])
```

## The words

- `degrau::ladder(tiers)` — tiers ordered cheapest first, checked: problems
  raise one error at the boundary (`degrau::problems` is the data form).
- `degrau::step_up(ladder, current_name)` — the next tier, or `:human` past
  the top.
- `degrau::escalation_for(ladder, from_name, reason, artifact_b3)` — the
  record of one climb.
- `degrau::budget_problems(tier, attempts)` — `[:over_budget, why]` as data
  when the attempts' `kazu::sum` spends past the tier's budget.
