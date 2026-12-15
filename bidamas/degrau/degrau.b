@moduledoc """
degrau (one stair step) — the escalation policy over model grades.

`grades` are model grades ordered cheapest first. Work starts at the first
grade and climbs one step per refusal: the step carries the gate's typed
reason and the artifact's hash, never a transcript, so the grade above sees
what was refused and not the conversation that failed. Above the last grade
stands the human: `step_up` answers the keyword :human there, because a value
with no fields is a keyword.

    step_up(grades([grade(:ergo, "m", 100, 2), grade(:opus, "m2", 900, 1)]), :ergo).name #=> :opus
"""

use("kazu", [:sum])
use("retsu", %i[first flat_map is_empty last])
use("tesuto", [:raises?])

legacy_names(
  "0.1.1",
  [["tier", "degrau::grade", ""], ["ladder", "degrau::grades", ""]]
)

@doc """
grade: one model grade: its name, the model it runs, its budget in
micro-units and how many retries it gets before the step up.

    grade(:ergo, "m", 100, 2).budget_micros #=> 100
"""
record grade(name, model, budget_micros, retries)

@doc """
escalation: the record of one climb: the typed refusal reason, the grade
refused, the grade above it (or :human), and the artifact's BLAKE3.

    escalation(:tests_failed, :a, :b, "b3:aa").to_grade #=> :b
"""
record escalation(reason, from_grade, to_grade, artifact_b3)

@doc """
names: each grade's name, in grade order.

    names(grades([grade(:a, "m", 1, 1)])) #=> [:a]
"""
def names(gs)
  map((g) -> g.name, gs)
end

@doc """
problems: every reason `grades` would refuse these grades, as data: no grades
at all, a member that is not a `degrau::grade`, two grades naming one name, or
a negative budget or retry count. Sound grades answer [].

    problems([grade(:a, "m", 1, 1)]) #=> []
"""
def problems(gs)
  not_grades = filter((g) -> not grade?(g), gs)
  seen = []
  dupes = []
  map(
    fn(g)
      if grade?(g)
        if member?(g.name, seen)
          set!(dupes, append(dupes, [g.name]))
        else
          set!(seen, append(seen, [g.name]))
        end
      end
    end,
    gs
  )
  append(
    append(
      map(
        fn(g)
          [:not_a_grade, "a member of grades is a degrau::grade: #{to_s(g)}"]
        end,
        not_grades
      ),
      map((n) -> [:duplicate, "two grades name #{to_s(n)}"], dupes)
    ),
    append(
      if is_empty(gs)
        [[:empty, "grades hold at least one grade"]]
      else
        []
      end,
      flat_map(
        gs,
        fn(g)
          append(
            if grade?(g) and g.budget_micros < 0
              [
                [
                  :negative_budget,
                  "#{to_s(g.name)}: a budget is never negative"
                ]
              ]
            else
              []
            end,
            if grade?(g) and g.retries < 0
              [
                [
                  :negative_retries,
                  "#{to_s(g.name)}: a retry count is never negative"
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
grades: model grades in order, cheapest first, checked: grades whose problems
are not empty raise one error at this boundary naming every one of them.

    first(grades([grade(:a, "m", 1, 1)])).name #=> :a
"""
def grades(gs)
  found = problems(gs)
  if is_empty(found)
    gs
  else
    raise(
      :bad_grades,
      join(map((p) -> "#{to_s(first(p))}: #{to_s(second(p))}", found), "; ")
    )
  end
end

@doc """
step_up: the grade one step above `current_name`, in grade order. The step
above the last grade is the human one and answers :human; a name the grades
do not hold raises :unknown_grade.

    step_up(grades([grade(:a, "m", 1, 1), grade(:b, "m", 1, 1)]), :b) #=> :human
"""
def step_up(gs, current_name)
  ns = names(gs)
  if not member?(current_name, ns)
    raise(:unknown_grade, "the grades hold no grade #{to_s(current_name)}")
  elsif current_name == last(ns)
    :human
  else
    gs[position(current_name, ns) + 1]
  end
end

@doc """
escalation_for: the record of one climb: the gate's typed refusal reason, the
grade refused, the grade above it (or :human), and the artifact's BLAKE3, so
the step carries what was refused and never the transcript that failed.

    escalation_for(grades([grade(:a, "m", 1, 1)]), :a, :tests_failed, "b3:aa").to_grade #=> :human
"""
def escalation_for(gs, from_name, reason, artifact_b3)
  to = step_up(gs, from_name)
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
budget_problems: why a grade's budget would refuse these attempts, as data:
one [:over_budget, why] pair when the attempts together (their `kazu::sum`)
spend past the budget, [] inside it.

    budget_problems(grade(:a, "m", 500, 1), [350]) #=> []
"""
def budget_problems(g, attempts)
  total = sum(attempts)
  if total > g.budget_micros
    [
      [
        :over_budget,
        "#{to_s(g.name)}: spent #{to_s(total)} of a budget #{to_s(g.budget_micros)}"
      ]
    ]
  else
    []
  end
end

test "empty grades and no attempts are each refused or cost nothing"
  assert problems([]) == [[:empty, "grades hold at least one grade"]]
  assert sum([]) == 0
  assert budget_problems(grade(:a, "m", 0, 0), []) == []
end

test "a step up lands on the next grade and the last step is the human"
  l = grades([grade(:ergo, "m1", 100, 2), grade(:opus, "m2", 900, 1)])
  assert first(l).name == :ergo
  assert step_up(l, :ergo) == grade(:opus, "m2", 900, 1)
  assert step_up(l, :opus) == :human
  assert names(l) == %i[ergo opus]
end

test "an escalation carries the reason, both grades and the artifact hash"
  l = grades([grade(:a, "m", 1, 1), grade(:b, "m", 2, 1)])
  e = escalation_for(l, :a, :tests_failed, "b3:ff00")
  assert e == escalation(:tests_failed, :a, :b, "b3:ff00")
  assert escalation_for(l, :b, :gate_refused, "b3:ee").to_grade == :human
end

test "sums and budgets check by hand"
  assert sum([100, 200, 50]) == 350
  g = grade(:ergo, "m", 500, 2)
  assert budget_problems(g, [350]) == []
  assert not is_empty(budget_problems(g, [350, 250]))
end

test "broken grades, a duplicate name and an unknown grade are each caught"
  assert not is_empty(problems([1]))
  assert not is_empty(problems([grade(:a, "m", 1, 1), grade(:a, "m", 1, 1)]))
  assert not is_empty(problems([grade(:a, "m", -1, 1)]))
  assert not is_empty(problems([grade(:a, "m", 1, -1)]))
  assert raises?(:bad_grades, () -> grades([1]))
  assert raises?(:bad_grades, () -> grades([]))
  assert raises?(
    :unknown_grade,
    () -> step_up(grades([grade(:a, "m", 1, 1)]), :zzz)
  )
  assert not raises?(:bad_grades, () -> grades([grade(:a, "m", 1, 1)]))
end
