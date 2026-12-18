defmodule Eigen do
  @moduledoc """
  Dependency-free dense matrix operations.

  Matrices are represented as a `%Eigen{}` struct holding the number of
  rows and columns plus a flat, row-major list of numeric (`float`)
  entries in `data`.

  All validation failures (dimension mismatch, non-square operand where
  a square matrix is required, singular matrix for `inverse/1`, ragged
  or empty construction, malformed hand-built structs) raise
  `ArgumentError` with a descriptive message.
  """

  # A pivot is singular when its magnitude is at or below this fraction
  # of the largest entry of the input matrix (see `pivot_eps/1`).
  @pivot_rel_tol 1.0e-12

  defstruct [:rows, :cols, :data]

  @type t :: %__MODULE__{
          rows: pos_integer(),
          cols: pos_integer(),
          data: [float()]
        }

  # ---------------------------------------------------------------------
  # Constructors
  # ---------------------------------------------------------------------

  @doc """
  Build a matrix from a list of row lists.

  Raises `ArgumentError` if the list is empty, any row is empty or not a
  list, rows have differing lengths (ragged), or any entry is not a
  number. Nested lists are rejected as cells before any flattening:
  a cell such as `[1, 2]` is not a number and must not be expanded
  into extra entries.
  """
  @spec from_rows([[number()]]) :: t()
  def from_rows([]) do
    raise ArgumentError, "matrix must be non-empty: got an empty list of rows"
  end

  def from_rows([[] | _]) do
    raise ArgumentError, "matrix must be non-empty: rows must not be empty"
  end

  def from_rows(rows) when is_list(rows) do
    Enum.each(rows, fn
      row when is_list(row) and row != [] ->
        :ok

      [] ->
        raise ArgumentError, "matrix must be non-empty: rows must not be empty"

      other ->
        raise ArgumentError, "from_rows/1 expects a list of row lists, got: #{inspect(other)}"
    end)

    cols = length(hd(rows))

    Enum.each(rows, fn row ->
      if length(row) != cols do
        raise ArgumentError,
              "ragged matrix: all rows must have the same length " <>
                "(expected #{cols}, got #{length(row)})"
      end

      # Reject nested/non-numeric cells BEFORE flattening, so a cell
      # like [1, 2] cannot silently expand into extra entries.
      Enum.each(row, fn cell ->
        unless is_number(cell) do
          raise ArgumentError,
                "matrix entries must be numbers, got: #{inspect(cell)}"
        end
      end)
    end)

    data =
      rows
      |> List.flatten()
      |> Enum.map(&to_float!/1)

    %__MODULE__{rows: length(rows), cols: cols, data: data}
  end

  def from_rows(other) do
    raise ArgumentError, "from_rows/1 expects a list of row lists, got: #{inspect(other)}"
  end

  @doc """
  Build a matrix from dimensions and a flat row-major list of numbers.

  Raises `ArgumentError` on non-positive dimensions, a data length that
  does not equal `rows * cols`, or non-numeric entries.
  """
  @spec new(pos_integer(), pos_integer(), [number()]) :: t()
  def new(rows, cols, data)
      when is_integer(rows) and is_integer(cols) and rows > 0 and cols > 0 and is_list(data) do
    if length(data) != rows * cols do
      raise ArgumentError,
            "data length #{length(data)} does not match dimensions #{rows}x#{cols} " <>
              "(expected #{rows * cols} entries)"
    end

    %__MODULE__{rows: rows, cols: cols, data: Enum.map(data, &to_float!/1)}
  end

  def new(rows, cols, data) do
    raise ArgumentError,
          "new/3 expects positive integer rows/cols and a list of numbers, " <>
            "got rows=#{inspect(rows)}, cols=#{inspect(cols)}, data=#{inspect(data)}"
  end

  @doc "Return the matrix as a list of row lists."
  @spec to_rows(t()) :: [[float()]]
  def to_rows(%__MODULE__{cols: cols, data: data}) do
    Enum.chunk_every(data, cols)
  end

  def to_rows(other) do
    raise ArgumentError, "expected an %Eigen{} matrix, got: #{inspect(other)}"
  end

  # ---------------------------------------------------------------------
  # Literal parsing / formatting
  #
  # Literal format: rows separated by ';', entries separated by ','.
  # Example: "1,2;3,4"
  # ---------------------------------------------------------------------

  @doc """
  Parse a matrix literal such as `"1,2;3,4"` into an `%Eigen{}`.

  Raises `ArgumentError` on empty input, empty rows/entries, invalid
  numbers, or ragged rows.
  """
  @spec parse_literal(String.t()) :: t()
  def parse_literal(string) when is_binary(string) do
    if String.trim(string) == "" do
      raise ArgumentError, "cannot parse an empty matrix literal"
    end

    rows =
      string
      |> String.split(";")
      |> Enum.map(&String.trim/1)

    if Enum.any?(rows, &(&1 == "")) do
      raise ArgumentError, "matrix literal contains an empty row: #{inspect(string)}"
    end

    parsed =
      Enum.map(rows, fn row ->
        entries = row |> String.split(",") |> Enum.map(&String.trim/1)

        if Enum.any?(entries, &(&1 == "")) do
          raise ArgumentError, "matrix literal contains an empty entry: #{inspect(string)}"
        end

        Enum.map(entries, &parse_number!/1)
      end)

    from_rows(parsed)
  end

  def parse_literal(other) do
    raise ArgumentError, "parse_literal/1 expects a string, got: #{inspect(other)}"
  end

  @doc """
  Format a matrix as a literal: rows separated by `;`, entries by `,`.

  Integral floats print trimmed, e.g. `"1,2;3,4"`.
  """
  @spec format(t()) :: String.t()
  def format(%__MODULE__{} = matrix) do
    matrix
    |> to_rows()
    |> Enum.map(fn row -> row |> Enum.map(&format_number/1) |> Enum.join(",") end)
    |> Enum.join(";")
  end

  def format(other) do
    raise ArgumentError, "format/1 expects an %Eigen{} matrix, got: #{inspect(other)}"
  end

  # ---------------------------------------------------------------------
  # Operations
  # ---------------------------------------------------------------------

  @doc "Add two matrices of identical dimensions."
  @spec add(t(), t()) :: t()
  def add(%__MODULE__{} = a, %__MODULE__{} = b) do
    validate_struct!(a)
    validate_struct!(b)
    ensure_same_shape!(a, b, "add")

    %__MODULE__{
      rows: a.rows,
      cols: a.cols,
      data: Enum.zip_with(a.data, b.data, fn x, y -> x + y end)
    }
  end

  def add(a, b) do
    raise ArgumentError,
          "add/2 expects two %Eigen{} matrices, got: #{inspect(a)} and #{inspect(b)}"
  end

  @doc "Subtract `b` from `a`; both must have identical dimensions."
  @spec sub(t(), t()) :: t()
  def sub(%__MODULE__{} = a, %__MODULE__{} = b) do
    validate_struct!(a)
    validate_struct!(b)
    ensure_same_shape!(a, b, "sub")

    %__MODULE__{
      rows: a.rows,
      cols: a.cols,
      data: Enum.zip_with(a.data, b.data, fn x, y -> x - y end)
    }
  end

  def sub(a, b) do
    raise ArgumentError,
          "sub/2 expects two %Eigen{} matrices, got: #{inspect(a)} and #{inspect(b)}"
  end

  @doc "Multiply two matrices: `a` is m×k, `b` must be k×n, result is m×n."
  @spec mul(t(), t()) :: t()
  def mul(%__MODULE__{} = a, %__MODULE__{} = b) do
    validate_struct!(a)
    validate_struct!(b)

    if a.cols != b.rows do
      raise ArgumentError,
            "dimension mismatch for mul: cannot multiply #{a.rows}x#{a.cols} by " <>
              "#{b.rows}x#{b.cols} (inner dimensions must match)"
    end

    b_rows = to_rows(b)

    data =
      for i <- 0..(a.rows - 1),
          j <- 0..(b.cols - 1) do
        Enum.reduce(0..(a.cols - 1), 0.0, fn k, acc ->
          acc + at(a, i, k) * (b_rows |> Enum.at(k) |> Enum.at(j))
        end)
      end

    %__MODULE__{rows: a.rows, cols: b.cols, data: data}
  end

  def mul(a, b) do
    raise ArgumentError,
          "mul/2 expects two %Eigen{} matrices, got: #{inspect(a)} and #{inspect(b)}"
  end

  @doc "Scale a matrix by a numeric scalar: `scale(matrix, scalar)`."
  @spec scale(t(), number()) :: t()
  def scale(%__MODULE__{} = matrix, scalar) when is_number(scalar) do
    validate_struct!(matrix)
    factor = scalar * 1.0

    %__MODULE__{
      rows: matrix.rows,
      cols: matrix.cols,
      data: Enum.map(matrix.data, fn x -> x * factor end)
    }
  end

  def scale(scalar, %__MODULE__{} = matrix) when is_number(scalar) do
    scale(matrix, scalar)
  end

  def scale(a, b) do
    raise ArgumentError,
          "scale/2 expects a matrix and a numeric scalar, got: #{inspect(a)} and #{inspect(b)}"
  end

  @doc "Transpose a matrix."
  @spec transpose(t()) :: t()
  def transpose(%__MODULE__{} = matrix) do
    validate_struct!(matrix)

    data =
      for j <- 0..(matrix.cols - 1),
          i <- 0..(matrix.rows - 1) do
        at(matrix, i, j)
      end

    %__MODULE__{rows: matrix.cols, cols: matrix.rows, data: data}
  end

  def transpose(other) do
    raise ArgumentError, "transpose/1 expects an %Eigen{} matrix, got: #{inspect(other)}"
  end

  @doc """
  Determinant of a square matrix, via Gaussian elimination with partial
  pivoting. Returns `0.0` when a pivot at or below the scale-aware
  tolerance (`1e-12 * max|entry|`) is encountered.
  Raises `ArgumentError` for non-square matrices.
  """
  @spec det(t()) :: float()
  def det(%__MODULE__{} = matrix) do
    validate_struct!(matrix)
    ensure_square!(matrix, "det")
    eps = pivot_eps(matrix)
    n = matrix.rows

    result =
      Enum.reduce_while(0..(n - 1), {to_rows(matrix), 1.0}, fn k, {rows, acc} ->
        {pivot_idx, pivot_val} = find_pivot(rows, k)

        if abs(pivot_val) <= eps do
          {:halt, :singular}
        else
          {rows, sign} =
            if pivot_idx == k do
              {rows, 1.0}
            else
              {swap_rows(rows, k, pivot_idx), -1.0}
            end

          pivot_row = Enum.at(rows, k)

          rows =
            rows
            |> Enum.with_index()
            |> Enum.map(fn {row, i} ->
              cond do
                i <= k ->
                  row

                true ->
                  factor = Enum.at(row, k) / pivot_val

                  row
                  |> Enum.zip_with(pivot_row, fn x, p -> x - factor * p end)
                  |> List.replace_at(k, 0.0)
              end
            end)

          {:cont, {rows, acc * sign * pivot_val}}
        end
      end)

    case result do
      :singular -> 0.0
      {_rows, acc} -> acc * 1.0
    end
  end

  def det(other) do
    raise ArgumentError, "det/1 expects an %Eigen{} matrix, got: #{inspect(other)}"
  end

  @doc """
  Inverse of a square matrix via Gauss-Jordan elimination with partial
  pivoting. Raises `ArgumentError` for non-square matrices and for
  singular matrices (pivot at or below the scale-aware tolerance,
  `1e-12 * max|entry|`).
  """
  @spec inverse(t()) :: t()
  def inverse(%__MODULE__{} = matrix) do
    validate_struct!(matrix)
    ensure_square!(matrix, "inverse")
    eps = pivot_eps(matrix)
    n = matrix.rows

    augmented =
      matrix
      |> to_rows()
      |> Enum.with_index()
      |> Enum.map(fn {row, i} ->
        identity_row = for j <- 0..(n - 1), do: if(i == j, do: 1.0, else: 0.0)
        row ++ identity_row
      end)

    result =
      Enum.reduce_while(0..(n - 1), augmented, fn k, rows ->
        {pivot_idx, pivot_val} = find_pivot(rows, k)

        if abs(pivot_val) <= eps do
          {:halt, :singular}
        else
          rows = if pivot_idx == k, do: rows, else: swap_rows(rows, k, pivot_idx)
          pivot_row = Enum.at(rows, k)
          normalized_row = Enum.map(pivot_row, fn x -> x / pivot_val end)
          rows = List.replace_at(rows, k, normalized_row)

          rows =
            rows
            |> Enum.with_index()
            |> Enum.map(fn {row, i} ->
              cond do
                i == k ->
                  row

                true ->
                  factor = Enum.at(row, k)

                  if factor == 0.0 do
                    row
                  else
                    row
                    |> Enum.zip_with(normalized_row, fn x, p -> x - factor * p end)
                    |> List.replace_at(k, 0.0)
                  end
              end
            end)

          {:cont, rows}
        end
      end)

    case result do
      :singular ->
        raise ArgumentError, "singular matrix: cannot compute inverse"

      rows ->
        data =
          rows
          |> Enum.map(fn row -> Enum.slice(row, n, n) end)
          |> List.flatten()

        %__MODULE__{rows: n, cols: n, data: data}
    end
  end

  def inverse(other) do
    raise ArgumentError, "inverse/1 expects an %Eigen{} matrix, got: #{inspect(other)}"
  end

  # ---------------------------------------------------------------------
  # Internals
  # ---------------------------------------------------------------------

  # Scale-aware pivot tolerance: eps = 1e-12 * max|entry| over the
  # input matrix (0.0 for an all-zero matrix, where a zero pivot is
  # still singular via 0 <= 0).
  defp pivot_eps(%__MODULE__{data: data}) do
    max_abs =
      Enum.reduce(data, 0.0, fn x, acc -> max(acc, abs(x)) end)

    @pivot_rel_tol * max_abs
  end

  # Reject hand-built structs whose data does not match their declared
  # dimensions, or with non-numeric/non-finite entries.
  defp validate_struct!(%__MODULE__{rows: rows, cols: cols, data: data} = matrix) do
    cond do
      not (is_integer(rows) and is_integer(cols) and rows > 0 and cols > 0) ->
        raise ArgumentError,
              "malformed %Eigen{} matrix: invalid dimensions " <>
                "#{inspect(rows)}x#{inspect(cols)}"

      not is_list(data) or length(data) != rows * cols ->
        raise ArgumentError,
              "malformed %Eigen{} matrix: data length " <>
                "#{if is_list(data), do: length(data), else: inspect(data)} " <>
                "does not match dimensions #{rows}x#{cols}"

      true ->
        Enum.each(data, fn x ->
          unless is_number(x) and x == x and x != :infinity and x != :neg_infinity do
            raise ArgumentError,
                  "malformed %Eigen{} matrix: entry is not a finite number: #{inspect(x)}"
          end
        end)

        matrix
    end
  end

  defp at(%__MODULE__{cols: cols, data: data}, row, col) do
    Enum.at(data, row * cols + col)
  end

  defp to_float!(value) when is_number(value), do: value * 1.0

  defp to_float!(value) do
    raise ArgumentError, "matrix entries must be numbers, got: #{inspect(value)}"
  end

  defp parse_number!(token) do
    case Float.parse(token) do
      {value, ""} -> value
      _ -> raise ArgumentError, "invalid number in matrix literal: #{inspect(token)}"
    end
  end

  defp format_number(value) when is_integer(value), do: Integer.to_string(value)

  defp format_number(value) when is_float(value) do
    if value == trunc(value) and abs(value) < 1.0e15 do
      Integer.to_string(trunc(value))
    else
      Float.to_string(value)
    end
  end

  defp ensure_same_shape!(%__MODULE__{} = a, %__MODULE__{} = b, op) do
    if a.rows != b.rows or a.cols != b.cols do
      raise ArgumentError,
            "dimension mismatch for #{op}: #{a.rows}x#{a.cols} vs #{b.rows}x#{b.cols} " <>
              "(shapes must be identical)"
    end

    :ok
  end

  defp ensure_square!(%__MODULE__{rows: rows, cols: cols}, op) when rows != cols do
    raise ArgumentError,
          "#{op} requires a square matrix, got #{rows}x#{cols} (non-square)"
  end

  defp ensure_square!(%__MODULE__{}, _op), do: :ok

  # Find the row at or below index `k` with the largest absolute value in
  # column `k`. Returns {row_index, pivot_value}.
  defp find_pivot(rows, k) do
    {row, idx} =
      rows
      |> Enum.with_index()
      |> Enum.drop(k)
      |> Enum.max_by(fn {r, _i} -> abs(Enum.at(r, k)) end)

    {idx, Enum.at(row, k)}
  end

  defp swap_rows(rows, i, j) do
    row_i = Enum.at(rows, i)
    row_j = Enum.at(rows, j)

    rows
    |> List.replace_at(i, row_j)
    |> List.replace_at(j, row_i)
  end
end
