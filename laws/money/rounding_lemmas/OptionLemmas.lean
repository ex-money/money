module

public import Elixir.Money.RoundingLawsTest
public import RoundingLemmas

@[expose] public section

/-!
Lemmas for the law R1 over options of the group "rounding" of
`Money.RoundingLawsTest`, about `Money.Rounding.rounding_terms/2`, which
chooses the digits, the increment and the rounding mode from a currency and
the options.

`option_ok` shows `option/3` returns a value for any term, and
`currency_digits_result` and `currency_increment_result` that the digits and
the increment are in range or an error that names its reason, whatever the
currency and the choice.
-/

open Lynx
open Elixir.Money.Rounding

namespace Elixir.Money.RoundingLawsTest

/-- `option/3` returns a value for any options, key and default. -/
theorem option_ok : (o k d : Term) → ∃ v, «option/3» o k d = .ok v
  | .cons x rest, k, d => by
    obtain ⟨v, hv⟩ := option_ok rest k d
    unfold «option/3»
    split
    · simp only [Lynx.Except.guard, Lynx.Except.tryWith, Erlang.erlang.«=:=/2»]
      split <;> simp_all
    · simp [hv]
      done
  | .nil, k, d => ⟨d, by simp [«option/3»]⟩
  | .integer _, k, d => ⟨d, by simp [«option/3»]⟩
  | .float _, k, d => ⟨d, by simp [«option/3»]⟩
  | .atom _, k, d => ⟨d, by simp [«option/3»]⟩
  | .reference _, k, d => ⟨d, by simp [«option/3»]⟩
  | .function .., k, d => ⟨d, by simp [«option/3»]⟩
  | .pid _, k, d => ⟨d, by simp [«option/3»]⟩
  | .tuple _, k, d => ⟨d, by simp [«option/3»]⟩
  | .map _, k, d => ⟨d, by simp [«option/3»]⟩
  | .bitstring .., k, d => ⟨d, by simp [«option/3»]⟩

/-- What `currency_digits/2` returns: digits from 0 to 6143, or an error
that names its reason. -/
def DigitsOut (x : Except Exception Term) : Prop :=
  (∃ n, 0 ≤ n ∧ n ≤ 6143 ∧ x = .ok (.tuple #[.atom "ok", .integer n])) ∨
    ∃ a v, x = .ok (.tuple #[.atom "error", .tuple #[.atom a, v]])

/-- What `currency_increment/2` returns: a positive increment, or an error
that names its reason. -/
def IncrementOut (x : Except Exception Term) : Prop :=
  (∃ n, 0 < n ∧ x = .ok (.tuple #[.atom "ok", .integer n])) ∨
    ∃ a v, x = .ok (.tuple #[.atom "error", .tuple #[.atom a, v]])

theorem checked_digits_out (d : Term) : DigitsOut («checked_digits/1» d) := by
  cases d
  case integer n =>
    by_cases inside : 0 ≤ n ∧ n ≤ 6143
    · left
      exact ⟨n, inside.1, inside.2, by simp [«checked_digits/1», inside.1, inside.2]⟩
    · right
      by_cases low : 0 ≤ n
      · have high : ¬ n ≤ 6143 := fun h => inside ⟨low, h⟩
        simp [«checked_digits/1», low, high]
      · simp [«checked_digits/1», low]
  all_goals (right; simp [«checked_digits/1»])

theorem chosen_digits_out (d : Term) : DigitsOut («chosen_digits/1» d) := by
  cases d
  case integer n =>
    by_cases inside : 0 ≤ n ∧ n ≤ 6143
    · left
      exact ⟨n, inside.1, inside.2, by simp [«chosen_digits/1», inside.1, inside.2]⟩
    · right
      by_cases low : 0 ≤ n
      · have high : ¬ n ≤ 6143 := fun h => inside ⟨low, h⟩
        simp [«chosen_digits/1», low, high]
      · simp [«chosen_digits/1», low]
  all_goals (right; simp [«chosen_digits/1»])

theorem checked_increment_out (i : Term) : IncrementOut («checked_increment/1» i) := by
  cases i
  case integer n =>
    by_cases zero : n = 0
    · subst zero
      left
      exact ⟨1, by omega, by simp [«checked_increment/1»]⟩
    by_cases positive : 0 < n
    · left
      exact ⟨n, positive, by simp [«checked_increment/1», zero, positive]⟩
    · right
      simp [«checked_increment/1», zero, positive]
  case atom name =>
    by_cases none : name = "nil"
    · subst none
      left
      exact ⟨1, by omega, by simp [«checked_increment/1»]⟩
    · right
      simp [«checked_increment/1», none]
  all_goals (right; simp [«checked_increment/1»])

theorem currency_digits_out (c x : Term) : DigitsOut («currency_digits/2» c x) := by
  unfold «currency_digits/2»
  simp only [Lynx.Except.guard_eq, Lynx.Except.tryWith_ok]
  repeat' split
  all_goals first
    | exact checked_digits_out _
    | exact chosen_digits_out _
    | (right; simp; done)
    | skip
  done

theorem currency_increment_out (c x : Term) : IncrementOut («currency_increment/2» c x) := by
  unfold «currency_increment/2»
  repeat' split
  all_goals first
    | exact checked_increment_out _
    | (right; simp; done)
    | skip
  done

end Elixir.Money.RoundingLawsTest
