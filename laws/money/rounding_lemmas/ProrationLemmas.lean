module

public import Elixir.Money.RoundingLawsTest
public import RoundingLemmas
public import SplittingLemmas
public import SpreadingLemmas

@[expose] public section

/-!
Lemmas for the proration laws Z1 to Z5 of the group "rounding" of
`Money.RoundingLawsTest`, about `Money.Proration.credit/6` and `credit_days/6`.

With `N / D` the price over the rounding unit, exactly, and `r` of `p` days
remaining, the credit is `N * r / (D * p)` units, moved to the neighbour the
mode chooses.
-/

open Lynx
open Elixir.Money.Rounding

namespace Elixir.Money.RoundingLawsTest

/-- `elem(triple, 1)` is the triple's middle entry. -/
@[simp] theorem second_eval (a b c : Term) :
    Erlang.erlang.«element/2» (.integer 2) (.tuple ⟨[a, b, c]⟩) = .ok b := by
  rfl

/-- The sign `sign_of/1` gives. -/
def signOf (v : Int) : Int := if v < 0 then -1 else 1

theorem signOf_signed (v : Int) : signOf v = 1 ∨ signOf v = -1 := by
  unfold signOf
  split <;> simp

/-- The number of units nearest `N / D` that the mode chooses. -/
def unitsAt (mode : String) (s N D : Int) : Int := N / D + away mode s (N / D) (2 * (N % D)) D

theorem sign_of_eval (v : Int) :
    Elixir.Money.Proration.«sign_of/1» (.integer v) = .ok (.integer (signOf v)) := by
  by_cases negative : v < 0 <;>
    simp [Elixir.Money.Proration.«sign_of/1», signOf, negative]

theorem value_sign_eval (v : Int) :
    «value_sign/1» (.integer v) = .ok (.integer (signOf v)) := by
  by_cases negative : v < 0 <;> simp [«value_sign/1», signOf, negative]

theorem scaled_parts (c sh i p : Int) :
    (scaled c sh (i * p)).1 = (scaled c sh i).1 ∧
      (scaled c sh (i * p)).2 = (scaled c sh i).2 * p := by
  unfold scaled
  repeat' split
  all_goals simp only [Int.mul_assoc, Int.mul_comm, Int.mul_left_comm, and_self]

theorem exact_parts (c sh i p : Int) :
    (exact c sh (i * p)).1 = (exact c sh i).1 ∧
      (exact c sh (i * p)).2 = (exact c sh i).2 * p := by
  unfold exact
  split
  all_goals simp only [Int.mul_assoc, Int.mul_comm, Int.mul_left_comm, and_self]

/-- `round_quotient/5` gives the units the mode chooses for the exact quotient,
whatever its shortcut for tiny amounts. -/
theorem quotient_exact (mode : String) (s c e d i p : Int) (nonneg : 0 ≤ c) (positive : 0 < i)
    (parts : 1 ≤ p) :
    quotientCoef mode s c e d i p =
      unitsAt mode s (exact c (e + d) i).1 ((exact c (e + d) i).2 * p) * i := by
  have whole : 0 < i * p := Int.mul_pos positive (by omega)
  have rounded := rounded_exact mode s c e d (i * p) nonneg whole
  unfold roundedCoef at rounded
  obtain ⟨s1, s2⟩ := scaled_parts c (e + d) i p
  obtain ⟨e1, e2⟩ := exact_parts c (e + d) i p
  simp only [s1, s2, e1, e2] at rounded
  have units := Int.eq_of_mul_eq_mul_right (show i * p ≠ 0 by omega) rounded
  unfold quotientCoef unitsAt
  simp only [units]

/-- `credit/6` on a finite price and valid arguments. -/
theorem credit_eval (mode : String) (named : mode ∈ modes) (s c e r p d i : Int)
    (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c) (above : -6176 ≤ e) (bounded : e ≤ 6144)
    (days : 1 ≤ p) (digits : 0 ≤ d) (positive : 0 < i) :
    Elixir.Money.Proration.«credit/6» (decimalTerm s c e) (.integer r) (.integer p) (.integer d)
        (.integer i) (.atom mode) =
      .ok (.tuple #[.atom "ok", decimalTerm (signOf (s * c * r))
        (quotientCoef mode (signOf (s * c * r)) ((s * c * r).natAbs : Int) e d i p) (-d)]) := by
  have rounded := round_quotient_eval mode named (signOf (s * c * r)) ((s * c * r).natAbs : Int)
    e d i p (signOf_signed _) (by omega) bounded digits positive days
  have sign := sign_of_eval (s * c * r)
  simp only [decimalTerm] at rounded
  rcases signed with rfl | rfl <;>
    simp [Elixir.Money.Proration.«credit/6», decimalTerm, Term.getMapKeys, nonneg, above, bounded,
      Erlang.erlang.«abs/1»] at rounded sign ⊢ <;>
    simp [sign, rounded]

theorem quotient_nonneg (mode : String) (s c e d i p : Int) (nonneg : 0 ≤ c) (positive : 0 < i)
    (parts : 1 ≤ p) : 0 ≤ quotientCoef mode s c e d i p := by
  obtain ⟨numerator, unit⟩ := exact_bounds c (e + d) i nonneg positive
  have whole : 0 < (exact c (e + d) i).2 * p := Int.mul_pos unit (by omega)
  have quotient := Int.ediv_nonneg numerator (Int.le_of_lt whole)
  have moved := away_nonneg mode s _ (2 * ((exact c (e + d) i).1 % ((exact c (e + d) i).2 * p)))
    ((exact c (e + d) i).2 * p) quotient
  rw [quotient_exact mode s c e d i p nonneg positive parts]
  exact Int.mul_nonneg (by unfold unitsAt; omega) (Int.le_of_lt positive)

/-- Z1 over the integers: the quotient is the neighbour the mode chooses. -/
theorem prorated_eval (mode : String) (named : mode ∈ modes) (v e p d i : Int)
    (days : 1 ≤ p) (positive : 0 < i) :
    «prorated?/5» (.tuple #[.atom "ok", decimalTerm (signOf v)
        (quotientCoef mode (signOf v) (v.natAbs : Int) e d i p) (-d)])
      (.tuple #[.integer v, .integer e, .integer p]) (.integer d) (.integer i) (.atom mode) =
      .ok (.atom "true") := by
  have nonneg : (0 : Int) ≤ (v.natAbs : Int) := by omega
  have nonzero : i ≠ 0 := by omega
  have coef_nonneg := quotient_nonneg mode (signOf v) (v.natAbs : Int) e d i p nonneg positive days
  have shape := quotient_exact mode (signOf v) (v.natAbs : Int) e d i p nonneg positive days
  obtain ⟨numerator, unit⟩ := exact_bounds (v.natAbs : Int) (e + d) i nonneg positive
  have fraction := exact_fraction_eval (v.natAbs : Int) (e + d) i
  generalize (exact (v.natAbs : Int) (e + d) i).1 = N at *
  generalize (exact (v.natAbs : Int) (e + d) i).2 = D at *
  have denominator : 0 < D * p := Int.mul_pos unit (by omega)
  have split : N / (D * p) * (D * p) + N % (D * p) = N := by
    rw [Int.mul_comm]
    exact Int.mul_ediv_add_emod _ _
  have choose := chosen_eval mode named (signOf v) (signOf_signed v) (N / (D * p)) (N % (D * p))
    (D * p) (Int.ediv_nonneg numerator (Int.le_of_lt denominator))
    (Int.emod_nonneg _ (by omega)) (Int.emod_lt_of_pos _ denominator)
  rw [split] at choose
  change «chosen?/5» _ _ (.integer (unitsAt mode (signOf v) N (D * p))) _ _ = _ at choose
  generalize quotientCoef mode (signOf v) (v.natAbs : Int) e d i p = q at *
  have divided := Erlang.erlang.«div/2_nonneg» q i coef_nonneg nonzero
  have remaindered := Erlang.erlang.«rem/2_nonneg» q i coef_nonneg nonzero
  rw [shape, Int.mul_ediv_cancel _ nonzero, ← shape] at divided
  rw [shape, Int.mul_emod_left, ← shape] at remaindered
  have sign := value_sign_eval v
  simp [«prorated?/5», decimalTerm, Term.getMapKeys, coef_nonneg, fraction, sign, divided,
    remaindered, choose, Erlang.erlang.«abs/1»]

/-- Units of a price scaled by the days in the interval are the units of the price. -/
theorem units_scaled (mode : String) (s N D p : Int) (hp : 0 < p) :
    unitsAt mode s (p * N) (p * D) = unitsAt mode s N D := by
  unfold unitsAt
  rw [Int.mul_ediv_mul_of_pos _ _ hp, Int.mul_emod_mul_of_pos _ _ hp, Int.mul_left_comm 2 p,
    away_scale _ _ _ _ _ _ hp]

theorem exact_scaled (c r sh i : Int) :
    (exact (c * r) sh i).1 = (exact c sh i).1 * r ∧ (exact (c * r) sh i).2 = (exact c sh i).2 := by
  unfold exact
  split
  · exact ⟨by simp only [Int.mul_assoc, Int.mul_comm, Int.mul_left_comm], rfl⟩
  · exact ⟨rfl, rfl⟩

/-- Z2 over the coefficients: the credit for `r` of `p` days is at most the rounded price. -/
theorem credit_at_most (mode : String) (named : mode ∈ modes) (c e r p d i : Int)
    (nonneg : 0 ≤ c) (left : 0 ≤ r) (within : r ≤ p) (days : 1 ≤ p) (positive : 0 < i) :
    quotientCoef mode 1 (c * r) e d i p ≤ roundedCoef mode 1 c e d i := by
  rw [quotient_exact mode 1 _ e d i p (Int.mul_nonneg nonneg left) positive days,
    rounded_exact mode 1 c e d i nonneg positive]
  obtain ⟨n1, d1⟩ := exact_scaled c r (e + d) i
  obtain ⟨numerator, denominator⟩ := exact_bounds c (e + d) i nonneg positive
  rw [n1, d1]
  have same := units_scaled mode 1 (exact c (e + d) i).1 (exact c (e + d) i).2 p (by omega)
  have order : (exact c (e + d) i).1 * r ≤ p * (exact c (e + d) i).1 := by
    rw [Int.mul_comm p]
    exact Int.mul_le_mul_of_nonneg_left within numerator
  have whole : 0 < p * (exact c (e + d) i).2 := Int.mul_pos (by omega) denominator
  have monotone := signed_monotone mode named 1 1 ((exact c (e + d) i).1 * r)
    (p * (exact c (e + d) i).1) (p * (exact c (e + d) i).2) (Or.inl rfl) (Or.inl rfl)
    (Int.mul_nonneg numerator left) (Int.mul_nonneg (by omega) numerator) whole (by omega)
  rw [Int.one_mul, Int.one_mul] at monotone
  change unitsAt mode 1 _ _ ≤ unitsAt mode 1 _ _ at monotone
  rw [same, Int.mul_comm p] at monotone
  exact Int.mul_le_mul_of_nonneg_right monotone (Int.le_of_lt positive)

/-- Z3 over the integers: a ratio that is a whole number rounds to it. -/
theorem ratio_whole (mode : String) (k r : Int) (nonzero : k ≠ 0) : ratio mode (r * k) k = r := by
  have size : ((r * k).natAbs : Int) = (r.natAbs : Int) * (k.natAbs : Int) := by
    rw [Int.natAbs_mul]; rfl
  have positive : (k.natAbs : Int) ≠ 0 := by omega
  have square : 0 < k * k := by
    rcases Int.lt_or_gt_of_ne nonzero with h | h
    · exact Int.mul_pos_of_neg_of_neg h h
    · exact Int.mul_pos h h
  have signs : r * k * k < 0 ↔ r < 0 := by
    rw [Int.mul_assoc]
    constructor
    · intro h
      by_cases neg : r < 0
      · exact neg
      · have := Int.mul_nonneg (show 0 ≤ r by omega) (Int.le_of_lt square)
        omega
    · intro h
      exact Int.mul_neg_of_neg_of_pos h square
  unfold ratio
  simp only [size, Int.mul_ediv_cancel _ positive, Int.mul_emod_left, signs]
  by_cases neg : r < 0 <;> simp [neg, away] <;> omega

/-- The power of ten `scale/2` gives. -/
def powerOver (a b : Int) : Int := 10 ^ (a - min a b).toNat

theorem power_over_eval (a b : Int) :
    Elixir.Money.Proration.«scale/2» (.integer a) (.integer b) = .ok (.integer (powerOver a b)) := by
  by_cases above : b < a
  · have power := pow_ten (a - b) (by omega)
    have least : min a b = b := by omega
    simp [Elixir.Money.Proration.«scale/2», above, powerOver, least, power]
  · have least : min a b = a := by omega
    simp [Elixir.Money.Proration.«scale/2», above, powerOver, least]

theorem powerOver_positive (a b : Int) : 0 < powerOver a b := Int.pow_pos (by omega)

theorem powerOver_self (a : Int) : powerOver a a = 1 := by simp [powerOver]

theorem ratio_zero (mode : String) (k : Int) : ratio mode 0 k = 0 := by
  simp [ratio, away]

/-- `days_funded/3` for a cost that is not zero. -/
theorem days_funded_eval (mode : String) (named : mode ∈ modes) (v k : Int) (nonzero : k ≠ 0) :
    Elixir.Money.Proration.«days_funded/3» (.integer v) (.integer k) (.atom mode) =
      .ok (.tuple #[.atom "ok", .integer (ratio mode v k)]) := by
  have rounded := round_ratio_eval mode named v k nonzero
  by_cases zero : v = 0
  · subst zero
    simp [Elixir.Money.Proration.«days_funded/3», ratio_zero]
  · simp [Elixir.Money.Proration.«days_funded/3», zero, nonzero, rounded]

/-- `credit_days/6` on valid arguments is `days_funded/3` of the value and the cost. -/
theorem credit_days_eval (mode : String) (named : mode ∈ modes) (s c e r p s' c' e' p' : Int)
    (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c) (above : -6176 ≤ e) (bounded : e ≤ 6144)
    (signed' : s' = 1 ∨ s' = -1) (nonneg' : 0 ≤ c') (above' : -6176 ≤ e') (bounded' : e' ≤ 6144)
    (days : 1 ≤ p) (days' : 1 ≤ p') :
    Elixir.Money.Proration.«credit_days/6» (decimalTerm s c e) (.integer r) (.integer p)
        (decimalTerm s' c' e') (.integer p') (.atom mode) =
      Elixir.Money.Proration.«days_funded/3» (.integer (s * c * r * p' * powerOver e e'))
        (.integer (s' * c' * p * powerOver e' e)) (.atom mode) := by
  have positive : 0 < p := by omega
  have positive' : 0 < p' := by omega
  simp only [modes, List.mem_cons, List.not_mem_nil, or_false] at named
  rcases signed with rfl | rfl <;> rcases signed' with rfl | rfl <;>
    rcases named with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
    simp [Elixir.Money.Proration.«credit_days/6», decimalTerm, Term.getMapKeys, nonneg, above,
      bounded, nonneg', above', bounded', positive, positive', power_over_eval]

/-- Z5 over the integers: the ratio is the neighbour the mode chooses. -/
theorem funds_eval (mode : String) (named : mode ∈ modes) (v k : Int) (nonzero : k ≠ 0) :
    «funds?/4» (.tuple #[.atom "ok", .integer (ratio mode v k)]) (.integer v) (.integer k)
      (.atom mode) = .ok (.atom "true") := by
  have denominator : (0 : Int) < (k.natAbs : Int) := by omega
  have numerator : (0 : Int) ≤ (v.natAbs : Int) := by omega
  have quotient := Int.ediv_nonneg numerator (Int.le_of_lt denominator)
  have split : (v.natAbs : Int) / (k.natAbs : Int) * (k.natAbs : Int) +
      (v.natAbs : Int) % (k.natAbs : Int) = (v.natAbs : Int) := by
    rw [Int.mul_comm]
    exact Int.mul_ediv_add_emod _ _
  have choose := chosen_eval mode named (signOf (v * k)) (signOf_signed _)
    ((v.natAbs : Int) / (k.natAbs : Int)) ((v.natAbs : Int) % (k.natAbs : Int)) (k.natAbs : Int)
    quotient (Int.emod_nonneg _ (by omega)) (Int.emod_lt_of_pos _ denominator)
  rw [split] at choose
  have moved := away_nonneg mode (signOf (v * k)) ((v.natAbs : Int) / (k.natAbs : Int))
    (2 * ((v.natAbs : Int) % (k.natAbs : Int))) (k.natAbs : Int) quotient
  have shape : ratio mode v k = signOf (v * k) * ((v.natAbs : Int) / (k.natAbs : Int) +
      away mode (signOf (v * k)) ((v.natAbs : Int) / (k.natAbs : Int))
        (2 * ((v.natAbs : Int) % (k.natAbs : Int))) (k.natAbs : Int)) := rfl
  have units : 0 ≤ (v.natAbs : Int) / (k.natAbs : Int) +
      away mode (signOf (v * k)) ((v.natAbs : Int) / (k.natAbs : Int))
        (2 * ((v.natAbs : Int) % (k.natAbs : Int))) (k.natAbs : Int) := by omega
  generalize (v.natAbs : Int) / (k.natAbs : Int) +
      away mode (signOf (v * k)) ((v.natAbs : Int) / (k.natAbs : Int))
        (2 * ((v.natAbs : Int) % (k.natAbs : Int))) (k.natAbs : Int) = u at choose shape units
  have size : ((ratio mode v k).natAbs : Int) = u := by
    rw [shape]
    rcases signOf_signed (v * k) with h | h <;> rw [h] <;> omega
  have sign := value_sign_eval (v * k)
  generalize ratio mode v k = days at size shape ⊢
  simp [«funds?/4», Erlang.erlang.«abs/1», sign, size, choose, ← shape]

/-! Z4: the guards refuse every argument outside its range. Each lemma gives
the value of one run of guard conditions, whatever follows it. -/

theorem price_guard (s c e : Term) (rest : Except Exception Term) :
    (∃ s' c' e' : Int, s = .integer s' ∧ c = .integer c' ∧ e = .integer e' ∧
        (s' = 1 ∨ s' = -1) ∧ 0 ≤ c' ∧ -6176 ≤ e' ∧ e' ≤ 6144) ∨
      Lynx.Except.andAlso (Except.ok (Term.isMember s [.integer 1, .integer (-1)]))
        (Lynx.Except.andAlso (Erlang.erlang.«is_integer/1» c)
          (Lynx.Except.andAlso (Erlang.erlang.«>=/2» c (.integer 0))
            (Lynx.Except.andAlso (Erlang.erlang.«is_integer/1» e)
              (Lynx.Except.andAlso (Erlang.erlang.«>=/2» e (.integer (-6176)))
                (Lynx.Except.andAlso (Erlang.erlang.«=</2» e (.integer 6144)) rest))))) =
        .ok (.atom "false") := by
  by_cases signed : s = .integer 1 ∨ s = .integer (-1)
  · by_cases hc : ∃ c' : Int, c = .integer c' ∧ 0 ≤ c'
    · obtain ⟨c', rfl, nonneg⟩ := hc
      by_cases he : ∃ e' : Int, e = .integer e' ∧ -6176 ≤ e' ∧ e' ≤ 6144
      · obtain ⟨e', rfl, above, bounded⟩ := he
        left
        rcases signed with rfl | rfl
        · exact ⟨1, c', e', rfl, rfl, rfl, by simp, nonneg, above, bounded⟩
        · exact ⟨-1, c', e', rfl, rfl, rfl, by simp, nonneg, above, bounded⟩
      · right
        cases e <;> rcases signed with rfl | rfl <;> simp [nonneg] at he ⊢ <;>
          (rename_i e'; by_cases above : -6176 ≤ e' <;> simp_all <;> intros <;> omega)
    · right
      cases c <;> rcases signed with rfl | rfl <;> simp at hc ⊢ <;>
        (rename_i c'; have low : ¬ 0 ≤ c' := by omega
         simp [low])
  · right
    simp only [not_or] at signed
    simp [signed.1, signed.2]

theorem days_guard (p : Term) :
    (∃ p' : Int, p = .integer p' ∧ 1 ≤ p') ∨
      ∀ rest, Lynx.Except.andAlso (Erlang.erlang.«is_integer/1» p)
        (Lynx.Except.andAlso (Erlang.erlang.«>/2» p (.integer 0)) rest) = .ok (.atom "false") := by
  by_cases hp : ∃ p' : Int, p = .integer p' ∧ 1 ≤ p'
  · exact Or.inl hp
  · right
    intro rest
    cases p <;> simp at hp ⊢
    rename_i p'
    have low : ¬ 0 < p' := by omega
    simp [low]

theorem digits_guard (d : Term) :
    (∃ d' : Int, d = .integer d' ∧ 0 ≤ d') ∨
      ∀ rest, Lynx.Except.andAlso (Erlang.erlang.«is_integer/1» d)
        (Lynx.Except.andAlso (Erlang.erlang.«>=/2» d (.integer 0)) rest) =
          .ok (.atom "false") := by
  by_cases hd : ∃ d' : Int, d = .integer d' ∧ 0 ≤ d'
  · exact Or.inl hd
  · right
    intro rest
    cases d <;> simp at hd ⊢
    rename_i d'
    have low : ¬ 0 ≤ d' := by omega
    simp [low]

theorem integer_guard (r : Term) :
    (∃ r' : Int, r = .integer r') ∨ Erlang.erlang.«is_integer/1» r = .ok (.atom "false") := by
  cases r <;> simp [Erlang.erlang.«is_integer/1», Term.false]

theorem mode_guard (m : Term) :
    (∃ m' : String, m = .atom m' ∧ m' ∈ modes) ∨
      Term.isMember m [.atom "down", .atom "half_up", .atom "half_even", .atom "ceiling",
        .atom "floor", .atom "half_down", .atom "up"] = .atom "false" := by
  by_cases named : ∃ m' : String, m = .atom m' ∧ m' ∈ modes
  · exact Or.inl named
  · right
    cases m <;> simp [modes] at named ⊢
    simp [named]

/-- The keys of a finite price with an exponent in range. -/
def priced (x : Term) : Prop :=
  ∃ s c e : Int, Term.getMapKeys [.atom "__struct__", .atom "coef", .atom "exp", .atom "sign"] x =
      [.atom "Elixir.Decimal", .integer c, .integer e, .integer s] ∧
    (s = 1 ∨ s = -1) ∧ 0 ≤ c ∧ -6176 ≤ e ∧ e ≤ 6144

theorem priced_eval {x : Term} (h : priced x) : «price?/1» x = .ok (.atom "true") := by
  obtain ⟨s, c, e, keys, signed, nonneg, above, bounded⟩ := h
  rcases signed with rfl | rfl <;>
    simp [«price?/1», keys, «operand?/1», nonneg, above, bounded]

theorem mode_eval {m : String} (named : m ∈ modes) : «mode?/1» (.atom m) = .ok (.atom "true") := by
  simp only [modes, List.mem_cons, List.not_mem_nil, or_false] at named
  rcases named with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp [«mode?/1»]

/-- `round_quotient/5` on a finite amount refuses every other invalid argument. -/
theorem round_quotient_guarded (s c e : Int) (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c)
    (bounded : e ≤ 6144) (p d i m : Term) :
    (∃ (p' d' i' : Int) (m' : String), p = .integer p' ∧ d = .integer d' ∧ i = .integer i' ∧
        m = .atom m' ∧ 1 ≤ p' ∧ 0 ≤ d' ∧ 0 < i' ∧ m' ∈ modes) ∨
      «round_quotient/5» (decimalTerm s c e) p d i m =
        .ok (.tuple #[.atom "error", .atom "invalid_arguments"]) := by
  have small : ¬ 6144 < e := by omega
  have strict : Erlang.erlang.«=:=/2» (.atom "false") (.atom "true") = .ok (.atom "false") := by rfl
  by_cases hp : ∃ p' : Int, p = .integer p' ∧ 1 ≤ p'
  · obtain ⟨p', rfl, days⟩ := hp
    have low : ¬ p' < 1 := by omega
    rcases digits_guard d with ⟨d', rfl, digits⟩ | refused
    · rcases days_guard i with ⟨i', rfl, positive⟩ | refused
      · rcases mode_guard m with ⟨m', rfl, named⟩ | refused
        · exact Or.inl ⟨p', d', i', m', rfl, rfl, rfl, rfl, days, digits, by omega, named⟩
        · right
          have above : 0 < i' := by omega
          rcases signed with rfl | rfl <;>
            simp [«round_quotient/5», decimalTerm, Term.getMapKeys, small, nonneg, low, digits,
              above, refused, strict, Erlang.erlang.«not/1»]
      · right
        rcases signed with rfl | rfl <;>
          simp [«round_quotient/5», decimalTerm, Term.getMapKeys, small, nonneg, low, digits,
            refused, strict, Erlang.erlang.«not/1»]
    · right
      rcases signed with rfl | rfl <;>
        simp [«round_quotient/5», decimalTerm, Term.getMapKeys, small, nonneg, low, refused, strict,
          Erlang.erlang.«not/1»]
  · right
    cases p <;> simp at hp <;>
      simp [«round_quotient/5», decimalTerm, Term.getMapKeys, small, Erlang.erlang.«not/1»]
    rename_i p'
    have less : p' < 1 := by omega
    simp [less]

/-- `credit/6` refuses every argument outside its range, whatever terms it is given. -/
theorem credit_guarded (x r p d i m : Term) :
    (priced x ∧ ∃ (r' p' d' i' : Int) (m' : String), r = .integer r' ∧ p = .integer p' ∧
        d = .integer d' ∧ i = .integer i' ∧ m = .atom m' ∧ 1 ≤ p' ∧ 0 ≤ d' ∧ 0 < i' ∧
        m' ∈ modes) ∨
      Elixir.Money.Proration.«credit/6» x r p d i m =
        .ok (.tuple #[.atom "error", .atom "invalid_arguments"]) := by
  have strict : Erlang.erlang.«=:=/2» (.atom "false") (.atom "true") = .ok (.atom "false") := by rfl
  unfold Elixir.Money.Proration.«credit/6» priced
  simp only
  split
  · rename_i c e s keys
    rcases price_guard s c e (Erlang.erlang.«is_integer/1» r) with
      ⟨s', c', e', rfl, rfl, rfl, signed, nonneg, above, bounded⟩ | refused
    · rcases integer_guard r with ⟨r', rfl⟩ | refused
      · have rounded := round_quotient_guarded (signOf (s' * c' * r'))
          ((s' * c' * r').natAbs : Int) e' (signOf_signed _) (by omega) bounded p d i m
        rcases rounded with ⟨p', d', i', m', rfl, rfl, rfl, rfl, days, digits, positive, named⟩ |
          refused
        · exact Or.inl ⟨⟨s', c', e', keys, signed, nonneg, above, bounded⟩, r', p', d', i', m', rfl,
            rfl, rfl, rfl, rfl, days, digits, positive, named⟩
        · right
          have sign := sign_of_eval (s' * c' * r')
          simp only [decimalTerm] at refused
          rcases signed with rfl | rfl <;>
            simp [nonneg, above, bounded, Erlang.erlang.«abs/1»] at refused sign ⊢ <;>
            simp [sign, refused]
      · right
        rcases signed with rfl | rfl <;> simp [nonneg, above, bounded, refused, strict]
    · right
      rw [refused]
      simp [strict]
  · right
    rfl

/-- `credit_days/6` refuses every argument outside its range, whatever terms it is given. -/
theorem credit_days_guarded (x r p y n m : Term) :
    (priced x ∧ priced y ∧ ∃ (r' p' n' : Int) (m' : String), r = .integer r' ∧ p = .integer p' ∧
        n = .integer n' ∧ m = .atom m' ∧ 1 ≤ p' ∧ 1 ≤ n' ∧ m' ∈ modes) ∨
      Elixir.Money.Proration.«credit_days/6» x r p y n m =
        .ok (.tuple #[.atom "error", .atom "invalid_arguments"]) := by
  have strict : Erlang.erlang.«=:=/2» (.atom "false") (.atom "true") = .ok (.atom "false") := by rfl
  unfold Elixir.Money.Proration.«credit_days/6» priced
  simp only
  split
  · rename_i c e s keys
    split
    · rename_i c2 e2 s2 keys2
      rcases price_guard s c e _ with
        ⟨s', c', e', rfl, rfl, rfl, signed, nonneg, above, bounded⟩ | refused
      rotate_left
      · right
        rw [refused]
        simp [strict]
      rcases price_guard s2 c2 e2 _ with
        ⟨s2', c2', e2', rfl, rfl, rfl, signed2, nonneg2, above2, bounded2⟩ | refused
      rotate_left
      · right
        rw [refused]
        rcases signed with rfl | rfl <;> simp [nonneg, above, bounded, strict]
      rcases integer_guard r with ⟨r', rfl⟩ | refused
      rotate_left
      · right
        rcases signed with rfl | rfl <;> rcases signed2 with rfl | rfl <;>
          simp [nonneg, above, bounded, nonneg2, above2, bounded2, refused, strict]
      rcases days_guard p with ⟨p', rfl, days⟩ | refused
      rotate_left
      · right
        rcases signed with rfl | rfl <;> rcases signed2 with rfl | rfl <;>
          simp [nonneg, above, bounded, nonneg2, above2, bounded2, refused, strict]
      have positive : 0 < p' := by omega
      rcases days_guard n with ⟨n', rfl, days'⟩ | refused
      rotate_left
      · right
        rcases signed with rfl | rfl <;> rcases signed2 with rfl | rfl <;>
          simp [nonneg, above, bounded, nonneg2, above2, bounded2, positive, refused, strict]
      have positive' : 0 < n' := by omega
      rcases mode_guard m with ⟨m', rfl, named⟩ | refused
      · exact Or.inl ⟨⟨s', c', e', keys, signed, nonneg, above, bounded⟩,
          ⟨s2', c2', e2', keys2, signed2, nonneg2, above2, bounded2⟩, r', p', n', m', rfl, rfl, rfl,
          rfl, days, days', named⟩
      · right
        rw [refused]
        rcases signed with rfl | rfl <;> rcases signed2 with rfl | rfl <;>
          simp [nonneg, above, bounded, nonneg2, above2, bounded2, positive, positive', strict]
    · right
      rfl
  · right
    rfl

end Elixir.Money.RoundingLawsTest
