defmodule EigenCli do
  @moduledoc """
  Command-line interface.

  Usage:

      eigen <op> <a> [b]
      eigen scale <scalar> <a>

  where matrices `a`/`b` are literals such as `"1,2;3,4"` (rows separated
  by `;`, entries by `,`) and `<op>` is one of
  `add sub mul scale transpose det inverse`.

  Prints the resulting matrix literal on stdout. `det` prints as a 1x1
  literal. On error, prints `error: ...` to stderr and halts with exit
  code 1; on bad usage, prints usage to stderr and halts with code 2.
  """

  @usage "usage: eigen <op> <a> [b] | eigen scale <scalar> <a> " <>
           "(ops: add sub mul scale transpose det inverse; matrices look like \"1,2;3,4\")"

  def main(argv) do
    IO.puts(dispatch(argv))
  rescue
    e in ArgumentError ->
      IO.puts(:stderr, "error: #{Exception.message(e)}")
      System.halt(1)
  end

  defp dispatch(["scale", scalar_str, a_str]) do
    scalar = parse_scalar!(scalar_str)
    a = Eigen.parse_literal(a_str)
    Eigen.format(Eigen.scale(a, scalar))
  end

  defp dispatch(["add", a_str, b_str]) do
    Eigen.format(Eigen.add(Eigen.parse_literal(a_str), Eigen.parse_literal(b_str)))
  end

  defp dispatch(["sub", a_str, b_str]) do
    Eigen.format(Eigen.sub(Eigen.parse_literal(a_str), Eigen.parse_literal(b_str)))
  end

  defp dispatch(["mul", a_str, b_str]) do
    Eigen.format(Eigen.mul(Eigen.parse_literal(a_str), Eigen.parse_literal(b_str)))
  end

  defp dispatch(["transpose", a_str]) do
    Eigen.format(Eigen.transpose(Eigen.parse_literal(a_str)))
  end

  defp dispatch(["det", a_str]) do
    value = Eigen.det(Eigen.parse_literal(a_str))
    Eigen.format(%Eigen{rows: 1, cols: 1, data: [value]})
  end

  defp dispatch(["inverse", a_str]) do
    Eigen.format(Eigen.inverse(Eigen.parse_literal(a_str)))
  end

  defp dispatch(_argv) do
    IO.puts(:stderr, @usage)
    System.halt(2)
  end

  defp parse_scalar!(string) do
    case Float.parse(string) do
      {value, ""} ->
        value

      _ ->
        raise ArgumentError, "invalid scalar: #{inspect(string)}"
    end
  end
end
