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

theorem digits_true (t : Term) (h : «digits?/1» t = .ok (.atom "true")) :
    ∃ n, t = .integer n ∧ 0 ≤ n ∧ n ≤ 6143 := by
  cases t <;> simp [«digits?/1»] at h
  exact ⟨_, rfl, by omega, by omega⟩

theorem increment_true (t : Term) (h : «increment?/1» t = .ok (.atom "true")) :
    t = .atom "nil" ∨ ∃ n, t = .integer n ∧ 0 ≤ n := by
  cases t <;> simp [«increment?/1», Erlang.erlang.«==/2»] at h
  all_goals simp_all
  done

theorem iso_true (t : Term)
    (h : Lynx.Except.orElse (Erlang.erlang.«==/2» t (.atom "nil")) («digits?/1» t) =
      .ok (.atom "true")) :
    t = .atom "nil" ∨ ∃ n, t = .integer n ∧ 0 ≤ n ∧ n ≤ 6143 := by
  cases t <;> simp [«digits?/1», Erlang.erlang.«==/2»] at h
  all_goals simp_all
  done

/-- A digits field of a shaped currency: from 0 to 6143. -/
def DigitsField (l : Option Term) : Prop :=
  ∃ n, l = some (.integer n) ∧ 0 ≤ n ∧ n ≤ 6143

/-- The ISO digits of a shaped currency: `nil` or a digits field. -/
def IsoField (l : Option Term) : Prop :=
  l = some (.atom "nil") ∨ DigitsField l

/-- An increment field of a shaped currency: `nil` or a non-negative integer. -/
def IncrementField (l : Option Term) : Prop :=
  l = some (.atom "nil") ∨ ∃ n, l = some (.integer n) ∧ 0 ≤ n

/-- A shaped currency is a `%Localize.Currency{}` map whose fields are in range. -/
theorem shaped_map (c : Term) (h : «currency_shaped?/1» c = .ok (.atom "true")) :
    ∃ entries, c = .map entries ∧
      Term.mapLookup entries (.atom "__struct__") = some (.atom "Elixir.Localize.Currency") ∧
      DigitsField (Term.mapLookup entries (.atom "digits")) ∧
      DigitsField (Term.mapLookup entries (.atom "cash_digits")) ∧
      IsoField (Term.mapLookup entries (.atom "iso_digits")) ∧
      IncrementField (Term.mapLookup entries (.atom "rounding")) ∧
      IncrementField (Term.mapLookup entries (.atom "cash_rounding")) := by
  cases c
  case map entries =>
    refine ⟨entries, rfl, ?_⟩
    simp [«currency_shaped?/1», Term.getMapKeys_map] at h
    generalize Term.mapLookup entries (.atom "__struct__") = S at h ⊢
    generalize Term.mapLookup entries (.atom "cash_digits") = CD at h ⊢
    generalize Term.mapLookup entries (.atom "cash_rounding") = CR at h ⊢
    generalize Term.mapLookup entries (.atom "digits") = D at h ⊢
    generalize Term.mapLookup entries (.atom "iso_digits") = I at h ⊢
    generalize Term.mapLookup entries (.atom "rounding") = R at h ⊢
    cases S <;> cases CD <;> cases CR <;> cases D <;> cases I <;> cases R <;> simp at h
    rename_i s cd cr d i r
    split at h
    · rename_i heq
      simp only [List.cons.injEq, and_true] at heq
      obtain ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩ := heq
      simp only [Lynx.Except.andAlso_eq_true] at h
      obtain ⟨⟨⟨⟨digits, cash⟩, iso⟩, rounding⟩, cashRounding⟩ := h
      obtain ⟨n1, rfl, l1, h1⟩ := digits_true _ digits
      obtain ⟨n2, rfl, l2, h2⟩ := digits_true _ cash
      refine ⟨rfl, ⟨n1, rfl, l1, h1⟩, ⟨n2, rfl, l2, h2⟩, ?_, ?_, ?_⟩
      · rcases iso_true _ iso with rfl | ⟨n, rfl, l, h⟩
        · exact Or.inl rfl
        · exact Or.inr ⟨n, rfl, l, h⟩
      · rcases increment_true _ rounding with rfl | ⟨n, rfl, l⟩
        · exact Or.inl rfl
        · exact Or.inr ⟨n, rfl, l⟩
      · rcases increment_true _ cashRounding with rfl | ⟨n, rfl, l⟩
        · exact Or.inl rfl
        · exact Or.inr ⟨n, rfl, l⟩
    · simp at h
  all_goals simp [«currency_shaped?/1», Term.getMapKeys] at h

/-- A valid `:currency_digits` choice. -/
def ChoiceValid (choice : Term) : Prop :=
  choice = .atom "iso" ∨ choice = .atom "accounting" ∨ choice = .atom "cash" ∨
    choice = .atom "nil" ∨ ∃ n, choice = .integer n ∧ 0 ≤ n ∧ n ≤ 6143

/-- On a shaped currency every valid choice gives digits. -/
theorem shaped_digits (entries : List (Term × Term)) (choice : Term)
    (struct : Term.mapLookup entries (.atom "__struct__") = some (.atom "Elixir.Localize.Currency"))
    (digits : DigitsField (Term.mapLookup entries (.atom "digits")))
    (cash : DigitsField (Term.mapLookup entries (.atom "cash_digits")))
    (iso : IsoField (Term.mapLookup entries (.atom "iso_digits")))
    (valid : ChoiceValid choice) :
    ∃ n, «currency_digits/2» (.map entries) choice = .ok (.tuple #[.atom "ok", .integer n]) := by
  obtain ⟨d, hd, _, _⟩ := digits
  obtain ⟨c, hc, _, _⟩ := cash
  rcases iso with hi | ⟨i, hi, _, _⟩ <;>
    rcases valid with rfl | rfl | rfl | rfl | ⟨n, rfl, _, _⟩ <;>
    simp [«currency_digits/2», Term.getMapKeys_map, «checked_digits/1», «chosen_digits/1», *]

/-- On a shaped currency every choice gives a positive increment. -/
theorem shaped_increment (entries : List (Term × Term)) (choice : Term)
    (struct : Term.mapLookup entries (.atom "__struct__") = some (.atom "Elixir.Localize.Currency"))
    (rounding : IncrementField (Term.mapLookup entries (.atom "rounding")))
    (cash : IncrementField (Term.mapLookup entries (.atom "cash_rounding"))) :
    ∃ n, 0 < n ∧
      «currency_increment/2» (.map entries) choice = .ok (.tuple #[.atom "ok", .integer n]) := by
  have field : ∀ l : Option Term, IncrementField l → ∀ t, l = some t →
      ∃ n, 0 < n ∧ «checked_increment/1» t = .ok (.tuple #[.atom "ok", .integer n]) := by
    intro l hl t ht
    rcases hl with hl | ⟨m, hl, low⟩ <;> rw [hl] at ht <;> cases ht
    · exact ⟨1, by omega, by simp [«checked_increment/1»]⟩
    · by_cases zero : m = 0
      · subst zero
        exact ⟨1, by omega, by simp [«checked_increment/1»]⟩
      · exact ⟨m, by omega, by simp [«checked_increment/1», zero, show 0 < m by omega]⟩
  have present : ∀ l : Option Term, IncrementField l → ∃ t, l = some t := by
    intro l hl
    rcases hl with hl | ⟨m, hl, _⟩
    · exact ⟨_, hl⟩
    · exact ⟨_, hl⟩
  by_cases cashChoice : choice = .atom "cash"
  · subst cashChoice
    obtain ⟨t, ht⟩ := present _ cash
    obtain ⟨n, positive, hn⟩ := field _ cash t ht
    exact ⟨n, positive, by simp [«currency_increment/2», Term.getMapKeys_map, struct, ht, hn]⟩
  · obtain ⟨t, ht⟩ := present _ rounding
    obtain ⟨n, positive, hn⟩ := field _ rounding t ht
    refine ⟨n, positive, ?_⟩
    unfold «currency_increment/2»
    split
    · exact absurd rfl cashChoice
    · simp [Term.getMapKeys_map, struct, ht, hn]

theorem choice_valid (t : Term) (h : «choice?/1» t = .ok (.atom "true")) : ChoiceValid t := by
  cases t <;> simp [«choice?/1»] at h
  case atom name =>
    simp only [ChoiceValid, Term.atom.injEq, reduceCtorEq, false_and, exists_false, or_false]
    refine Classical.byContradiction fun hn => ?_
    simp only [not_or] at hn
    exact hn.2.2.2 (h hn.1 hn.2.1 hn.2.2.1)
  all_goals simp_all [ChoiceValid]

theorem mode_valid (t : Term) (h : «mode?/1» t = .ok (.atom "true")) :
    t = .atom "down" ∨ t = .atom "half_up" ∨ t = .atom "half_even" ∨ t = .atom "ceiling" ∨
      t = .atom "floor" ∨ t = .atom "half_down" ∨ t = .atom "up" := by
  cases t <;> simp [«mode?/1»] at h
  rename_i name
  simp only [Term.atom.injEq]
  refine Classical.byContradiction fun hn => ?_
  simp only [not_or] at hn
  exact hn.2.2.2.2.2.2 (h hn.1 hn.2.1 hn.2.2.1 hn.2.2.2.1 hn.2.2.2.2.1 hn.2.2.2.2.2.1)

end Elixir.Money.RoundingLawsTest
