defmodule EigenVectorParser do
  @moduledoc """
  Test-only parser for the shared token-stream vectors in
  `tests/vectors.txt`. Comment lines (starting with `#`) are skipped.
  """

  def parse_file(path) do
    tokens =
      path
      |> File.read!()
      |> String.split("\n")
      |> Enum.reject(fn line -> String.trim_leading(line) |> String.starts_with?("#") end)
      |> Enum.join("\n")
      |> String.split()

    parse_cases(tokens, [])
  end

  defp parse_cases([], acc), do: Enum.reverse(acc)

  defp parse_cases(["case", name, op, status | rest], acc) do
    {tol, scalar, rest} = parse_opts(rest, 1.0e-9, nil)
    {a, rest} = parse_operand(rest, "a")
    {b, rest} = parse_optional_operand(rest, "b")
    {expect, rest} = parse_optional_operand(rest, "expect")

    rest =
      case rest do
        ["end" | tail] ->
          tail

        other ->
          raise "malformed vectors.txt: expected 'end' after case #{name}, got: #{inspect(List.first(other))}"
      end

    test_case = %{
      name: name,
      op: op,
      status: status,
      tol: tol,
      scalar: scalar,
      a: a,
      b: b,
      expect: expect
    }

    parse_cases(rest, [test_case | acc])
  end

  defp parse_opts(["tol=" <> value | rest], _tol, scalar) do
    parse_opts(rest, parse_float!(value), scalar)
  end

  defp parse_opts(["scalar=" <> value | rest], tol, _scalar) do
    parse_opts(rest, tol, parse_float!(value))
  end

  defp parse_opts(rest, tol, scalar), do: {tol, scalar, rest}

  defp parse_optional_operand([label | _] = tokens, label) do
    parse_operand(tokens, label)
  end

  defp parse_optional_operand(tokens, _label), do: {nil, tokens}

  defp parse_operand([label_str, rows_str, cols_str | rest], expected_label) do
    if label_str != expected_label do
      raise "malformed vectors.txt: expected operand label #{inspect(expected_label)}, got: #{inspect(label_str)}"
    end
    rows = String.to_integer(rows_str)
    cols = String.to_integer(cols_str)
    count = rows * cols
    {value_strs, rest} = Enum.split(rest, count)
    values = Enum.map(value_strs, &parse_float!/1)
    {{rows, cols, values}, rest}
  end

  defp parse_float!(string) do
    case Float.parse(string) do
      {value, ""} -> value
      _ -> raise "invalid float in vectors.txt: #{inspect(string)}"
    end
  end
end

defmodule EigenTest do
  use ExUnit.Case

  @vectors_path Path.expand("../../../tests/vectors.txt", __DIR__)
  @cases EigenVectorParser.parse_file(@vectors_path)

  test "vector file contains all 24 cases" do
    assert length(@cases) == 24
  end

  for test_case <- @cases do
    test "vector #{test_case.name}: #{test_case.op}" do
      run_case(unquote(Macro.escape(test_case)))
    end
  end

  # -------------------------------------------------------------------
  # Shared-vector execution
  # -------------------------------------------------------------------

  defp run_case(test_case) do
    a = to_matrix(test_case.a)
    b = if test_case.b, do: to_matrix(test_case.b)

    operation = fn ->
      case test_case.op do
        "add" -> Eigen.add(a, b)
        "sub" -> Eigen.sub(a, b)
        "mul" -> Eigen.mul(a, b)
        "scale" -> Eigen.scale(a, test_case.scalar)
        "transpose" -> Eigen.transpose(a)
        "det" -> Eigen.det(a)
        "inverse" -> Eigen.inverse(a)
        other -> raise "unknown op in vectors.txt: #{inspect(other)}"
      end
    end

    if test_case.status == "error" do
      assert_raise ArgumentError, fn -> operation.() end
    else
      if test_case.op == "det" do
        [expected] = test_case.expect |> elem(2)
        assert_in_delta operation.(), expected, test_case.tol, "case #{test_case.name}"
      else
        assert_matrix_in_delta operation.(), to_matrix(test_case.expect), test_case
      end
    end
  end

  defp to_matrix({rows, cols, values}) do
    values
    |> Enum.chunk_every(cols)
    |> Eigen.from_rows()
    |> then(fn %Eigen{rows: r, cols: c} = m ->
      # Guard against a parser bug silently reshaping data.
      assert r == rows
      assert c == cols
      m
    end)
  end

  defp assert_matrix_in_delta(actual, expected, test_case) do
    assert length(actual.data) == length(expected.data),
           "case #{test_case.name}: data length #{length(actual.data)} != #{length(expected.data)}"

    assert actual.rows == expected.rows,
           "case #{test_case.name}: rows #{actual.rows} != #{expected.rows}"

    assert actual.cols == expected.cols,
           "case #{test_case.name}: cols #{actual.cols} != #{expected.cols}"

    actual.data
    |> Enum.zip(expected.data)
    |> Enum.with_index()
    |> Enum.each(fn {{actual_value, expected_value}, idx} ->
      assert_in_delta actual_value, expected_value, test_case.tol,
                      "case #{test_case.name}: entry #{idx}"
    end)
  end

  # -------------------------------------------------------------------
  # Literal round-trip and rejection
  # -------------------------------------------------------------------

  test "parse_literal parses a 2x2 literal" do
    assert Eigen.parse_literal("1,2;3,4") == Eigen.from_rows([[1, 2], [3, 4]])
  end

  test "format/1 prints trimmed integral floats" do
    assert Eigen.format(Eigen.from_rows([[1, 2], [3, 4]])) == "1,2;3,4"
    assert Eigen.format(Eigen.from_rows([[1.0, 2.5], [-3.0, 0.25]])) == "1,2.5;-3,0.25"
  end

  test "literal round-trip" do
    for literal <- ["1,2;3,4", "1", "1,2,3", "-7", "2.5,-5;0,10", "0.6,-0.7;-0.2,0.4"] do
      assert Eigen.format(Eigen.parse_literal(literal)) == literal
    end
  end

  test "parse_literal tolerates surrounding whitespace" do
    assert Eigen.parse_literal(" 1 , 2 ; 3 , 4 ") == Eigen.from_rows([[1, 2], [3, 4]])
  end

  test "ragged literals are rejected" do
    assert_raise ArgumentError, fn -> Eigen.parse_literal("1,2;3") end
    assert_raise ArgumentError, fn -> Eigen.parse_literal("1;2,3") end
  end

  test "malformed literals are rejected" do
    assert_raise ArgumentError, fn -> Eigen.parse_literal("") end
    assert_raise ArgumentError, fn -> Eigen.parse_literal("1,,2;3,4") end
    assert_raise ArgumentError, fn -> Eigen.parse_literal("1,2;") end
    assert_raise ArgumentError, fn -> Eigen.parse_literal("1,x;3,4") end
  end

  test "from_rows/1 rejects empty and ragged input" do
    assert_raise ArgumentError, fn -> Eigen.from_rows([]) end
    assert_raise ArgumentError, fn -> Eigen.from_rows([[]]) end
    assert_raise ArgumentError, fn -> Eigen.from_rows([[1, 2], [3]]) end
    assert_raise ArgumentError, fn -> Eigen.from_rows([[1, "x"], [3, 4]]) end
  end

  test "det returns 0.0 on a singular pivot and inverse raises" do
    singular = Eigen.from_rows([[1, 2], [2, 4]])
    assert Eigen.det(singular) == 0.0
    assert_raise ArgumentError, fn -> Eigen.inverse(singular) end
  end

  test "pivot tolerance is scale-aware" do
    tiny = Eigen.from_rows([[1.0e-12]])
    assert_in_delta Eigen.det(tiny), 1.0e-12, 1.0e-18
    assert_in_delta Eigen.inverse(tiny).data |> hd(), 1.0e12, 1.0e3

    scaled_singular = Eigen.from_rows([[1.0e13, 2.0e13], [2.0e13, 4.0e13]])
    assert Eigen.det(scaled_singular) == 0.0
    assert_raise ArgumentError, fn -> Eigen.inverse(scaled_singular) end
  end

  test "from_rows/1 rejects nested list cells" do
    assert_raise ArgumentError, fn -> Eigen.from_rows([[[1, 2], 3], [4, 5]]) end
  end

  test "malformed hand-built structs are rejected by operations" do
    bad = %Eigen{rows: 2, cols: 2, data: [1.0, 2.0]}
    good = Eigen.from_rows([[1, 2], [3, 4]])
    assert_raise ArgumentError, fn -> Eigen.add(bad, good) end
    assert_raise ArgumentError, fn -> Eigen.det(bad) end
  end
end
