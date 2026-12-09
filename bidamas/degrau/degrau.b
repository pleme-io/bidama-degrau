@moduledoc """
degrau (one stair step) — the tier ladder's escalation policy.

A ladder is tiers ordered cheapest first. Work starts at the first tier and
climbs one step per refusal: the step carries the gate's typed reason and the
artifact's hash, never a transcript, so the tier above sees what was refused
and not the conversation that failed. Above the last tier stands the human:
`step_up` answers the keyword :human there, because a value with no fields is
a keyword.

    step_up(ladder([tier(:ergo, "m", 100, 2), tier(:opus, "m2", 900, 1)]), :ergo).name #=> :opus
"""

use("kazu", [:sum])
use("retsu", %i[first flat_map is_empty last])
use("tesuto", [:raises?])

@doc """
tier: one rung of a ladder: its name, the model it runs, its budget in
micro-units and how many retries it gets before the step up.

    tier(:ergo, "m", 100, 2).budget_micros #=> 100
"""
record tier(name, model, budget_micros, retries)

@doc """
escalation: the record of one climb: the typed refusal reason, the tier
refused, the tier above it (or :human), and the artifact's BLAKE3.

    escalation(:tests_failed, :a, :b, "b3:aa").to_tier #=> :b
"""
record escalation(reason, from_tier, to_tier, artifact_b3)

@doc """
names: each tier's name, in ladder order.

    names(ladder([tier(:a, "m", 1, 1)])) #=> [:a]
"""
def names(tiers)
  map((t) -> t.name, tiers)
end

@doc """
problems: every reason `ladder` would refuse these tiers, as data: no tiers
at all, a member that is not a `degrau::tier`, two tiers naming one name, or
a negative budget or retry count. A sound ladder answers [].

    problems([tier(:a, "m", 1, 1)]) #=> []
"""
def problems(tiers)
  not_tiers = filter((t) -> not tier?(t), tiers)
  seen = []
  dupes = []
  map(
    fn(t)
      if tier?(t)
        if member?(t.name, seen)
          set!(dupes, append(dupes, [t.name]))
        else
          set!(seen, append(seen, [t.name]))
        end
      end
    end,
    tiers
  )
  append(
    append(
      map(
        (t) -> [:not_a_tier, "a ladder member is a degrau::tier: #{to_s(t)}"],
        not_tiers
      ),
      map((n) -> [:duplicate, "two tiers name #{to_s(n)}"], dupes)
    ),
    append(
      if is_empty(tiers)
        [[:empty, "a ladder has at least one tier"]]
      else
        []
      end,
      flat_map(
        tiers,
        fn(t)
          append(
            if tier?(t) and t.budget_micros < 0
              [
                [
                  :negative_budget,
                  "#{to_s(t.name)}: a budget is never negative"
                ]
              ]
            else
              []
            end,
            if tier?(t) and t.retries < 0
              [
                [
                  :negative_retries,
                  "#{to_s(t.name)}: a retry count is never negative"
                ]
              ]
            else
              []
            end
          )
        end
      )
    )
  )
end

@doc """
ladder: tiers as a ladder, checked: tiers whose problems are not empty raise
one error at this boundary naming every one of them.

    first(ladder([tier(:a, "m", 1, 1)])).name #=> :a
"""
def ladder(tiers)
  found = problems(tiers)
  if is_empty(found)
    tiers
  else
    raise(
      :bad_ladder,
      join(map((p) -> "#{to_s(first(p))}: #{to_s(second(p))}", found), "; ")
    )
  end
end

@doc """
step_up: the tier one step above `current_name`, in ladder order. The step
above the last tier is the human one and answers :human; a name the ladder
does not hold raises :unknown_tier.

    step_up(ladder([tier(:a, "m", 1, 1), tier(:b, "m", 1, 1)]), :b) #=> :human
"""
def step_up(tiers, current_name)
  ns = names(tiers)
  if not member?(current_name, ns)
    raise(:unknown_tier, "the ladder holds no tier #{to_s(current_name)}")
  elsif current_name == last(ns)
    :human
  else
    tiers[position(current_name, ns) + 1]
  end
end

@doc """
escalation_for: the record of one climb: the gate's typed refusal reason, the
tier refused, the tier above it (or :human), and the artifact's BLAKE3, so
the step carries what was refused and never the transcript that failed.

    escalation_for(ladder([tier(:a, "m", 1, 1)]), :a, :tests_failed, "b3:aa").to_tier #=> :human
"""
def escalation_for(tiers, from_name, reason, artifact_b3)
  to = step_up(tiers, from_name)
  escalation(
    reason,
    from_name,
    if to == :human
      :human
    else
      to.name
    end,
    artifact_b3
  )
end

@doc """
budget_problems: why a tier's budget would refuse these attempts, as data:
one [:over_budget, why] pair when the attempts together (their `kazu::sum`)
spend past the budget, [] inside it.

    budget_problems(tier(:a, "m", 500, 1), [350]) #=> []
"""
def budget_problems(t, attempts)
  total = sum(attempts)
  if total > t.budget_micros
    [
      [
        :over_budget,
        "#{to_s(t.name)}: spent #{to_s(total)} of a budget #{to_s(t.budget_micros)}"
      ]
    ]
  else
    []
  end
end

test "an empty ladder and no attempts are each refused or cost nothing"
  assert problems([]) == [[:empty, "a ladder has at least one tier"]]
  assert sum([]) == 0
  assert budget_problems(tier(:a, "m", 0, 0), []) == []
end

test "a step up lands on the next tier and the last step is the human"
  l = ladder([tier(:ergo, "m1", 100, 2), tier(:opus, "m2", 900, 1)])
  assert first(l).name == :ergo
  assert step_up(l, :ergo) == tier(:opus, "m2", 900, 1)
  assert step_up(l, :opus) == :human
  assert names(l) == %i[ergo opus]
end

test "an escalation carries the reason, both tiers and the artifact hash"
  l = ladder([tier(:a, "m", 1, 1), tier(:b, "m", 2, 1)])
  e = escalation_for(l, :a, :tests_failed, "b3:ff00")
  assert e == escalation(:tests_failed, :a, :b, "b3:ff00")
  assert escalation_for(l, :b, :gate_refused, "b3:ee").to_tier == :human
end

test "sums and budgets check by hand"
  assert sum([100, 200, 50]) == 350
  t = tier(:ergo, "m", 500, 2)
  assert budget_problems(t, [350]) == []
  assert not is_empty(budget_problems(t, [350, 250]))
end

test "a broken ladder, a duplicate name and an unknown tier are each caught"
  assert not is_empty(problems([1]))
  assert not is_empty(problems([tier(:a, "m", 1, 1), tier(:a, "m", 1, 1)]))
  assert not is_empty(problems([tier(:a, "m", -1, 1)]))
  assert not is_empty(problems([tier(:a, "m", 1, -1)]))
  assert raises?(:bad_ladder, () -> ladder([1]))
  assert raises?(:bad_ladder, () -> ladder([]))
  assert raises?(
    :unknown_tier,
    () -> step_up(ladder([tier(:a, "m", 1, 1)]), :zzz)
  )
  assert not raises?(:bad_ladder, () -> ladder([tier(:a, "m", 1, 1)]))
end
