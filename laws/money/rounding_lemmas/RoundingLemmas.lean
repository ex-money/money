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

end Elixir.Money.RoundingLawsTest
