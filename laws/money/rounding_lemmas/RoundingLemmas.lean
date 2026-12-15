module

public import Elixir.Money.RoundingLawsTest

@[expose] public section

/-!
Lemmas for the group "rounding" of `Money.RoundingLawsTest`.

`integer_pow_any` shows `Integer.pow/2` raises an integer to a
non-negative power (as Localize's `power_lemmas`), and
`below_power_of_ten_eval` that `below_power_of_ten?/2` compares a
coefficient with a power of ten.
-/

open Lynx
open Elixir.Money.Rounding

namespace Elixir.Money.RoundingLawsTest

/-- Squaring the base doubles the exponent. -/
theorem sq_pow (b : Int) (n : Nat) : (b * b) ^ n = b ^ (2 * n) := by
  induction n with
  | zero => simp
  | succ n ih =>
    rw [Int.pow_succ, ih, show 2 * (n + 1) = 2 * n + 1 + 1 by omega, Int.pow_succ, Int.pow_succ,
      Int.mul_assoc]

/-- `Kernel.integer_pow/3` multiplies the accumulator by the base raised to the exponent,
squaring the base and halving the exponent at each step. -/
theorem integer_pow_eval (e : Nat) : ∀ b a : Int,
    Elixir.Kernel.«integer_pow/3» (.integer b) (.integer a) (.integer e) =
      .ok (.integer (if e = 0 then 1 else a * b ^ e)) := by
  induction e using Nat.strongRecOn with
  | _ e ih =>
    intro b a
    rw [Elixir.Kernel.«integer_pow/3».eq_def]
    rcases Nat.lt_or_ge e 2 with small | big
    · rcases (by omega : e = 0 ∨ e = 1) with rfl | rfl
      · simp
      · simp only [Erlang.erlang.«*/2», Int.pow_one, Int.mul_comm]; simp
    · generalize hn : (e : Int) = n
      split
      · rename_i heq; simp at heq; omega
      · rename_i heq; simp at heq; omega
      · have ih2 := ih (e / 2) (by omega)
        have hhalf : (e : Int) >>> 1 = ((e / 2 : Nat) : Int) := by
          rw [Int.shiftRight_eq_div_pow]; omega
        subst hn
        have band_eval : Erlang.erlang.«band/2» (.integer (e : Int)) (.integer 1) =
            .ok (.integer ((e % 2 : Nat) : Int)) := by
          simp [Erlang.erlang.«band/2», Nat.and_one_is_mod]
        have bsr_eval : Erlang.erlang.«bsr/2» (.integer (e : Int)) (.integer 1) =
            .ok (.integer ((e / 2 : Nat) : Int)) := by
          simp only [Erlang.erlang.«bsr/2»]; rw [hhalf]
        have ih3 : ∀ b a : Int, Elixir.Kernel.«integer_pow/3» (.integer b) (.integer a)
            (.integer ((e : Int) / 2)) = .ok (.integer (a * b ^ (e / 2))) := by
          intro b a
          have := ih2 b a
          have nz : ¬ e / 2 = 0 := by omega
          simp only [nz, ↓reduceIte] at this
          simpa using this
        have ne : e ≠ 0 := by omega
        rcases Nat.mod_two_eq_zero_or_one e with ev | od
        · have hm : (e : Int) % 2 = 0 := by omega
          simp [band_eval, bsr_eval, Erlang.erlang.«==/2», hm, ih3, ne, sq_pow]
          congr 2; omega
        · have hm : ¬ (e : Int) % 2 = 0 := by omega
          simp [band_eval, bsr_eval, Erlang.erlang.«==/2», hm, ih3, ne, sq_pow]
          rw [Int.mul_assoc, ← Int.pow_succ', show 2 * (e / 2) + 1 = e by omega]

/-- `Integer.pow/2` raises any integer to a non-negative power. -/
theorem integer_pow_any (b : Int) (k : Nat) :
    Elixir.Integer.«pow/2» (.integer b) (.integer k) = .ok (.integer (b ^ k)) := by
  have hpow := integer_pow_eval k b 1
  by_cases nz : k = 0
  · subst nz
    simp at hpow
    simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«</2», hpow]
  · simp only [nz, ↓reduceIte, Int.one_mul] at hpow
    have hge : compare (k : Int) 0 = .gt := Int.compare_eq_gt.mpr (by omega)
    simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«</2», hge, hpow]

/-- A boolean term. -/
def bool (b : Bool) : Term := if b then .atom "true" else .atom "false"

/-- `below_power_of_ten?/2` is whether the coefficient is below ten to the power. -/
theorem below_power_of_ten_eval (p : Nat) : ∀ c : Int, 0 ≤ c →
    «below_power_of_ten?/2» (.integer c) (.integer p) = .ok (bool (decide (c < 10 ^ p))) := by
  induction p with
  | zero =>
    intro c nonneg
    rw [«below_power_of_ten?/2».eq_def]
    split
    · rename_i heq; simp at heq; subst heq; simp [bool]
    · rename_i _ hne
      have c0 : c ≠ 0 := fun z => hne (by rw [z])
      simp [bool]; omega
    · rename_i _ zero; exact absurd (by simp) zero
  | succ p ih =>
    intro c nonneg
    rw [«below_power_of_ten?/2».eq_def]
    split
    · rename_i heq; simp at heq; subst heq
      have positive : (0 : Int) < 10 ^ (p + 1) := Int.pow_pos (by omega)
      simp [bool, positive]
    · rename_i heq _; simp at heq; omega
    · rename_i hne _
      have c0 : c ≠ 0 := fun z => hne (by rw [z])
      have divided : Erlang.erlang.«div/2» (.integer c) (.integer 10) = .ok (.integer (c / 10)) :=
        Erlang.erlang.«div/2_nonneg» c 10 nonneg (by omega)
      have lowered : Erlang.erlang.«-/2» (.integer ((p + 1 : Nat) : Int)) (.integer 1) =
          .ok (.integer (p : Int)) := by
        simp
      have step := ih (c / 10) (Int.ediv_nonneg nonneg (by omega))
      simp only [divided, lowered, bind, Except.bind, step]
      congr 2
      exact decide_eq_decide.mpr (by rw [Int.ediv_lt_iff_lt_mul (by omega), Int.pow_succ])

/-- The numerator and denominator `scaled_fraction/3` gives for a coefficient,
a shift and an increment: the amount over the increment. -/
def scaled (c sh i : Int) : Int × Int :=
  if 0 ≤ sh then (c * 10 ^ sh.toNat, i)
  else if 2 < -sh ∧ c < 10 ^ (-sh - 2).toNat then (min c 1, 100 * i)
  else (c, i * 10 ^ (-sh).toNat)

/-- `Integer.pow/2` at a successor power, in the cast form simp leaves. -/
theorem integer_pow_succ (b : Int) (k : Nat) :
    Elixir.Integer.«pow/2» (.integer b) (.integer ((k : Int) + 1)) = .ok (.integer (b ^ (k + 1))) := by
  have := integer_pow_any b (k + 1)
  simpa using this

/-- `scaled_fraction/3` with a non-negative shift. -/
theorem scaled_fraction_up (c i : Int) (k : Nat) :
    «scaled_fraction/3» (.integer c) (.integer k) (.integer i) =
      .ok (.tuple #[.integer (c * 10 ^ k), .integer i]) := by
  have ge : (compare (k : Int) 0).isGE = true := by
    by_cases zero : (k : Int) = 0
    · rw [Int.compare_eq_eq.mpr zero]; rfl
    · rw [Int.compare_eq_gt.mpr (by omega)]; rfl
  simp [«scaled_fraction/3», Erlang.erlang.«>=/2», integer_pow_any, ge]

/-- `scaled_fraction/3` with a negative shift. -/
theorem scaled_fraction_down (c i : Int) (k : Nat) (nonneg : 0 ≤ c) :
    «scaled_fraction/3» (.integer c) (.integer (-((k : Int) + 1))) (.integer i) =
      .ok (.tuple #[.integer (scaled c (-((k : Int) + 1)) i).1,
        .integer (scaled c (-((k : Int) + 1)) i).2]) := by
  have lt : compare (-((k : Int) + 1)) 0 = .lt := Int.compare_eq_lt.mpr (by omega)
  have negative : ¬ (0 : Int) ≤ -((k : Int) + 1) := by omega
  have nonpos : ¬ (k : Int) + 1 ≤ 0 := by omega
  by_cases far : 2 < k + 1
  · obtain ⟨j, hj⟩ : ∃ j, k + 1 = j + 2 := ⟨k - 1, by omega⟩
    have lowered : (k : Int) + 1 - 2 = (j : Int) := by omega
    have below := below_power_of_ten_eval j c nonneg
    have far' : (2 : Int) < (k : Int) + 1 := by omega
    have toNat : ((k : Int) + 1 - 2).toNat = j := by omega
    by_cases small : c < 10 ^ j
    · have shape : scaled c (-((k : Int) + 1)) i = (min c 1, 100 * i) := by
        simp [scaled, nonpos, toNat, small, far']
      rw [shape]
      simp [«scaled_fraction/3», Erlang.erlang.«>=/2», lt, lowered, below, small, bool, far']
      done
    · have shape : scaled c (-((k : Int) + 1)) i = (c, i * 10 ^ (k + 1)) := by
        simp [scaled, nonpos, toNat, small, far']
      rw [shape]
      simp [«scaled_fraction/3», Erlang.erlang.«>=/2», lt, lowered, below, small, bool, far',
        integer_pow_succ]
      done
  · have near : ¬ (2 : Int) < (k : Int) + 1 := by omega
    have shape : scaled c (-((k : Int) + 1)) i = (c, i * 10 ^ (k + 1)) := by
      simp [scaled, nonpos, near]
    rw [shape]
    simp [«scaled_fraction/3», Erlang.erlang.«>=/2», lt, near, integer_pow_succ]
    done

/-- `scaled_fraction/3` is the amount over the increment, for every shift. -/
theorem scaled_fraction_eval (c sh i : Int) (nonneg : 0 ≤ c) :
    «scaled_fraction/3» (.integer c) (.integer sh) (.integer i) =
      .ok (.tuple #[.integer (scaled c sh i).1, .integer (scaled c sh i).2]) := by
  by_cases up : 0 ≤ sh
  · obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le up
    simp [scaled_fraction_up, scaled]
  · obtain ⟨k, hk⟩ : ∃ k : Nat, sh = -((k : Int) + 1) := ⟨(-sh - 1).toNat, by omega⟩
    subst hk
    exact scaled_fraction_down c i k nonneg

/-- The numerator is non-negative and the denominator positive. -/
theorem scaled_bounds (c sh i : Int) (nonneg : 0 ≤ c) (positive : 0 < i) :
    0 ≤ (scaled c sh i).1 ∧ 0 < (scaled c sh i).2 := by
  have ten : ∀ n : Nat, (0 : Int) < 10 ^ n := fun n => Int.pow_pos (by omega)
  unfold scaled
  split
  · exact ⟨Int.mul_nonneg nonneg (Int.le_of_lt (ten _)), positive⟩
  · split
    · constructor <;> simp <;> omega
    · exact ⟨nonneg, Int.mul_pos positive (ten _)⟩

/-- The rounding modes, by name. -/
def modes : List String := ["down", "half_up", "half_even", "ceiling", "floor", "half_down", "up"]

/-- Whether `increments_away/5` moves the quotient one increment away from zero,
given the sign, the quotient, twice the remainder and the denominator. -/
def away (mode : String) (s q t d : Int) : Int :=
  if t = 0 then 0
  else if mode = "down" then 0
  else if mode = "up" then 1
  else if mode = "ceiling" then (if s = 1 then 1 else 0)
  else if mode = "floor" then (if s = -1 then 1 else 0)
  else if d < t then 1
  else if t < d then 0
  else if mode = "half_up" then 1
  else if mode = "half_down" then 0
  else q.tmod 2

theorem increments_away_eval (mode : String) (named : mode ∈ modes) (s q t d : Int) :
    «increments_away/5» (.atom mode) (.integer s) (.integer q) (.integer t) (.integer d) =
      .ok (.integer (away mode s q t d)) := by
  simp only [modes, List.mem_cons, List.not_mem_nil, or_false] at named
  by_cases zero : t = 0
  · subst zero
    rcases named with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
      simp [«increments_away/5», away]
  · rcases named with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
      simp [«increments_away/5», away, zero] <;>
      by_cases above : d < t <;> by_cases below : t < d <;> by_cases plus : s = 1 <;>
      by_cases minus : s = -1 <;> simp [above, below, plus, minus, «tie_away/2»]

/-- A decimal struct, with its keys in the order the laws build it. -/
def decimalTerm (s c e : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s),
    (.atom "coef", .integer c), (.atom "exp", .integer e)]

theorem decimal_keys_coef (s c e : Int) :
    Term.getMapKeys [.atom "__struct__", .atom "coef"] (decimalTerm s c e) =
      [.atom "Elixir.Decimal", .integer c] := by
  simp [Term.getMapKeys, decimalTerm]

theorem decimal_keys_exp (s c e : Int) :
    Term.getMapKeys [.atom "__struct__", .atom "exp"] (decimalTerm s c e) =
      [.atom "Elixir.Decimal", .integer e] := by
  simp [Term.getMapKeys, decimalTerm]

theorem decimal_keys_all (s c e : Int) :
    Term.getMapKeys [.atom "__struct__", .atom "coef", .atom "exp", .atom "sign"]
        (decimalTerm s c e) =
      [.atom "Elixir.Decimal", .integer c, .integer e, .integer s] := by
  simp [Term.getMapKeys, decimalTerm]

/-- The coefficient `round_decimal/4` gives: the quotient of the amount by the
increment, moved away from zero as the mode says, times the increment. -/
def roundedCoef (mode : String) (s c e d i : Int) : Int :=
  let N := (scaled c (e + d) i).1
  let D := (scaled c (e + d) i).2
  (N / D + away mode s (N / D) (2 * (N % D)) D) * i

/-- `round_decimal/4` on a finite amount and valid arguments. -/
theorem round_decimal_eval (mode : String) (named : mode ∈ modes) (s c e d i : Int)
    (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c) (bounded : e ≤ 6144) (digits : 0 ≤ d)
    (positive : 0 < i) :
    «round_decimal/4» (decimalTerm s c e) (.integer d) (.integer i) (.atom mode) =
      .ok (.tuple #[.atom "ok", .map [(.atom "__struct__", .atom "Elixir.Decimal"),
        (.atom "sign", .integer s), (.atom "coef", .integer (roundedCoef mode s c e d i)),
        (.atom "exp", .integer (-d))]]) := by
  obtain ⟨numerator, denominator⟩ := scaled_bounds c (e + d) i nonneg positive
  have nonzero : (scaled c (e + d) i).2 ≠ 0 := by omega
  have pair := scaled_fraction_eval c (e + d) i nonneg
  have quotient : 0 ≤ (scaled c (e + d) i).1 / (scaled c (e + d) i).2 :=
    Int.ediv_nonneg numerator (Int.le_of_lt denominator)
  have remainder : 0 ≤ 2 * ((scaled c (e + d) i).1 % (scaled c (e + d) i).2) := by
    have := Int.emod_nonneg (scaled c (e + d) i).1 nonzero
    omega
  have small : ¬ 6144 < e := by omega
  have divided := Erlang.erlang.«div/2_nonneg» _ _ numerator nonzero
  have remaindered := Erlang.erlang.«rem/2_nonneg» _ _ numerator nonzero
  have moved := increments_away_eval mode named
  simp only [modes, List.mem_cons, List.not_mem_nil, or_false] at named
  rcases signed with rfl | rfl <;>
    rcases named with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
    simp [«round_decimal/4», decimal_keys_coef, decimal_keys_exp, decimal_keys_all, roundedCoef,
      pair, moved, divided, remaindered, small, nonneg, digits, positive] <;> done

/-- `away/5` is non-negative for a non-negative quotient. -/
theorem away_nonneg (mode : String) (s q t d : Int) (hq : 0 ≤ q) : 0 ≤ away mode s q t d := by
  unfold away
  repeat' split
  all_goals first | omega | exact Int.tmod_nonneg _ hq

/-- The rounded coefficient is non-negative. -/
theorem rounded_nonneg (mode : String) (s c e d i : Int) (nonneg : 0 ≤ c) (positive : 0 < i) :
    0 ≤ roundedCoef mode s c e d i := by
  obtain ⟨numerator, denominator⟩ := scaled_bounds c (e + d) i nonneg positive
  have quotient : 0 ≤ (scaled c (e + d) i).1 / (scaled c (e + d) i).2 :=
    Int.ediv_nonneg numerator (Int.le_of_lt denominator)
  have moved := away_nonneg mode s _ (2 * ((scaled c (e + d) i).1 % (scaled c (e + d) i).2))
    (scaled c (e + d) i).2 quotient
  unfold roundedCoef
  exact Int.mul_nonneg (by omega) (Int.le_of_lt positive)

/-- The rounded coefficient is a multiple of the increment. -/
theorem rounded_multiple (mode : String) (s c e d i : Int) :
    roundedCoef mode s c e d i % i = 0 := by
  unfold roundedCoef
  exact Int.mul_emod_left _ _

theorem integer_of {x : Term} (h : Erlang.erlang.«is_integer/1» x = .ok (.atom "true")) :
    ∃ n, x = .integer n := by
  cases x <;> simp [Erlang.erlang.«is_integer/1», Term.false] at h ⊢

theorem sign_of {x : Term}
    (h : (Except.ok (Term.isMember x [.integer 1, .integer (-1)]) : Except Exception Term) =
      .ok (.atom "true")) :
    x = .integer 1 ∨ x = .integer (-1) := by
  cases x <;> simp at h ⊢
  rename_i n
  by_cases one : n = 1
  · exact .inl one
  · exact .inr (h one)

theorem mode_of {x : Term} (h : «mode?/1» x = .ok (.atom "true")) :
    ∃ m, x = .atom m ∧ m ∈ modes := by
  cases x <;> simp [«mode?/1»] at h ⊢
  rename_i m
  simp only [modes, List.mem_cons, List.not_mem_nil, or_false]
  by_cases a : m = "down"
  · exact .inl a
  by_cases b : m = "half_up"
  · exact .inr (.inl b)
  by_cases c : m = "half_even"
  · exact .inr (.inr (.inl c))
  by_cases d : m = "ceiling"
  · exact .inr (.inr (.inr (.inl d)))
  by_cases e : m = "floor"
  · exact .inr (.inr (.inr (.inr (.inl e))))
  by_cases f : m = "half_down"
  · exact .inr (.inr (.inr (.inr (.inr (.inl f)))))
  · exact .inr (.inr (.inr (.inr (.inr (.inr (h a b c d e f))))))

theorem ge_of {a b : Int} (h : Erlang.erlang.«>=/2» (.integer a) (.integer b) = .ok (.atom "true")) :
    b ≤ a := by
  simpa using h

theorem le_of {a b : Int} (h : Erlang.erlang.«=</2» (.integer a) (.integer b) = .ok (.atom "true")) :
    a ≤ b := by
  rcases Int.lt_or_le b a with gt | le
  · have : compare a b = .gt := Int.compare_eq_gt.mpr gt
    simp [Erlang.erlang.«=</2», this] at h
  · exact le

theorem gt_of {a b : Int} (h : Erlang.erlang.«>/2» (.integer a) (.integer b) = .ok (.atom "true")) :
    b < a := by
  rcases Int.lt_or_le b a with gt | le
  · exact gt
  rcases Int.lt_or_eq_of_le le with lt | eq
  · have : compare a b = .lt := Int.compare_eq_lt.mpr lt
    simp [Erlang.erlang.«>/2», this] at h
  · have : compare a b = .eq := Int.compare_eq_eq.mpr eq
    simp [Erlang.erlang.«>/2», this] at h

/-! The neighbour `away/5` picks satisfies the law's `chosen?/5`: for the amount
`q * D + r` units of `1 / D`, with `0 ≤ r < D`, the multiple `q + away` is the
amount when `r = 0`, and otherwise its lower or upper neighbour as the mode
chooses. One lemma per mode keeps each case analysis small. -/

theorem chosen_down (s : Int) (_signed : s = 1 ∨ s = -1) (q r D : Int) (_hq : 0 ≤ q)
    (hr : 0 ≤ r) (hrD : r < D) :
    «chosen?/5» (.atom "down") (.integer s) (.integer (q + away "down" s q (2 * r) D))
      (.integer (q * D + r)) (.integer D) = .ok (.atom "true") := by
  by_cases zero : r = 0 <;>
  first
  | (exfalso; omega)
  | (simp [away, «chosen?/5», «rounds_down?/5», «rounds_up?/5», *] <;>
    (repeat' split) <;> first | rfl | (exfalso; omega) | (simp_all; done) | (simp_all; omega))

theorem chosen_up (s : Int) (_signed : s = 1 ∨ s = -1) (q r D : Int) (_hq : 0 ≤ q)
    (hr : 0 ≤ r) (hrD : r < D) :
    «chosen?/5» (.atom "up") (.integer s) (.integer (q + away "up" s q (2 * r) D))
      (.integer (q * D + r)) (.integer D) = .ok (.atom "true") := by
  by_cases zero : r = 0 <;>
  first
  | (exfalso; omega)
  | (simp [away, «chosen?/5», «rounds_down?/5», «rounds_up?/5», Int.add_mul, *] <;>
    (repeat' split) <;> first | rfl | (exfalso; omega) | (simp_all; done) | (simp_all; omega))

theorem chosen_ceiling (s : Int) (signed : s = 1 ∨ s = -1) (q r D : Int) (_hq : 0 ≤ q)
    (hr : 0 ≤ r) (hrD : r < D) :
    «chosen?/5» (.atom "ceiling") (.integer s) (.integer (q + away "ceiling" s q (2 * r) D))
      (.integer (q * D + r)) (.integer D) = .ok (.atom "true") := by
  rcases signed with rfl | rfl <;> by_cases zero : r = 0 <;>
  first
  | (exfalso; omega)
  | (simp [away, «chosen?/5», «rounds_down?/5», «rounds_up?/5», Int.add_mul, *] <;>
    (repeat' split) <;> first | rfl | (exfalso; omega) | (simp_all; done) | (simp_all; omega))

theorem chosen_floor (s : Int) (signed : s = 1 ∨ s = -1) (q r D : Int) (_hq : 0 ≤ q)
    (hr : 0 ≤ r) (hrD : r < D) :
    «chosen?/5» (.atom "floor") (.integer s) (.integer (q + away "floor" s q (2 * r) D))
      (.integer (q * D + r)) (.integer D) = .ok (.atom "true") := by
  rcases signed with rfl | rfl <;> by_cases zero : r = 0 <;>
  first
  | (exfalso; omega)
  | (simp [away, «chosen?/5», «rounds_down?/5», «rounds_up?/5», Int.add_mul, *] <;>
    (repeat' split) <;> first | rfl | (exfalso; omega) | (simp_all; done) | (simp_all; omega))

theorem chosen_half_up (s : Int) (_signed : s = 1 ∨ s = -1) (q r D : Int) (_hq : 0 ≤ q)
    (hr : 0 ≤ r) (hrD : r < D) :
    «chosen?/5» (.atom "half_up") (.integer s) (.integer (q + away "half_up" s q (2 * r) D))
      (.integer (q * D + r)) (.integer D) = .ok (.atom "true") := by
  by_cases zero : r = 0 <;> by_cases above : D < 2 * r <;> by_cases below : 2 * r < D <;>
  first
  | (exfalso; omega)
  | (simp [away, «chosen?/5», «rounds_down?/5», «rounds_up?/5», «down_on_tie?/2»,
      «up_on_tie?/2», Int.add_mul, *] <;>
    (repeat' split) <;> first | rfl | (exfalso; omega) | (simp_all; done) | (simp_all; omega))

theorem chosen_half_down (s : Int) (_signed : s = 1 ∨ s = -1) (q r D : Int) (_hq : 0 ≤ q)
    (hr : 0 ≤ r) (hrD : r < D) :
    «chosen?/5» (.atom "half_down") (.integer s) (.integer (q + away "half_down" s q (2 * r) D))
      (.integer (q * D + r)) (.integer D) = .ok (.atom "true") := by
  by_cases zero : r = 0 <;> by_cases above : D < 2 * r <;> by_cases below : 2 * r < D <;>
  first
  | (exfalso; omega)
  | (simp [away, «chosen?/5», «rounds_down?/5», «rounds_up?/5», «down_on_tie?/2»,
      «up_on_tie?/2», Int.add_mul, *] <;>
    (repeat' split) <;> first | rfl | (exfalso; omega) | (simp_all; done) | (simp_all; omega))

set_option maxHeartbeats 1000000 in
theorem chosen_half_even (s : Int) (_signed : s = 1 ∨ s = -1) (q r D : Int) (hq : 0 ≤ q)
    (hr : 0 ≤ r) (hrD : r < D) :
    «chosen?/5» (.atom "half_even") (.integer s) (.integer (q + away "half_even" s q (2 * r) D))
      (.integer (q * D + r)) (.integer D) = .ok (.atom "true") := by
  have tmod := Int.tmod_eq_emod_of_nonneg (b := 2) hq
  have tmod_next := Int.tmod_eq_emod_of_nonneg (b := 2) (show 0 ≤ q + 1 by omega)
  rcases (by omega : q % 2 = 0 ∨ q % 2 = 1) with par | par <;>
    by_cases zero : r = 0 <;> by_cases above : D < 2 * r <;> by_cases below : 2 * r < D <;>
  first
  | (exfalso; omega)
  | (simp [away, «chosen?/5», «rounds_down?/5», «rounds_up?/5», «down_on_tie?/2»,
      «up_on_tie?/2», Int.add_mul, *] <;>
    (repeat' split) <;> first | rfl | (exfalso; omega) | (simp_all; done) | (simp_all; omega))

theorem chosen_eval (mode : String) (named : mode ∈ modes) (s : Int) (signed : s = 1 ∨ s = -1)
    (q r D : Int) (hq : 0 ≤ q) (hr : 0 ≤ r) (hrD : r < D) :
    «chosen?/5» (.atom mode) (.integer s) (.integer (q + away mode s q (2 * r) D))
      (.integer (q * D + r)) (.integer D) = .ok (.atom "true") := by
  simp only [modes, List.mem_cons, List.not_mem_nil, or_false] at named
  rcases named with rfl | rfl | rfl | rfl | rfl | rfl | rfl
  · exact chosen_down s signed q r D hq hr hrD
  · exact chosen_half_up s signed q r D hq hr hrD
  · exact chosen_half_even s signed q r D hq hr hrD
  · exact chosen_ceiling s signed q r D hq hr hrD
  · exact chosen_floor s signed q r D hq hr hrD
  · exact chosen_half_down s signed q r D hq hr hrD
  · exact chosen_up s signed q r D hq hr hrD

/-- The law's `exact_fraction/3`: the amount over the rounding unit, exactly. -/
def exact (c sh i : Int) : Int × Int :=
  if 0 ≤ sh then (c * 10 ^ sh.toNat, i) else (c, i * 10 ^ (-sh).toNat)

theorem exact_fraction_eval (c sh i : Int) :
    «exact_fraction/3» (.integer c) (.integer sh) (.integer i) =
      .ok (.tuple #[.integer (exact c sh i).1, .integer (exact c sh i).2]) := by
  by_cases up : 0 ≤ sh
  · obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le up
    have ge : (compare (k : Int) 0).isGE = true := by
      by_cases zero : (k : Int) = 0
      · rw [Int.compare_eq_eq.mpr zero]; rfl
      · rw [Int.compare_eq_gt.mpr (by omega)]; rfl
    simp [«exact_fraction/3», Erlang.erlang.«>=/2», integer_pow_any, ge, exact]
  · have lt : compare sh 0 = .lt := Int.compare_eq_lt.mpr (by omega)
    obtain ⟨k, hk⟩ : ∃ k : Nat, -sh = (k : Int) := ⟨(-sh).toNat, by omega⟩
    have power := integer_pow_any 10 k
    rw [← hk] at power
    have toNat : (-sh).toNat = k := by omega
    simp [«exact_fraction/3», Erlang.erlang.«>=/2», lt, power, exact, up, toNat]

/-- The shortcut in `scaled_fraction/3` gives the quotient and the neighbour the
exact fraction gives, so the rounded coefficient is the exact one. -/
theorem rounded_exact (mode : String) (s c e d i : Int) (nonneg : 0 ≤ c) (positive : 0 < i) :
    roundedCoef mode s c e d i =
      ((exact c (e + d) i).1 / (exact c (e + d) i).2 +
        away mode s ((exact c (e + d) i).1 / (exact c (e + d) i).2)
          (2 * ((exact c (e + d) i).1 % (exact c (e + d) i).2)) (exact c (e + d) i).2) * i := by
  unfold roundedCoef
  by_cases up : 0 ≤ e + d
  · simp [scaled, exact, up]
  · by_cases short : 2 < -(e + d) ∧ c < 10 ^ (-(e + d) - 2).toNat
    · obtain ⟨far, small⟩ := short
      obtain ⟨j, hj⟩ : ∃ j : Nat, (-(e + d)).toNat = j + 2 := ⟨(-(e + d)).toNat - 2, by omega⟩
      have lowered : (-(e + d) - 2).toNat = j := by omega
      rw [lowered] at small
      have unit : (10 : Int) ^ (j + 2) = 10 ^ j * 100 := by
        rw [Int.pow_succ, Int.pow_succ, Int.mul_assoc]; rfl
      have power : (0 : Int) < 10 ^ j := Int.pow_pos (by omega)
      have spread : 10 ^ j * 100 ≤ i * (10 ^ j * 100) := by
        have := Int.mul_le_mul_of_nonneg_right (show (1 : Int) ≤ i by omega)
          (show (0 : Int) ≤ 10 ^ j * 100 by omega)
        simpa using this
      have below : 2 * c < i * (10 ^ j * 100) := by omega
      have scaled_eq : scaled c (e + d) i = (min c 1, 100 * i) := by
        simp [scaled, up, far, lowered, small]
      have exact_eq : exact c (e + d) i = (c, i * (10 ^ j * 100)) := by
        simp [exact, up, hj, unit]
      rw [scaled_eq, exact_eq]
      simp only
      have q_short : min c 1 / (100 * i) = 0 := Int.ediv_eq_zero_of_lt (by omega) (by omega)
      have r_short : min c 1 % (100 * i) = min c 1 := Int.emod_eq_of_lt (by omega) (by omega)
      have q_exact : c / (i * (10 ^ j * 100)) = 0 := Int.ediv_eq_zero_of_lt nonneg (by omega)
      have r_exact : c % (i * (10 ^ j * 100)) = c := Int.emod_eq_of_lt nonneg (by omega)
      rw [q_short, r_short, q_exact, r_exact]
      by_cases zero : c = 0
      · subst zero; simp [away, Int.min_def]
      · have t_short : 2 * min c 1 = 2 := by omega
        have n1 : ¬ (2 : Int) = 0 := by omega
        have n2 : ¬ 2 * c = 0 := by omega
        have a1 : ¬ 100 * i < 2 := by omega
        have a2 : 2 < 100 * i := by omega
        have b1 : ¬ i * (10 ^ j * 100) < 2 * c := by omega
        rw [t_short]
        simp [away, n1, n2, a1, a2, b1, below]
    · simp [scaled, exact, up, short]

/-- The exact fraction has a non-negative numerator and a positive denominator. -/
theorem exact_bounds (c sh i : Int) (nonneg : 0 ≤ c) (positive : 0 < i) :
    0 ≤ (exact c sh i).1 ∧ 0 < (exact c sh i).2 := by
  have ten : ∀ n : Nat, (0 : Int) < 10 ^ n := fun n => Int.pow_pos (by omega)
  unfold exact
  split
  · exact ⟨Int.mul_nonneg nonneg (Int.le_of_lt (ten _)), positive⟩
  · exact ⟨nonneg, Int.mul_pos positive (ten _)⟩

/-- A whole number of rounding units at the currency's digits rounds to itself. -/
theorem rounded_of_multiple (mode : String) (s k d i : Int) (hk : 0 ≤ k) (positive : 0 < i) :
    roundedCoef mode s (i * k) (-d) d i = i * k := by
  rw [rounded_exact mode s (i * k) (-d) d i (Int.mul_nonneg (Int.le_of_lt positive) hk) positive]
  have nonzero : i ≠ 0 := by omega
  have zero : -d + d = 0 := by omega
  simp [exact, zero, away, Int.mul_ediv_cancel_left _ nonzero, Int.mul_emod_right]
  exact Int.mul_comm _ _

/-! R5: rounding is monotone. Over one denominator `D`, the result
`s * (q + away)` for the amount `s * N`, with `N = q * D + r`, never decreases
as the amount increases. -/

theorem away_le_one (mode : String) (s q t d : Int) (hq : 0 ≤ q) : away mode s q t d ≤ 1 := by
  have tmod := Int.tmod_eq_emod_of_nonneg (b := 2) hq
  unfold away
  repeat' split
  all_goals omega

/-- For one mode, sign and quotient, `away` never decreases as the remainder grows. -/
theorem away_monotone (mode : String) (named : mode ∈ modes) (s : Int) (signed : s = 1 ∨ s = -1)
    (q t t' d : Int) (hq : 0 ≤ q) (ht : 0 ≤ t) (order : t ≤ t') :
    away mode s q t d ≤ away mode s q t' d := by
  have tmod := Int.tmod_eq_emod_of_nonneg (b := 2) hq
  by_cases zero : t = 0
  · rw [show away mode s q t d = 0 by simp [away, zero]]
    exact away_nonneg mode s q t' d hq
  · have zero' : ¬ t' = 0 := by omega
    simp only [modes, List.mem_cons, List.not_mem_nil, or_false] at named
    rcases named with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
      rcases signed with rfl | rfl <;>
      simp [away, zero, zero'] <;>
      (repeat' split) <;>
      omega

theorem signed_monotone (mode : String) (named : mode ∈ modes) (s1 s2 N1 N2 D : Int)
    (signed1 : s1 = 1 ∨ s1 = -1) (signed2 : s2 = 1 ∨ s2 = -1) (n1 : 0 ≤ N1) (n2 : 0 ≤ N2)
    (positive : 0 < D) (order : s1 * N1 ≤ s2 * N2) :
    s1 * (N1 / D + away mode s1 (N1 / D) (2 * (N1 % D)) D) ≤
      s2 * (N2 / D + away mode s2 (N2 / D) (2 * (N2 % D)) D) := by
  have split1 := Int.mul_ediv_add_emod N1 D
  have split2 := Int.mul_ediv_add_emod N2 D
  have q1 : 0 ≤ N1 / D := Int.ediv_nonneg n1 (Int.le_of_lt positive)
  have q2 : 0 ≤ N2 / D := Int.ediv_nonneg n2 (Int.le_of_lt positive)
  have r1 : 0 ≤ N1 % D := Int.emod_nonneg _ (by omega)
  have r2 : 0 ≤ N2 % D := Int.emod_nonneg _ (by omega)
  have r1' : N1 % D < D := Int.emod_lt_of_pos _ positive
  have r2' : N2 % D < D := Int.emod_lt_of_pos _ positive
  have a1 := away_nonneg mode s1 (N1 / D) (2 * (N1 % D)) D q1
  have a2 := away_nonneg mode s2 (N2 / D) (2 * (N2 % D)) D q2
  have b1 := away_le_one mode s1 (N1 / D) (2 * (N1 % D)) D q1
  have b2 := away_le_one mode s2 (N2 / D) (2 * (N2 % D)) D q2
  -- A larger quotient means a larger amount, whatever the remainders.
  have step : ∀ a b : Int, a + 1 ≤ b → D * a + D ≤ D * b := by
    intro a b h
    have := Int.mul_le_mul_of_nonneg_left h (Int.le_of_lt positive)
    rw [Int.mul_add, Int.mul_one] at this
    exact this
  rcases signed1 with rfl | rfl <;> rcases signed2 with rfl | rfl
  · -- Both positive: N1 ≤ N2.
    rcases Int.lt_trichotomy (N1 / D) (N2 / D) with lt | eq | gt
    · omega
    · have same : D * (N1 / D) = D * (N2 / D) := by rw [eq]
      have := away_monotone mode named 1 (Or.inl rfl) (N1 / D) (2 * (N1 % D)) (2 * (N2 % D)) D
        q1 (by omega) (by omega)
      rw [eq] at this ⊢
      omega
    · have := step _ _ (show N2 / D + 1 ≤ N1 / D by omega)
      omega
  · -- Positive then negative: both amounts are zero.
    have zero1 : N1 = 0 := by omega
    have zero2 : N2 = 0 := by omega
    subst zero1 zero2
    simp [away]
  · -- Negative then positive: always ordered.
    omega
  · -- Both negative: N2 ≤ N1.
    rcases Int.lt_trichotomy (N1 / D) (N2 / D) with lt | eq | gt
    · have := step _ _ (show N1 / D + 1 ≤ N2 / D by omega)
      omega
    · have same : D * (N1 / D) = D * (N2 / D) := by rw [eq]
      have := away_monotone mode named (-1) (Or.inr rfl) (N1 / D) (2 * (N2 % D)) (2 * (N1 % D)) D
        q1 (by omega) (by omega)
      rw [eq] at this ⊢
      omega
    · omega

/-- Scaling the remainder and the denominator by one positive factor does not
change the mode's choice. -/
theorem away_scale (mode : String) (s q t d p : Int) (hp : 0 < p) :
    away mode s q (p * t) (p * d) = away mode s q t d := by
  have nonzero : p ≠ 0 := by omega
  simp [away, Int.mul_lt_mul_left hp, Int.mul_eq_zero, nonzero]

/-- Writing an amount with `k` more digits (`c * 10 ^ k` at `e - k`) scales its
exact fraction's numerator and denominator by one positive factor. -/
theorem exact_rescaled (c sh i : Int) (k : Nat) :
    ∃ p : Int, 0 < p ∧ (exact (c * 10 ^ k) (sh - k) i).1 = p * (exact c sh i).1 ∧
      (exact (c * 10 ^ k) (sh - k) i).2 = p * (exact c sh i).2 := by
  have ten : ∀ n : Nat, (0 : Int) < 10 ^ n := fun n => Int.pow_pos (by omega)
  by_cases low : 0 ≤ sh - k
  · have high : 0 ≤ sh := by omega
    have power : (10 : Int) ^ sh.toNat = 10 ^ k * 10 ^ (sh - k).toNat := by
      rw [← Int.pow_add]; congr 1; omega
    refine ⟨1, by omega, ?_, ?_⟩
    · simp only [exact, low, high, ↓reduceIte, power]
      rw [Int.one_mul, Int.mul_assoc]
    · simp only [exact, low, high, ↓reduceIte]
      exact (Int.one_mul _).symm
  · by_cases high : 0 ≤ sh
    · have power : (10 : Int) ^ k = 10 ^ sh.toNat * 10 ^ (-(sh - k)).toNat := by
        rw [← Int.pow_add]; congr 1; omega
      refine ⟨10 ^ (-(sh - k)).toNat, ten _, ?_, ?_⟩
      · simp only [exact, low, high, ↓reduceIte, power]
        rw [Int.mul_comm (10 ^ (-(sh - k)).toNat) (c * _), Int.mul_assoc]
      · simp only [exact, low, high, ↓reduceIte]
        exact Int.mul_comm _ _
    · have power : (10 : Int) ^ (-(sh - k)).toNat = 10 ^ (-sh).toNat * 10 ^ k := by
        rw [← Int.pow_add]; congr 1; omega
      refine ⟨10 ^ k, ten _, ?_, ?_⟩
      · simp only [exact, low, high, ↓reduceIte]
        exact Int.mul_comm _ _
      · simp only [exact, low, high, ↓reduceIte, power]
        rw [Int.mul_comm (10 ^ k) (i * _), Int.mul_assoc]

/-- Rounding depends on the amount's value, not on how many digits it is written
with: `c * 10 ^ k` at `e - k` rounds as `c` at `e`. -/
theorem rounded_rescaled (mode : String) (s c e d i : Int) (k : Nat) (nonneg : 0 ≤ c)
    (positive : 0 < i) :
    roundedCoef mode s (c * 10 ^ k) (e - k) d i = roundedCoef mode s c e d i := by
  have scaled_nonneg : 0 ≤ c * 10 ^ k := Int.mul_nonneg nonneg (Int.pow_nonneg (by omega))
  rw [rounded_exact mode s _ _ d i scaled_nonneg positive,
    rounded_exact mode s c e d i nonneg positive]
  have shift : e - (k : Int) + d = (e + d) - k := by omega
  obtain ⟨p, hp, numerator, denominator⟩ := exact_rescaled c (e + d) i k
  rw [shift, numerator, denominator, Int.mul_ediv_mul_of_pos _ _ hp,
    Int.mul_emod_mul_of_pos _ _ hp, Int.mul_left_comm 2 p, away_scale _ _ _ _ _ _ hp]

/-- Two amounts at one exponent have one denominator, and their order carries
over to the numerators. -/
theorem exact_order (c1 c2 sh i s1 s2 : Int) (order : s1 * c1 ≤ s2 * c2) :
    s1 * (exact c1 sh i).1 ≤ s2 * (exact c2 sh i).1 ∧ (exact c1 sh i).2 = (exact c2 sh i).2 := by
  unfold exact
  split
  · refine ⟨?_, rfl⟩
    dsimp only
    rw [← Int.mul_assoc, ← Int.mul_assoc]
    exact Int.mul_le_mul_of_nonneg_right order (Int.pow_nonneg (by omega))
  · exact ⟨order, rfl⟩

theorem rounded_monotone_same (mode : String) (named : mode ∈ modes) (s1 s2 c1 c2 e d i : Int)
    (signed1 : s1 = 1 ∨ s1 = -1) (signed2 : s2 = 1 ∨ s2 = -1) (n1 : 0 ≤ c1) (n2 : 0 ≤ c2)
    (positive : 0 < i) (order : s1 * c1 ≤ s2 * c2) :
    s1 * roundedCoef mode s1 c1 e d i ≤ s2 * roundedCoef mode s2 c2 e d i := by
  rw [rounded_exact mode s1 c1 e d i n1 positive, rounded_exact mode s2 c2 e d i n2 positive]
  obtain ⟨numerators, denominators⟩ := exact_order c1 c2 (e + d) i s1 s2 order
  obtain ⟨b1, denominator⟩ := exact_bounds c1 (e + d) i n1 positive
  obtain ⟨b2, _⟩ := exact_bounds c2 (e + d) i n2 positive
  rw [← denominators]
  have := signed_monotone mode named s1 s2 _ _ _ signed1 signed2 b1 b2 denominator numerators
  rw [← Int.mul_assoc, ← Int.mul_assoc]
  exact Int.mul_le_mul_of_nonneg_right this (Int.le_of_lt positive)

/-- The law's `at_most?/6`: the first amount is at most the second, compared at
the lower of the two exponents. -/
theorem at_most_eval {s1 c1 e1 s2 c2 e2 : Int}
    (h : «at_most?/6» (.integer s1) (.integer c1) (.integer e1) (.integer s2) (.integer c2)
      (.integer e2) = .ok (.atom "true")) :
    (e1 ≤ e2 ∧ s1 * c1 ≤ s2 * c2 * 10 ^ (e2 - e1).toNat) ∨
      (e2 < e1 ∧ s1 * c1 * 10 ^ (e1 - e2).toNat ≤ s2 * c2) := by
  by_cases le : e1 ≤ e2
  · obtain ⟨k, hk⟩ : ∃ k : Nat, e2 - e1 = k := ⟨(e2 - e1).toNat, by omega⟩
    have power := integer_pow_any 10 k
    have back : (e2 - e1).toNat = k := by omega
    left
    simp [«at_most?/6», le, hk, power] at h
    rw [back]
    exact ⟨le, h⟩
  · obtain ⟨k, hk⟩ : ∃ k : Nat, e1 - e2 = k := ⟨(e1 - e2).toNat, by omega⟩
    have power := integer_pow_any 10 k
    have back : (e1 - e2).toNat = k := by omega
    right
    simp [«at_most?/6», le, hk, power] at h
    rw [back]
    exact ⟨by omega, h⟩

/-- R5 over the rounded coefficients, for amounts at any two exponents. -/
theorem rounded_monotone (mode : String) (named : mode ∈ modes) (s1 s2 c1 c2 e1 e2 d i : Int)
    (signed1 : s1 = 1 ∨ s1 = -1) (signed2 : s2 = 1 ∨ s2 = -1) (n1 : 0 ≤ c1) (n2 : 0 ≤ c2)
    (positive : 0 < i)
    (order : (e1 ≤ e2 ∧ s1 * c1 ≤ s2 * c2 * 10 ^ (e2 - e1).toNat) ∨
      (e2 < e1 ∧ s1 * c1 * 10 ^ (e1 - e2).toNat ≤ s2 * c2)) :
    s1 * roundedCoef mode s1 c1 e1 d i ≤ s2 * roundedCoef mode s2 c2 e2 d i := by
  have power : ∀ n : Nat, (0 : Int) ≤ 10 ^ n := fun n => Int.pow_nonneg (by omega)
  rcases order with ⟨le, order⟩ | ⟨lt, order⟩
  · have back : e2 - ((e2 - e1).toNat : Int) = e1 := by omega
    rw [← rounded_rescaled mode s2 c2 e2 d i (e2 - e1).toNat n2 positive, back]
    rw [Int.mul_assoc] at order
    exact rounded_monotone_same mode named s1 s2 c1 _ e1 d i signed1 signed2 n1
      (Int.mul_nonneg n2 (power _)) positive order
  · have back : e1 - ((e1 - e2).toNat : Int) = e2 := by omega
    rw [← rounded_rescaled mode s1 c1 e1 d i (e1 - e2).toNat n1 positive, back]
    rw [Int.mul_assoc] at order
    exact rounded_monotone_same mode named s1 s2 _ c2 e2 d i signed1 signed2
      (Int.mul_nonneg n1 (power _)) n2 positive order

end Elixir.Money.RoundingLawsTest
