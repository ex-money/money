module

public import Elixir.Money.RoundingLawsTest
public import IntegerLemmas

@[expose] public section

/-!
Lemmas for the laws M1 and M2 of the group "rounding" of
`Money.RoundingLawsTest`, about `Money.Arithmetic.sum_money/1`, the core of
`Money.sum/2`.

`sum_monies_append` follows `sum_monies/2` along monies of one currency: each
step is `add_money/2` of two monies with finite amounts in range, which
`add_eval` shows exact, so the running total keeps the currency, moves to the
lower exponent and holds the exact sum.
-/

open Lynx

namespace Elixir.Money.RoundingLawsTest

/-- An entry: a sign, a coefficient, an exponent and format options. -/
abbrev Entry := Int × Int × Int × Term

/-- An entry the laws accept: a sign of one, a non-negative coefficient and
an exponent from -6176 to 6144. -/
def Entry.valid (x : Entry) : Prop :=
  (x.1 = 1 ∨ x.1 = -1) ∧ 0 ≤ x.2.1 ∧ -6176 ≤ x.2.2.1 ∧ x.2.2.1 ≤ 6144

def entryTerm (x : Entry) : Term :=
  .tuple ⟨[.integer x.1, .integer x.2.1, .integer x.2.2.1, x.2.2.2]⟩

def entriesTerm : List Entry → Term
  | [] => .nil
  | x :: xs => .cons (entryTerm x) (entriesTerm xs)

/-- A money of currency `c` whose amount is a finite decimal. -/
def moneyTerm (c : Term) (s k e : Int) (o : Term) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "currency", c),
    (.atom "amount", decimalTerm s k e), (.atom "format_options", o)]

/-- The monies of currency `c` the entries describe, followed by `tail`. -/
def appendMonies (c : Term) : List Entry → Term → Term
  | [], tail => tail
  | x :: xs, tail => .cons (moneyTerm c x.1 x.2.1 x.2.2.1 x.2.2.2) (appendMonies c xs tail)

def entriesLowest : List Entry → Int → Int
  | [], lo => lo
  | x :: xs, lo => entriesLowest xs (min x.2.2.1 lo)

def entriesSum (lo : Int) : List Entry → Int
  | [] => 0
  | x :: xs => x.1 * x.2.1 * 10 ^ (x.2.2.1 - lo).toNat + entriesSum lo xs

def entriesLast : List Entry → Term → Term
  | [], o => o
  | x :: xs, _ => entriesLast xs x.2.2.2

/-- A list `entries?/1` accepts is a list of valid entries. -/
theorem entries_of : (t : Term) → «entries?/1» t = .ok (.atom "true") →
    ∃ xs : List Entry, t = entriesTerm xs ∧ ∀ x ∈ xs, x.valid
  | .nil, _ => ⟨[], rfl, by simp⟩
  | .cons x rest, h => by
    unfold «entries?/1» at h
    split at h
    · rename_i sign coef exp options tail heq
      simp only [Term.cons.injEq] at heq
      obtain ⟨rfl, rfl⟩ := heq
      simp only [Lynx.Except.andAlso_eq_true] at h
      obtain ⟨operand, later⟩ := h
      obtain ⟨s, c, e, same, signed, nonneg, low, high⟩ := operand_of operand
      simp at same
      obtain ⟨rfl, rfl, rfl⟩ := same
      obtain ⟨xs, rfl, valid⟩ := entries_of _ later
      refine ⟨(s, c, e, options) :: xs, rfl, ?_⟩
      intro y member
      simp only [List.mem_cons] at member
      rcases member with rfl | member
      · exact ⟨signed, nonneg, low, high⟩
      · exact valid y member
    · rename_i heq
      simp at heq
    · simp at h
  | .integer _, h => by simp [«entries?/1»] at h
  | .float _, h => by simp [«entries?/1»] at h
  | .atom _, h => by simp [«entries?/1»] at h
  | .reference _, h => by simp [«entries?/1»] at h
  | .function .., h => by simp [«entries?/1»] at h
  | .pid _, h => by simp [«entries?/1»] at h
  | .tuple _, h => by simp [«entries?/1»] at h
  | .map _, h => by simp [«entries?/1»] at h
  | .bitstring .., h => by simp [«entries?/1»] at h

theorem monies_eval (c : Term) : ∀ xs : List Entry,
    «monies/2» c (entriesTerm xs) = .ok (appendMonies c xs .nil)
  | [] => by simp [«monies/2», entriesTerm, appendMonies]
  | x :: xs => by
    have rest := monies_eval c xs
    simp [«monies/2», entriesTerm, entryTerm, appendMonies, decimal_eval, «money/3», moneyTerm, rest]

theorem concat_monies (c : Term) : ∀ (xs : List Entry) (tail : Term),
    «concat/2» (appendMonies c xs .nil) tail = .ok (appendMonies c xs tail)
  | [], tail => by simp [«concat/2», appendMonies]
  | x :: xs, tail => by
    have rest := concat_monies c xs tail
    simp [«concat/2», appendMonies, rest]

theorem entries_lowest_eval : ∀ (xs : List Entry) (lo : Int),
    «entries_lowest/2» (entriesTerm xs) (.integer lo) = .ok (.integer (entriesLowest xs lo))
  | [], lo => by simp [«entries_lowest/2», entriesTerm, entriesLowest]
  | x :: xs, lo => by
    have rest := entries_lowest_eval xs (min x.2.2.1 lo)
    simp [«entries_lowest/2», entriesTerm, entryTerm, entriesLowest, rest]

theorem entries_last_eval : ∀ (xs : List Entry) (o : Term),
    «last_options/2» (entriesTerm xs) o = .ok (entriesLast xs o)
  | [], o => by simp [«last_options/2», entriesTerm, entriesLast]
  | x :: xs, o => by
    have rest := entries_last_eval xs x.2.2.2
    simp [«last_options/2», entriesTerm, entryTerm, entriesLast, rest]

theorem entries_sum_eval (lo : Int) : ∀ xs : List Entry, (∀ x ∈ xs, lo ≤ x.2.2.1) →
    «entries_sum/2» (entriesTerm xs) (.integer lo) = .ok (.integer (entriesSum lo xs))
  | [], _ => by simp [«entries_sum/2», entriesTerm, entriesSum]
  | x :: xs, below => by
    have rest := entries_sum_eval lo xs (fun y member => below y (by simp [member]))
    have value := value_at_eval x.1 x.2.1 x.2.2.1 lo (below x (by simp))
    simp [«entries_sum/2», entriesTerm, entryTerm, entriesSum, rest, value]

theorem entries_lowest_le : ∀ (xs : List Entry) (lo : Int), entriesLowest xs lo ≤ lo
  | [], lo => by simp [entriesLowest]
  | x :: xs, lo => by
    have rest := entries_lowest_le xs (min x.2.2.1 lo)
    simp only [entriesLowest]
    omega

theorem entries_lowest_le_exp : ∀ (xs : List Entry) (lo : Int), ∀ x ∈ xs,
    entriesLowest xs lo ≤ x.2.2.1
  | [], _, _, member => by simp at member
  | y :: ys, lo, x, member => by
    simp only [List.mem_cons] at member
    simp only [entriesLowest]
    rcases member with rfl | member
    · have := entries_lowest_le ys (min x.2.2.1 lo)
      omega
    · exact entries_lowest_le_exp ys (min y.2.2.1 lo) x member

theorem entries_lowest_ge : ∀ (xs : List Entry) (lo : Int), (∀ x ∈ xs, x.valid) →
    -6176 ≤ lo → -6176 ≤ entriesLowest xs lo
  | [], _, _, low => by simpa [entriesLowest] using low
  | x :: xs, lo, valid, low => by
    have this := valid x (by simp)
    obtain ⟨_, _, low_x, _⟩ := this
    simp only [entriesLowest]
    exact entries_lowest_ge xs (min x.2.2.1 lo) (fun y member => valid y (by simp [member]))
      (by omega)

/-- A term is never unequal to itself. -/
theorem unequal_self (c : Term) : Erlang.erlang.«/=/2» c c = .ok Term.false := by
  have equal := Erlang.erlang.«==/2_self» c
  simp only [Erlang.erlang.«==/2»] at equal
  simp only [Erlang.erlang.«/=/2»]
  split <;> simp_all [Term.true, Term.false]

/-- The sum of a running total and an entry at the smaller exponent. -/
def stepSum (t k e : Int) (x : Entry) : Int :=
  t * k * 10 ^ (e - min e x.2.2.1).toNat + x.1 * x.2.1 * 10 ^ (x.2.2.1 - min e x.2.2.1).toNat

/-- `add_money/2` adds a money with a finite amount in range to another of the
same currency exactly, keeping the second's format options. -/
theorem add_money_eval (c : Term) (t k e : Int) (o : Term) (signed : t = 1 ∨ t = -1)
    (nonneg : 0 ≤ k) (low : -6176 ≤ e) (high : e ≤ 6144) (x : Entry) (valid : x.valid) :
    ∃ t1, Elixir.Money.Arithmetic.«add_money/2» (moneyTerm c t k e o)
        (moneyTerm c x.1 x.2.1 x.2.2.1 x.2.2.2) =
      .ok (.tuple #[.atom "ok",
        moneyTerm c t1 (stepSum t k e x).natAbs (min e x.2.2.1) x.2.2.2]) ∧
      (t1 = 1 ∨ t1 = -1) ∧ t1 * (stepSum t k e x).natAbs = stepSum t k e x := by
  obtain ⟨signed_x, nonneg_x, low_x, high_x⟩ := valid
  obtain ⟨t1, sum, signed_t, product⟩ :=
    add_eval t k e x.1 x.2.1 x.2.2.1 signed nonneg low high signed_x nonneg_x low_x high_x
  refine ⟨t1, ?_, signed_t, product⟩
  have operands : Elixir.Money.Arithmetic.«money_operands/2» (moneyTerm c t k e o)
      (moneyTerm c x.1 x.2.1 x.2.2.1 x.2.2.2) =
      .ok (.tuple #[.atom "ok", .tuple #[c, decimalTerm t k e, decimalTerm x.1 x.2.1 x.2.2.1,
        x.2.2.2]]) := by
    unfold Elixir.Money.Arithmetic.«money_operands/2»
    simp [moneyTerm, Lynx.Term.getMapKeys, decimalTerm, unequal_self, Erlang.erlang.«and/2»]
  simp only [Elixir.Money.Arithmetic.«add_money/2»]
  rw [operands]
  simp [sum, moneyTerm, stepSum]

/-- `sum_monies/2` along monies of one currency with finite amounts in range
keeps the currency and reaches the lowest exponent with the exact sum and the
last money's format options. -/
theorem sum_monies_append (c : Term) : ∀ (xs : List Entry) (tail : Term) (t k e : Int) (o : Term),
    (∀ x ∈ xs, x.valid) → (t = 1 ∨ t = -1) → 0 ≤ k → -6176 ≤ e → e ≤ 6144 →
    ∃ t' k', (t' = 1 ∨ t' = -1) ∧ 0 ≤ k' ∧
      t' * k' = t * k * 10 ^ (e - entriesLowest xs e).toNat + entriesSum (entriesLowest xs e) xs ∧
      Elixir.Money.Arithmetic.«sum_monies/2» (appendMonies c xs tail) (moneyTerm c t k e o) =
        Elixir.Money.Arithmetic.«sum_monies/2» tail
          (moneyTerm c t' k' (entriesLowest xs e) (entriesLast xs o))
  | [], tail, t, k, e, o, _, signed, nonneg, _, _ =>
    ⟨t, k, signed, nonneg, by simp [entriesLowest, entriesSum],
      by simp [appendMonies, entriesLowest, entriesLast]⟩
  | x :: xs, tail, t, k, e, o, valid, signed, nonneg, low, high => by
    have valid_x := valid x (by simp)
    obtain ⟨t1, added, signed1, product⟩ :=
      add_money_eval c t k e o signed nonneg low high x valid_x
    obtain ⟨_, _, low_x, high_x⟩ := valid_x
    obtain ⟨t', k', signed', nonneg', value, rest⟩ :=
      sum_monies_append c xs tail t1 (stepSum t k e x).natAbs (min e x.2.2.1) x.2.2.2
        (fun y member => valid y (by simp [member])) signed1 (by omega) (by omega) (by omega)
    have swap : min x.2.2.1 e = min e x.2.2.1 := Int.min_comm _ _
    have below := entries_lowest_le xs (min e x.2.2.1)
    refine ⟨t', k', signed', nonneg', ?_, ?_⟩
    · simp only [entriesLowest, entriesSum, swap]
      rw [value, product]
      have power_e : (10 : Int) ^ (e - min e x.2.2.1).toNat *
          10 ^ (min e x.2.2.1 - entriesLowest xs (min e x.2.2.1)).toNat =
          10 ^ (e - entriesLowest xs (min e x.2.2.1)).toNat := by
        rw [pow_ten_mul _ _ (by omega) (by omega)]
        congr 2
        omega
      have power_x : (10 : Int) ^ (x.2.2.1 - min e x.2.2.1).toNat *
          10 ^ (min e x.2.2.1 - entriesLowest xs (min e x.2.2.1)).toNat =
          10 ^ (x.2.2.1 - entriesLowest xs (min e x.2.2.1)).toNat := by
        rw [pow_ten_mul _ _ (by omega) (by omega)]
        congr 2
        omega
      simp only [stepSum, Int.add_mul, Int.mul_assoc, power_e, power_x, Int.add_assoc]
    · simp [appendMonies, Elixir.Money.Arithmetic.«sum_monies/2», added, rest, entriesLowest,
        entriesLast, swap]

theorem money_struct_key (c : Term) (s k e : Int) (o : Term) :
    Term.getMapKeys [.atom "__struct__"] (moneyTerm c s k e o) = [.atom "Elixir.Money"] := by
  simp [Term.getMapKeys, moneyTerm]

theorem money_keys (c : Term) (s k e : Int) (o : Term) :
    Term.getMapKeys [.atom "__struct__", .atom "amount", .atom "currency", .atom "format_options"]
      (moneyTerm c s k e o) = [.atom "Elixir.Money", decimalTerm s k e, c, o] := by
  simp [Term.getMapKeys, moneyTerm]

/-- `sum_money/1` sums monies of one currency with finite amounts in range. -/
theorem sum_money_eval (c : Term) (x : Entry) (xs : List Entry) (valid : ∀ y ∈ x :: xs, y.valid) :
    ∃ t' k', (t' = 1 ∨ t' = -1) ∧ 0 ≤ k' ∧
      t' * k' = x.1 * x.2.1 * 10 ^ (x.2.2.1 - entriesLowest xs x.2.2.1).toNat +
        entriesSum (entriesLowest xs x.2.2.1) xs ∧
      Elixir.Money.Arithmetic.«sum_money/1» (appendMonies c (x :: xs) .nil) =
        .ok (.tuple #[.atom "ok",
          moneyTerm c t' k' (entriesLowest xs x.2.2.1) (entriesLast xs x.2.2.2)]) := by
  obtain ⟨signed, nonneg, low, high⟩ := valid x (by simp)
  obtain ⟨t', k', signed', nonneg', value, folded⟩ :=
    sum_monies_append c xs .nil x.1 x.2.1 x.2.2.1 x.2.2.2
      (fun y member => valid y (by simp [member])) signed nonneg low high
  refine ⟨t', k', signed', nonneg', value, ?_⟩
  unfold Elixir.Money.Arithmetic.«sum_money/1»
  simp only [appendMonies, money_struct_key]
  rw [folded]
  simp [Elixir.Money.Arithmetic.«sum_monies/2»]

/-- `sum_money/1` refuses a money of another currency after monies of one
currency with finite amounts in range, whatever follows it. -/
theorem sum_money_refuses (c other amount options after : Term)
    (unequal : Erlang.erlang.«/=/2» c other = .ok Term.true) (x : Entry) (xs : List Entry)
    (valid : ∀ y ∈ x :: xs, y.valid) :
    Elixir.Money.Arithmetic.«sum_money/1» (appendMonies c (x :: xs) (.cons
        (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "currency", other),
          (.atom "amount", amount), (.atom "format_options", options)]) after)) =
      .ok (.tuple #[.atom "error", .tuple #[.atom "different_currencies", c, other]]) := by
  obtain ⟨signed, nonneg, low, high⟩ := valid x (by simp)
  obtain ⟨t', k', _, _, _, folded⟩ :=
    sum_monies_append c xs (.cons
        (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "currency", other),
          (.atom "amount", amount), (.atom "format_options", options)]) after)
      x.1 x.2.1 x.2.2.1 x.2.2.2 (fun y member => valid y (by simp [member])) signed nonneg low high
  have operands : Elixir.Money.Arithmetic.«money_operands/2»
      (moneyTerm c t' k' (entriesLowest xs x.2.2.1) (entriesLast xs x.2.2.2))
      (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "currency", other),
        (.atom "amount", amount), (.atom "format_options", options)]) =
      .ok (.tuple #[.atom "error", .tuple #[.atom "different_currencies", c, other]]) := by
    unfold Elixir.Money.Arithmetic.«money_operands/2»
    simp [moneyTerm, Term.getMapKeys, unequal]
  unfold Elixir.Money.Arithmetic.«sum_money/1»
  simp only [appendMonies, money_struct_key]
  rw [folded]
  simp [Elixir.Money.Arithmetic.«sum_monies/2», Elixir.Money.Arithmetic.«add_money/2», operands]

end Elixir.Money.RoundingLawsTest
