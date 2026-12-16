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
  # two monies of one currency compares their amounts with
  # `Money.Arithmetic.compare_money/2`; its error clauses format messages
  # with `inspect/1` and `Exception.message/1`, which these inputs never
  # reach.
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
    cutoff &String.Chars.to_string/1
    cutoff &Exception.message/1
    termination_suffix &Decimal.compare/2, @compare_fixpoint
    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"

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
      have power : Elixir.Integer.«pow/2» (.integer 10) (.integer 0) = .ok (.integer 1) := by
        have base : Elixir.Kernel.«integer_pow/3» (.integer 10) (.integer 1) (.integer 0) =
            .ok (.integer 1) := by
          rw [Elixir.Kernel.«integer_pow/3».eq_def]
          simp
        simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso,
          Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«</2», base]
      have same : Erlang.erlang.«/=/2» (.atom name) (.atom name) = .ok Lynx.Term.false := by
        have equal := Erlang.erlang.«==/2_self» (.atom name)
        simp only [Erlang.erlang.«==/2»] at equal
        simp only [Erlang.erlang.«/=/2»]
        split <;> simp_all [Lynx.Term.true, Lynx.Term.false]
      rcases Int.lt_trichotomy a 0 with ha | ha | ha <;>
        rcases Int.lt_trichotomy b 0 with hb | hb | hb <;>
        (try have ha1 : a ≤ 0 := by omega) <;>
        (try have hb1 : b ≤ 0 := by omega) <;>
        (try have ha2 : ¬ a < 0 := by omega) <;>
        (try have hb2 : ¬ b < 0 := by omega) <;>
        (try have ha3 : 0 ≤ a := by omega) <;>
        (try have hb3 : 0 ≤ b := by omega) <;>
        simp [«integer_compare:ensures/3», «money/2», Elixir.Money.«compare/2»,
          Elixir.Money.Arithmetic.«compare_money/2», Elixir.Money.Arithmetic.«money_operands/2»,
          Elixir.Money.Arithmetic.«compare/2», Elixir.Money.Arithmetic.«check_operand/1»,
          Elixir.Money.Arithmetic.«signed_coef/2», Elixir.Money.Arithmetic.«order/2»,
          «integer_order/2», Lynx.Term.getMapKeys, Erlang.erlang.«and/2», *]
      all_goals
        by_cases lt : a < b <;> by_cases gt : b < a <;> simp [lt, gt]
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
