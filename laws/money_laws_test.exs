defmodule MoneyLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  # The order of two integers, written without Decimal, against which
  # `Money.compare/2` is stated.
  def integer_order(left, right) when left < right do
    :lt
  end

  def integer_order(left, right) when left > right do
    :gt
  end

  def integer_order(_left, _right) do
    :eq
  end

  # A money built as a struct, so the law needs no currency data: building
  # it with `Money.new/2` reads the currency from Localize, which a law
  # cannot reach.
  def money(currency, amount) do
    %Money{currency: currency, amount: Decimal.new(amount)}
  end

  # The setup spike of plans/formal-verification.md. `Money.compare/2` on
  # two monies of one currency is `Decimal.compare/2` on their amounts;
  # its error clause, for two currencies, formats a message with
  # `inspect/1`, which these inputs never reach.
  @compare_fixpoint ~LEAN"""
  partial_fixpoint monotonicity by
    intro f g h
    simp only [«decimal/1», Lynx.Except.cutoff_eq, Lynx.Except.error_bind]
    exact Lean.Order.PartialOrder.rel_refl
  """

  laws "compare" do
    cutoff &Decimal.decimal/1
    cutoff &Decimal.do_handle_error/4
    cutoff &Decimal.Error.exception/1
    cutoff &Decimal.parse/2
    cutoff &Decimal.pow10/1
    cutoff &Decimal.strip_trailing_zeros/2
    cutoff &Decimal.integer_decimal_digit_count/1
    cutoff &ArgumentError.exception/1
    cutoff &Kernel.inspect/1
    termination_suffix &Decimal.compare/2, @compare_fixpoint

    law integer_compare(currency, left, right),
      requires: is_atom(currency) and is_integer(left) and is_integer(right),
      ensures:
        Money.compare(money(currency, left), money(currency, right)) ===
          integer_order(left, right),
      proof: ~LEAN"""
      cases currency <;> cases left <;> cases right <;>
        simp [«integer_compare:requires/3»] at requires
      rename_i name a b
      have created (n : Int) : Elixir.Decimal.«new/1» (.integer n) = .ok (.map [
          (.atom "__struct__", .atom "Elixir.Decimal"), (.atom "exp", .integer 0),
          (.atom "sign", .integer (if n < 0 then -1 else 1)),
          (.atom "coef", .integer (if n < 0 then -n else n))]) := by
        by_cases negative : n < 0 <;>
          simp [Elixir.Decimal.«new/1», Erlang.erlang.«</2», Int.compare_eq_lt,
            Erlang.erlang.«abs/1», Lynx.Term.getMapKeys, negative] <;> omega
      have compared (x y : Lynx.Term) :
          Elixir.Money.«compare/2»
              (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "format_options", .nil),
                (.atom "currency", .atom name), (.atom "amount", x)])
              (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "format_options", .nil),
                (.atom "currency", .atom name), (.atom "amount", y)]) =
            Elixir.Decimal.«compare/2» x y := by
        simp [Elixir.Money.«compare/2», Lynx.Term.getMapKeys, Erlang.erlang.«=:=/2»]
      simp only [«integer_compare:ensures/3», «money/2», created, Lynx.Except.ok_bind,
        pure_bind, compared]
      rw [Elixir.Decimal.«compare/2».eq_def]
      rcases Int.lt_trichotomy a 0 with ha | ha | ha <;>
        rcases Int.lt_trichotomy b 0 with hb | hb | hb <;>
        (try have ha0 : a ≠ 0 := by omega) <;>
        (try have hb0 : b ≠ 0 := by omega) <;>
        (try have ha1 : ¬ a < 0 := by omega) <;>
        (try have hb1 : ¬ b < 0 := by omega) <;>
        (try have ha2 : ¬ 0 < a := by omega) <;>
        (try have hb2 : ¬ 0 < b := by omega) <;>
        simp [Lynx.Term.getMapKeys, «integer_order/2», Erlang.erlang.«=:=/2»,
          Erlang.erlang.«</2», Erlang.erlang.«>/2», Int.compare_eq_lt, Int.compare_eq_gt,
          Ordering.isLT_iff_eq_lt, Ordering.isGT_iff_eq_gt, *]
      all_goals
        by_cases lt : a < b <;> by_cases gt : b < a <;>
          first | omega | simp [lt, gt, show b = a ↔ ¬ a < b ∧ ¬ b < a by omega]
      """
  end

  # R6 of plans/formal-verification.md: `Money.round/2` returns a digital
  # token unchanged, whatever its amount and options, since tokens carry
  # no rounding data. The other clauses of `round/2` read currency data
  # from Localize and format errors with `inspect/1` and `to_string/1`,
  # none of which a law can reach, so they are cut off; the token clause
  # comes first and calls none of them.
  laws "round" do
    cutoff &Kernel.inspect/1
    cutoff &Keyword.keyword?/1
    cutoff &Money.Currency.currency_for_code/1
    cutoff &String.Chars.to_string/1
    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    termination_suffix &Money.Rounding.below_power_of_ten?/2, ~LEAN"partial_fixpoint"

    law round_returns_tokens(token, amount, options),
      requires: is_binary(token) and byte_size(token) == 9,
      ensures:
        Money.round(%Money{currency: token, amount: amount}, options) ===
          %Money{currency: token, amount: amount},
      proof: ~LEAN"""
      simp only [«round_returns_tokens:requires/3»] at requires
      simp [«round_returns_tokens:ensures/3», Elixir.Money.«round/2», Lynx.Term.getMapKeys,
        requires]
      """
  end
end
