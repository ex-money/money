module

public import Elixir.Money.RoundingLawsTest
public import SplittingLemmas

@[expose] public section

/-!
Lemmas for the spreading law S5 of the group "rounding" of
`Money.RoundingLawsTest`, about `Money.Rounding.spread_decimal/5`.

A list of portions the law accepts is a list of maps with the Decimal keys.
`lowest_exponent/2` finds their lowest exponent, `scale_portions/2` writes each
as an integer at it, and `prior_sums/1` gives their total and the sums before
each portion but the first. `spread_units/6` subtracts one share from what
remains for each of those sums and gives the first portion what is left, so the
shares add up to the rounded amount in units whatever each share is.
-/

open Lynx
open Elixir.Money.Rounding

namespace Elixir.Money.RoundingLawsTest

/-- A portion: a term, its sign, coefficient and exponent. -/
abbrev Portion := Term × Int × Int × Int

/-- A portion the law accepts: a map with the Decimal keys, a sign of one, a
non-negative coefficient and an exponent from -6176 to 6144. -/
def Portion.valid (q : Portion) : Prop :=
  Term.getMapKeys [.atom "__struct__", .atom "coef", .atom "exp", .atom "sign"] q.1 =
      [.atom "Elixir.Decimal", .integer q.2.2.1, .integer q.2.2.2, .integer q.2.1] ∧
    (q.2.1 = 1 ∨ q.2.1 = -1) ∧ 0 ≤ q.2.2.1 ∧ -6176 ≤ q.2.2.2 ∧ q.2.2.2 ≤ 6144

/-- The terms of a list of portions, as an Elixir list. -/
def portionTerms (qs : List Portion) : Term := Term.list (qs.map (·.1))

theorem tryWith_true {C : Except Exception Term}
    (h : Lynx.Except.tryWith C (fun value => pure value)
      (fun _ => pure (.atom "false")) = .ok (.atom "true")) :
    C = .ok (.atom "true") := by
  cases C with
  | ok value => simpa [Lynx.Except.tryWith] using h
  | error exception =>
    cases exception <;> simp [Lynx.Except.tryWith] at h

theorem exact_true {v : Term}
    (h : Erlang.erlang.«=:=/2» v (.atom "true") = .ok (.atom "true")) : v = .atom "true" := by
  cases v <;> simp_all [Erlang.erlang.«=:=/2», Term.false, Term.true]

/-- A protected computation whose handler returns `false` returned `true`
through its continuation. -/
theorem tryWith_next {G : Except Exception Term} {next : Term → Except Exception Term}
    (h : Lynx.Except.tryWith G next (fun _ => pure (.atom "false")) = .ok (.atom "true")) :
    ∃ v, G = .ok v ∧ next v = .ok (.atom "true") := by
  cases G with
  | ok v => exact ⟨v, rfl, h⟩
  | error exception => cases exception <;> simp [Lynx.Except.tryWith] at h

/-- The guard of `portions?/1`, and of `lowest_exponent/2`, on a portion's keys. -/
theorem portion_guard {c e s : Term}
    (h : (do
        let v ← Lynx.Except.andAlso (Except.ok (Term.isMember s [.integer 1, .integer (-1)]))
          (Lynx.Except.andAlso (Erlang.erlang.«is_integer/1» c)
            (Lynx.Except.andAlso (Erlang.erlang.«>=/2» c (.integer 0))
              (Lynx.Except.andAlso (Erlang.erlang.«is_integer/1» e)
                (Lynx.Except.andAlso (Erlang.erlang.«>=/2» e (.integer (-6176)))
                  (Erlang.erlang.«=</2» e (.integer 6144))))))
        Erlang.erlang.«=:=/2» v (.atom "true")) = .ok (.atom "true")) :
    ∃ s' c' e', s = .integer s' ∧ c = .integer c' ∧ e = .integer e' ∧
      (s' = 1 ∨ s' = -1) ∧ 0 ≤ c' ∧ -6176 ≤ e' ∧ e' ≤ 6144 := by
  rw [Lynx.Except.bind_eq_ok] at h
  obtain ⟨v, conditions, strict⟩ := h
  have := exact_true strict
  subst this
  simp only [Lynx.Except.andAlso_eq_true] at conditions
  obtain ⟨signed, ci, cn, ei, ea, eb⟩ := conditions
  obtain ⟨c', rfl⟩ := integer_of ci
  obtain ⟨e', rfl⟩ := integer_of ei
  rcases sign_of signed with rfl | rfl
  · exact ⟨1, c', e', rfl, rfl, rfl, by simp, ge_of cn, ge_of ea, le_of eb⟩
  · exact ⟨-1, c', e', rfl, rfl, rfl, by simp, ge_of cn, ge_of ea, le_of eb⟩

/-- A list `portions?/1` accepts is a list of valid portions. -/
theorem portions_of : (p : Term) → «portions?/1» p = .ok (.atom "true") →
    ∃ qs : List Portion, p = portionTerms qs ∧ ∀ q ∈ qs, q.valid
  | .nil, _ => ⟨[], rfl, by simp⟩
  | .cons x rest, h => by
    simp only [«portions?/1»] at h
    split at h
    · rename_i c e s keys
      simp only [Lynx.Except.guard_eq] at h
      obtain ⟨v, inner, chosen⟩ := tryWith_next h
      split at chosen
      · obtain ⟨s', c', e', rfl, rfl, rfl, signed, nonneg, low, high⟩ :=
          portion_guard (tryWith_true inner)
        obtain ⟨qs, rfl, valid⟩ := portions_of rest chosen
        refine ⟨(x, s', c', e') :: qs, rfl, ?_⟩
        intro q member
        simp only [List.mem_cons] at member
        rcases member with rfl | member
        · exact ⟨keys, signed, nonneg, low, high⟩
        · exact valid q member
      · simp at chosen
    · simp at h
  | .integer _, h => by simp [«portions?/1»] at h
  | .float _, h => by simp [«portions?/1»] at h
  | .atom _, h => by simp [«portions?/1»] at h
  | .reference _, h => by simp [«portions?/1»] at h
  | .function .., h => by simp [«portions?/1»] at h
  | .pid _, h => by simp [«portions?/1»] at h
  | .tuple _, h => by simp [«portions?/1»] at h
  | .map _, h => by simp [«portions?/1»] at h
  | .bitstring .., h => by simp [«portions?/1»] at h

/-- The lowest exponent `lowest_exponent/2` finds. -/
def lowestOf : List Portion → Int → Int
  | [], lo => lo
  | q :: qs, lo => lowestOf qs (min q.2.2.2 lo)

theorem lowest_eval : ∀ (qs : List Portion) (lo : Int), (∀ q ∈ qs, q.valid) →
    «lowest_exponent/2» (portionTerms qs) (.integer lo) =
      .ok (.tuple #[.atom "ok", .integer (lowestOf qs lo)])
  | [], lo, _ => by simp [portionTerms, «lowest_exponent/2», lowestOf]
  | (x, s, c, e) :: qs, lo, valid => by
    obtain ⟨keys, signed, nonneg, low, high⟩ := valid (x, s, c, e) (by simp)
    have rest := lowest_eval qs (min e lo) (fun q member => valid q (by simp [member]))
    simp only [portionTerms] at rest
    rcases signed with rfl | rfl <;>
      simp [portionTerms, «lowest_exponent/2», lowestOf, keys, nonneg, low, high, rest]

theorem lowest_le : ∀ (qs : List Portion) (lo : Int), lowestOf qs lo ≤ lo
  | [], _ => by simp [lowestOf]
  | q :: qs, lo => by
    have := lowest_le qs (min q.2.2.2 lo)
    simp only [lowestOf]
    omega

theorem lowest_le_exp : ∀ (qs : List Portion) (lo : Int), ∀ q ∈ qs, lowestOf qs lo ≤ q.2.2.2
  | [], _, _, member => by simp at member
  | p :: qs, lo, q, member => by
    simp only [List.mem_cons] at member
    simp only [lowestOf]
    rcases member with rfl | member
    · have := lowest_le qs (min q.2.2.2 lo)
      omega
    · exact lowest_le_exp qs _ q member

theorem lowest_ge : ∀ (qs : List Portion) (lo : Int), (∀ q ∈ qs, q.valid) → -6176 ≤ lo →
    -6176 ≤ lowestOf qs lo
  | [], _, _, h => by simpa [lowestOf] using h
  | q :: qs, lo, valid, h => by
    have low := (valid q (by simp)).2.2.2.1
    simp only [lowestOf]
    exact lowest_ge qs _ (fun p member => valid p (by simp [member])) (by omega)

/-- An Elixir list of integers. -/
def ints (ns : List Int) : Term := Term.list (ns.map .integer)

/-- A portion as an integer at exponent `lo`. -/
def scaleOf (lo : Int) (q : Portion) : Int := q.2.1 * q.2.2.1 * 10 ^ (q.2.2.2 - lo).toNat

theorem scale_eval : ∀ (qs : List Portion) (lo : Int), (∀ q ∈ qs, q.valid ∧ lo ≤ q.2.2.2) →
    «scale_portions/2» (portionTerms qs) (.integer lo) = .ok (ints (qs.map (scaleOf lo)))
  | [], lo, _ => by simp [portionTerms, ints, «scale_portions/2»]
  | (x, s, c, e) :: qs, lo, valid => by
    obtain ⟨⟨keys, -⟩, above⟩ := valid (x, s, c, e) (by simp)
    have rest := scale_eval qs lo (fun q member => valid q (by simp [member]))
    simp only [portionTerms, ints] at rest
    have above : lo ≤ e := above
    have power := pow_ten (e - lo) (by omega)
    simp [portionTerms, ints, «scale_portions/2», keys, rest, power, scaleOf]

/-- The total and the sums before each portion `prior_sums/3` gives. -/
def priorsOf : List Int → Int → List Int → Int × List Int
  | [], sum, acc => (sum, acc)
  | n :: ns, sum, acc => priorsOf ns (sum + n) (sum :: acc)

theorem prior_sums_eval : ∀ (ns : List Int) (sum : Int) (acc : List Int),
    «prior_sums/3» (ints ns) (.integer sum) (ints acc) =
      .ok (.tuple #[.integer (priorsOf ns sum acc).1, ints (priorsOf ns sum acc).2])
  | [], sum, acc => by simp [ints, «prior_sums/3», priorsOf]
  | n :: ns, sum, acc => by
    have rest := prior_sums_eval ns (sum + n) (sum :: acc)
    simp only [ints, List.map_cons] at rest
    simp [ints, «prior_sums/3», priorsOf, rest]

theorem priors_total : ∀ (ns : List Int) (sum : Int) (acc : List Int),
    (priorsOf ns sum acc).1 = sum + ns.sum
  | [], _, _ => by simp [priorsOf]
  | n :: ns, sum, acc => by
    simp only [priorsOf, priors_total ns, List.sum_cons]
    omega

theorem priors_length : ∀ (ns : List Int) (sum : Int) (acc : List Int),
    (priorsOf ns sum acc).2.length = ns.length + acc.length
  | [], _, _ => by simp [priorsOf]
  | n :: ns, sum, acc => by
    simp only [priorsOf, priors_length ns, List.length_cons]
    omega

/-- `numerator / denominator` rounded as `round_ratio/3` rounds it. -/
def ratio (mode : String) (a b : Int) : Int :=
  let sign : Int := if a * b < 0 then -1 else 1
  let q : Int := (a.natAbs : Int) / (b.natAbs : Int)
  sign * (q + away mode sign q (2 * ((a.natAbs : Int) % (b.natAbs : Int))) (b.natAbs : Int))

theorem round_ratio_eval (mode : String) (named : mode ∈ modes) (a b : Int) (nonzero : b ≠ 0) :
    «round_ratio/3» (.integer a) (.integer b) (.atom mode) = .ok (.integer (ratio mode a b)) := by
  have divisor : (b.natAbs : Int) ≠ 0 := by omega
  have magnitude : (0 : Int) ≤ (a.natAbs : Int) := by omega
  have divided := Erlang.erlang.«div/2_nonneg» _ _ magnitude divisor
  have remaindered := Erlang.erlang.«rem/2_nonneg» _ _ magnitude divisor
  have moved := increments_away_eval mode named
  by_cases negative : a * b < 0 <;>
    simp [«round_ratio/3», Erlang.erlang.«abs/1», divided, remaindered, moved, ratio, negative]

/-- The shares in units `spread_units/6` gives. -/
def unitsOf (mode : String) : List Int → Int → Int → Int → List Int → List Int
  | [], _, _, r, acc => r :: acc
  | p :: ps, u, T, r, acc =>
    unitsOf mode ps u T (r - ratio mode (r * T - u * p) T) (ratio mode (r * T - u * p) T :: acc)

theorem spread_units_eval (mode : String) (named : mode ∈ modes) (u T : Int) (nonzero : T ≠ 0) :
    ∀ (ps : List Int) (r : Int) (acc : List Int),
    «spread_units/6» (ints ps) (.integer u) (.integer T) (.integer r) (.atom mode) (ints acc) =
      .ok (ints (unitsOf mode ps u T r acc))
  | [], r, acc => by simp [ints, «spread_units/6», unitsOf]
  | p :: ps, r, acc => by
    have rounded := round_ratio_eval mode named (r * T - u * p) T nonzero
    have rest := spread_units_eval mode named u T nonzero ps (r - ratio mode (r * T - u * p) T)
      (ratio mode (r * T - u * p) T :: acc)
    simp only [ints, List.map_cons] at rest
    simp [ints, «spread_units/6», unitsOf, rounded, rest]

theorem units_sum (mode : String) : ∀ (ps : List Int) (u T r : Int) (acc : List Int),
    (unitsOf mode ps u T r acc).sum = r + acc.sum
  | [], _, _, _, _ => by simp [unitsOf]
  | p :: ps, u, T, r, acc => by
    simp only [unitsOf, units_sum mode ps, List.sum_cons]
    omega

theorem units_length (mode : String) : ∀ (ps : List Int) (u T r : Int) (acc : List Int),
    (unitsOf mode ps u T r acc).length = ps.length + 1 + acc.length
  | [], _, _, _, _ => by simp [unitsOf]; omega
  | p :: ps, u, T, r, acc => by
    simp only [unitsOf, units_length mode ps, List.length_cons]
    omega

/-- A share in units as the decimal `unit_decimals/3` gives. -/
def shareTerm (d i n : Int) : Term :=
  if n < 0 then decimalTerm (-1) (-n * i) (-d) else decimalTerm 1 (n * i) (-d)

theorem unit_decimals_eval (d i : Int) : ∀ ns : List Int,
    «unit_decimals/3» (ints ns) (.integer d) (.integer i) = .ok (Term.list (ns.map (shareTerm d i)))
  | [] => by simp [ints, «unit_decimals/3»]
  | n :: ns => by
    have rest := unit_decimals_eval d i ns
    simp only [ints] at rest
    by_cases negative : n < 0 <;>
      simp [ints, «unit_decimals/3», shareTerm, decimalTerm, rest, negative]

/-! The law's specifications on those lists. -/

theorem same_length_eval : ∀ (as bs : List Term), as.length = bs.length →
    «same_length?/2» (Term.list as) (Term.list bs) = .ok (.atom "true")
  | [], [], _ => by simp [«same_length?/2»]
  | a :: as, b :: bs, h => by
    have rest := same_length_eval as bs (by simpa using h)
    simp [«same_length?/2», rest]
  | [], _ :: _, h => by simp at h
  | _ :: _, [], h => by simp at h

theorem shares_shaped_eval (d i : Int) (positive : 0 < i) : ∀ ns : List Int,
    «shares_shaped?/3» (Term.list (ns.map (shareTerm d i))) (.integer d) (.integer i) =
      .ok (.atom "true")
  | [] => by simp [«shares_shaped?/3»]
  | n :: ns => by
    have rest := shares_shaped_eval d i positive ns
    have nonzero : i ≠ 0 := by omega
    by_cases negative : n < 0
    · have nonneg : 0 ≤ -n * i := Int.mul_nonneg (by omega) (by omega)
      have multiple : -n * i % i = 0 := Int.mul_emod_left _ _
      have remaindered := Erlang.erlang.«rem/2_nonneg» _ _ nonneg nonzero
      simp [«shares_shaped?/3», shareTerm, decimalTerm, Term.getMapKeys, negative, rest, nonneg,
        multiple, remaindered]
    · have nonneg : 0 ≤ n * i := Int.mul_nonneg (by omega) (by omega)
      have multiple : n * i % i = 0 := Int.mul_emod_left _ _
      have remaindered := Erlang.erlang.«rem/2_nonneg» _ _ nonneg nonzero
      simp [«shares_shaped?/3», shareTerm, decimalTerm, Term.getMapKeys, negative, rest, nonneg,
        multiple, remaindered]

theorem share_sum_eval (d i : Int) : ∀ ns : List Int,
    «share_sum/1» (Term.list (ns.map (shareTerm d i))) = .ok (.integer (i * ns.sum))
  | [] => by simp [«share_sum/1»]
  | n :: ns => by
    have rest := share_sum_eval d i ns
    by_cases negative : n < 0 <;>
      simp [«share_sum/1», shareTerm, decimalTerm, Term.getMapKeys, negative, rest, Int.mul_add,
        Int.mul_comm, Int.mul_neg]

theorem portion_sum_eval : ∀ qs : List Portion, (∀ q ∈ qs, q.valid) →
    «portion_sum/1» (portionTerms qs) = .ok (.integer (qs.map (scaleOf (-6176))).sum)
  | [], _ => by simp [portionTerms, «portion_sum/1»]
  | (x, s, c, e) :: qs, valid => by
    obtain ⟨keys, -, -, low, -⟩ := valid (x, s, c, e) (by simp)
    have rest := portion_sum_eval qs (fun q member => valid q (by simp [member]))
    simp only [portionTerms] at rest
    have value := value_at_eval s c e (-6176) low
    simp [portionTerms, «portion_sum/1», keys, rest, value, scaleOf]

/-- The sum at exponent -6176 is the sum at a lower bound of the exponents, scaled. -/
theorem scale_sum (lo : Int) (low : -6176 ≤ lo) : ∀ qs : List Portion, (∀ q ∈ qs, lo ≤ q.2.2.2) →
    (qs.map (scaleOf (-6176))).sum = (qs.map (scaleOf lo)).sum * 10 ^ (lo + 6176).toNat
  | [], _ => by simp
  | (x, s, c, e) :: qs, above => by
    have rest := scale_sum lo low qs (fun q member => above q (by simp [member]))
    have high : lo ≤ e := above (x, s, c, e) (by simp)
    have split : (e - -6176).toNat = (e - lo).toNat + (lo + 6176).toNat := by omega
    simp only [List.map_cons, List.sum_cons, rest, scaleOf, split, Int.pow_add, Int.add_mul,
      Int.mul_assoc]

/-! `spread_decimal/5` on a finite amount and valid portions. -/

/-- The shares in units: `prior_sums/1` of the scaled portions, spread from the
rounded amount in units. -/
def spreadUnits (mode : String) (s c e d i : Int) (q : Portion) (qs : List Portion) : List Int :=
  let lo := lowestOf (q :: qs) 6144
  let sums := priorsOf (qs.map (scaleOf lo)) (scaleOf lo q) []
  let units := s * (roundedCoef mode s c e d i / i)
  unitsOf mode sums.2 units sums.1 units []

theorem spread_decimal_eval (mode : String) (named : mode ∈ modes) (s c e d i : Int)
    (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c) (bounded : e ≤ 6144) (digits : 0 ≤ d)
    (positive : 0 < i) (q : Portion) (qs : List Portion) (valid : ∀ p ∈ q :: qs, p.valid)
    (nonzero : ((q :: qs).map (scaleOf (lowestOf (q :: qs) 6144))).sum ≠ 0) :
    «spread_decimal/5» (decimalTerm s c e) (portionTerms (q :: qs)) (.integer d) (.integer i)
        (.atom mode) =
      .ok (.tuple #[.atom "ok", Term.list ((spreadUnits mode s c e d i q qs).map (shareTerm d i))]) := by
  have rounded := round_decimal_eval mode named s c e d i signed nonneg bounded digits positive
  have lowest := lowest_eval (q :: qs) 6144 valid
  have scaled := scale_eval (q :: qs) (lowestOf (q :: qs) 6144)
    (fun p member => ⟨valid p member, lowest_le_exp _ _ p member⟩)
  simp only [List.map_cons, ints] at scaled
  have total := priors_total (qs.map (scaleOf (lowestOf (q :: qs) 6144)))
    (scaleOf (lowestOf (q :: qs) 6144) q) []
  have sums := prior_sums_eval (qs.map (scaleOf (lowestOf (q :: qs) 6144)))
    (scaleOf (lowestOf (q :: qs) 6144) q) []
  simp only [ints, List.map_nil, List.map_map] at sums
  simp only [List.map_cons, List.sum_cons] at nonzero
  have whole : (priorsOf (qs.map (scaleOf (lowestOf (q :: qs) 6144)))
      (scaleOf (lowestOf (q :: qs) 6144) q) []).1 ≠ 0 := by omega
  have coef := rounded_nonneg mode s c e d i nonneg positive
  have divided := Erlang.erlang.«div/2_nonneg» _ _ coef (by omega : i ≠ 0)
  have units := spread_units_eval mode named (s * (roundedCoef mode s c e d i / i)) _ whole
  have decimals := unit_decimals_eval d i
  simp only [ints] at units decimals
  have keys : Term.getMapKeys [.atom "__struct__", .atom "coef", .atom "sign"]
      (.map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s),
        (.atom "coef", .integer (roundedCoef mode s c e d i)), (.atom "exp", .integer (-d))]) =
      [.atom "Elixir.Decimal", .integer (roundedCoef mode s c e d i), .integer s] := by
    simp [Term.getMapKeys]
  simp only [portionTerms, List.map_cons] at lowest scaled ⊢
  simp [«spread_decimal/5», decimal_keys_coef, rounded, lowest, scaled, sums, «prior_sums/1»,
    «spread_total/6», spreadUnits]
  split
  · rename_i zero
    simp at zero
    exact absurd zero whole
  · have shares := units (priorsOf (qs.map (scaleOf (lowestOf (q :: qs) 6144)))
      (scaleOf (lowestOf (q :: qs) 6144) q) []).2 (s * (roundedCoef mode s c e d i / i)) []
    simp only [List.map_nil] at shares
    simp [keys, divided, shares, decimals]
  done

/-- Portions whose exact sum is not zero have a non-zero sum at their lowest exponent. -/
theorem spread_nonzero (q : Portion) (qs : List Portion) (valid : ∀ p ∈ q :: qs, p.valid)
    (summed : ((q :: qs).map (scaleOf (-6176))).sum ≠ 0) :
    ((q :: qs).map (scaleOf (lowestOf (q :: qs) 6144))).sum ≠ 0 := by
  have low := lowest_ge (q :: qs) 6144 valid (by omega)
  have scaled := scale_sum (lowestOf (q :: qs) 6144) low (q :: qs) (lowest_le_exp _ _)
  intro zero
  rw [zero, Int.zero_mul] at scaled
  exact summed scaled

/-- S5 on the shares `spread_decimal_eval` gives: one for each portion, each
rounded, adding up to the rounded amount. -/
theorem spread_holds (mode : String) (s c e d i : Int) (positive : 0 < i) (q : Portion)
    (qs : List Portion) :
    «spread?/5» (.tuple #[.atom "ok", Term.list ((spreadUnits mode s c e d i q qs).map (shareTerm d i))])
        (.tuple #[.atom "ok", .map [(.atom "__struct__", .atom "Elixir.Decimal"),
          (.atom "sign", .integer s), (.atom "coef", .integer (roundedCoef mode s c e d i)),
          (.atom "exp", .integer (-d))]])
        (portionTerms (q :: qs)) (.integer d) (.integer i) = .ok (.atom "true") := by
  have lengths : ((spreadUnits mode s c e d i q qs).map (shareTerm d i)).length =
      ((q :: qs).map (·.1)).length := by
    simp [spreadUnits, units_length, priors_length]
  have same : «same_length?/2» (Term.list ((spreadUnits mode s c e d i q qs).map (shareTerm d i)))
      (portionTerms (q :: qs)) = .ok (.atom "true") := same_length_eval _ _ lengths
  have shaped := shares_shaped_eval d i positive (spreadUnits mode s c e d i q qs)
  have total := share_sum_eval d i (spreadUnits mode s c e d i q qs)
  have summed : (spreadUnits mode s c e d i q qs).sum = s * (roundedCoef mode s c e d i / i) := by
    simp [spreadUnits, units_sum]
  have divides : i ∣ roundedCoef mode s c e d i :=
    Int.dvd_of_emod_eq_zero (rounded_multiple mode s c e d i)
  have exact : i * (s * (roundedCoef mode s c e d i / i)) = s * roundedCoef mode s c e d i := by
    rw [Int.mul_left_comm, Int.mul_ediv_cancel' divides]
  have keys : Term.getMapKeys [.atom "__struct__", .atom "coef", .atom "sign"]
      (.map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s),
        (.atom "coef", .integer (roundedCoef mode s c e d i)), (.atom "exp", .integer (-d))]) =
      [.atom "Elixir.Decimal", .integer (roundedCoef mode s c e d i), .integer s] := by
    simp [Term.getMapKeys]
  simp [«spread?/5», keys, same, shaped, total, summed, exact]

/-! The errors of `spread_decimal/5`. -/

/-- Portions whose exact sum is zero sum to zero at their lowest exponent. -/
theorem spread_zero (q : Portion) (qs : List Portion) (valid : ∀ p ∈ q :: qs, p.valid)
    (summed : ((q :: qs).map (scaleOf (-6176))).sum = 0) :
    ((q :: qs).map (scaleOf (lowestOf (q :: qs) 6144))).sum = 0 := by
  have low := lowest_ge (q :: qs) 6144 valid (by omega)
  have scaled := scale_sum (lowestOf (q :: qs) 6144) low (q :: qs) (lowest_le_exp _ _)
  have power : (10 : Int) ^ (lowestOf (q :: qs) 6144 + 6176).toNat ≠ 0 :=
    Int.ne_of_gt (Int.pow_pos (by omega))
  rw [summed] at scaled
  rcases Int.mul_eq_zero.mp scaled.symm with zero | zero
  · exact zero
  · exact absurd zero power

/-- `spread_decimal/5` on valid portions whose sum is zero. -/
theorem spread_decimal_zero_eval (mode : String) (named : mode ∈ modes) (s c e d i : Int)
    (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c) (bounded : e ≤ 6144) (digits : 0 ≤ d)
    (positive : 0 < i) (q : Portion) (qs : List Portion) (valid : ∀ p ∈ q :: qs, p.valid)
    (zero : ((q :: qs).map (scaleOf (lowestOf (q :: qs) 6144))).sum = 0) :
    «spread_decimal/5» (decimalTerm s c e) (portionTerms (q :: qs)) (.integer d) (.integer i)
        (.atom mode) = .ok (.tuple #[.atom "error", .atom "zero_portions"]) := by
  have rounded := round_decimal_eval mode named s c e d i signed nonneg bounded digits positive
  have lowest := lowest_eval (q :: qs) 6144 valid
  have scaled := scale_eval (q :: qs) (lowestOf (q :: qs) 6144)
    (fun p member => ⟨valid p member, lowest_le_exp _ _ p member⟩)
  simp only [List.map_cons, ints] at scaled
  have total := priors_total (qs.map (scaleOf (lowestOf (q :: qs) 6144)))
    (scaleOf (lowestOf (q :: qs) 6144) q) []
  have sums := prior_sums_eval (qs.map (scaleOf (lowestOf (q :: qs) 6144)))
    (scaleOf (lowestOf (q :: qs) 6144) q) []
  simp only [ints, List.map_nil, List.map_map] at sums
  simp only [List.map_cons, List.sum_cons] at zero
  have whole : (priorsOf (qs.map (scaleOf (lowestOf (q :: qs) 6144)))
      (scaleOf (lowestOf (q :: qs) 6144) q) []).1 = 0 := by omega
  rw [whole] at sums
  simp only [portionTerms, List.map_cons] at lowest scaled ⊢
  simp [«spread_decimal/5», decimal_keys_coef, rounded, lowest, scaled, sums, «prior_sums/1»,
    «spread_total/6»]

/-- The terms of a list of portions followed by a tail. -/
def appendTerms (qs : List Portion) (tail : Term) : Term := qs.foldr (fun q rest => .cons q.1 rest) tail

theorem concat_eval : ∀ (qs : List Portion) (tail : Term),
    «concat/2» (portionTerms qs) tail = .ok (appendTerms qs tail)
  | [], tail => by simp [portionTerms, «concat/2», appendTerms]
  | q :: qs, tail => by
    have rest := concat_eval qs tail
    simp only [portionTerms, appendTerms] at rest
    simp [portionTerms, «concat/2», appendTerms, rest]

/-- `lowest_exponent/2` refuses valid portions followed by a finite decimal with an
exponent outside -6176 to 6144. -/
theorem lowest_refuses (bs bc be : Int) (signed : bs = 1 ∨ bs = -1) (nonneg : 0 ≤ bc)
    (outside : be < -6176 ∨ 6144 < be) (after : Term) :
    ∀ (qs : List Portion) (lo : Int), (∀ q ∈ qs, q.valid) →
    «lowest_exponent/2» (appendTerms qs (.cons (decimalTerm bs bc be) after)) (.integer lo) =
      .ok (.tuple #[.atom "error", .atom "exponent_out_of_range"])
  | [], lo, _ => by
    have keys := decimal_keys_all bs bc be
    have strict : Erlang.erlang.«=:=/2» (.atom "false") (.atom "true") = .ok (.atom "false") := by
      simp [Erlang.erlang.«=:=/2», Term.false]
    rcases outside with small | large
    · have below : ¬ (-6176 ≤ be) := by omega
      rcases signed with rfl | rfl <;>
        simp [appendTerms, «lowest_exponent/2», keys, nonneg, below, strict]
    · have above : ¬ (be ≤ 6144) := by omega
      have low : -6176 ≤ be := by omega
      rcases signed with rfl | rfl <;>
        simp [appendTerms, «lowest_exponent/2», keys, nonneg, above, low, strict]
  | (x, s, c, e) :: qs, lo, valid => by
    obtain ⟨keys, signed', nonneg', low, high⟩ := valid (x, s, c, e) (by simp)
    have rest := lowest_refuses bs bc be signed nonneg outside after qs (min e lo)
      (fun q member => valid q (by simp [member]))
    simp only [appendTerms] at rest
    rcases signed' with rfl | rfl <;>
      simp [appendTerms, «lowest_exponent/2», keys, nonneg', low, high, rest]

/-- `spread_decimal/5` refuses valid portions followed by a finite decimal with an
exponent outside -6176 to 6144, for a finite amount and valid arguments. -/
theorem spread_decimal_refuses (mode : String) (named : mode ∈ modes) (s c e d i : Int)
    (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c) (bounded : e ≤ 6144) (digits : 0 ≤ d)
    (positive : 0 < i) (bs bc be : Int) (bad_signed : bs = 1 ∨ bs = -1) (bad_nonneg : 0 ≤ bc)
    (outside : be < -6176 ∨ 6144 < be) (after : Term) (qs : List Portion)
    (valid : ∀ q ∈ qs, q.valid) :
    «spread_decimal/5» (decimalTerm s c e) (appendTerms qs (.cons (decimalTerm bs bc be) after))
        (.integer d) (.integer i) (.atom mode) =
      .ok (.tuple #[.atom "error", .atom "exponent_out_of_range"]) := by
  have rounded := round_decimal_eval mode named s c e d i signed nonneg bounded digits positive
  have refused := lowest_refuses bs bc be bad_signed bad_nonneg outside after qs 6144 valid
  cases qs with
  | nil =>
    simp only [appendTerms, List.foldr_nil] at refused ⊢
    simp [«spread_decimal/5», decimal_keys_coef, rounded, refused]
  | cons q qs =>
    simp only [appendTerms, List.foldr_cons] at refused ⊢
    simp [«spread_decimal/5», decimal_keys_coef, rounded, refused]

end Elixir.Money.RoundingLawsTest
