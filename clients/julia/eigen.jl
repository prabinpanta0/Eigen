module EigenMat

using LinearAlgebra
using Printf

export add, sub, mul, scale, transpose, det, inverse
export parse_literal, format_matrix, fmt, format_number
export from_flat, from_rows

const PIVOT_TOL = 1e-12

# ---------------------------------------------------------------------------
# Validation / construction helpers
# ---------------------------------------------------------------------------

function _to_mat(m)
    if !(m isa AbstractMatrix)
        throw(ErrorException("operand must be a matrix, got $(typeof(m))"))
    end
    r, c = size(m)
    if r == 0 || c == 0
        throw(ErrorException("matrix must be non-empty"))
    end
    result = Matrix{Float64}(undef, r, c)
    for j in 1:c, i in 1:r
        v = m[i, j]
        if !(v isa Real) || !isfinite(Float64(v))
            throw(ErrorException("matrix entries must be finite numbers, got $v"))
        end
        result[i, j] = Float64(v)
    end
    return result
end

"""
    from_flat(rows, cols, values) -> Matrix{Float64}

Build a matrix from row-major flat `values`, validating dimensions.
"""
function from_flat(rows::Integer, cols::Integer, values)
    if rows <= 0 || cols <= 0
        throw(ErrorException("matrix dimensions must be positive, got $(rows)x$(cols)"))
    end
    vals = Float64[]
    for v in values
        if !(v isa Real) || !isfinite(Float64(v))
            throw(ErrorException("matrix entries must be finite numbers, got $v"))
        end
        push!(vals, Float64(v))
    end
    if length(vals) != rows * cols
        throw(ErrorException("expected $(rows * cols) values, got $(length(vals))"))
    end
    return Matrix{Float64}([vals[(i - 1) * cols + j] for i in 1:rows, j in 1:cols])
end

"""
    from_rows(rows_data) -> Matrix{Float64}

Build a matrix from a collection of equal-length rows, validating that
it is non-empty and rectangular.
"""
function from_rows(rows_data)
    rows_list = collect(rows_data)
    if isempty(rows_list)
        throw(ErrorException("matrix must be non-empty"))
    end
    flat = Float64[]
    ncols = nothing
    for row in rows_list
        entries = collect(row)
        if isempty(entries)
            throw(ErrorException("matrix rows must be non-empty"))
        end
        if ncols === nothing
            ncols = length(entries)
        elseif length(entries) != ncols
            throw(ErrorException("ragged matrix: rows have different lengths"))
        end
        for v in entries
            if !(v isa Real) || !isfinite(Float64(v))
                throw(ErrorException("matrix entries must be finite numbers, got $v"))
            end
            push!(flat, Float64(v))
        end
    end
    return from_flat(length(rows_list), ncols, flat)
end

# ---------------------------------------------------------------------------
# Number / matrix formatting and parsing
# ---------------------------------------------------------------------------

"""Format a number, trimming integral values (e.g. `2.0` -> `"2"`)."""
function fmt(x::Real)
    v = Float64(x)
    if !isfinite(v)
        throw(ErrorException("value to format must be finite, got $x"))
    end
    if v == 0.0
        return "0"
    end
    if v == trunc(v) && abs(v) < 1e15
        return string(Int64(v))
    end
    return @sprintf("%.12g", v)
end
fmt(x) = throw(ErrorException("value to format must be a number, got $(typeof(x))"))

format_number(x) = fmt(x)

"""
    parse_literal(s) -> Matrix{Float64}

Parse a matrix literal such as `"1,2;3,4"` (rows separated by `;`,
entries by `,`). The bracketed form `"[[1,2],[3,4]]"` is also accepted.
"""
function _parse_bracketed_rows(text)
    # Strict full-consumption parser for bracketed literals. Accepts exactly
    # "[[r1],[r2],...]" (rows separated by commas) or "[1,2;3,4]", allowing
    # whitespace around tokens. Any stray text before, between, or after the
    # brackets (or missing/extra brackets/separators) is rejected instead of
    # silently extracting well-formed row matches.
    chars = collect(text)
    len = length(chars)
    pos = Ref(1)
    function skip_ws()
        while pos[] <= len && chars[pos[]] in (' ', '\t', '\n', '\r', '\f', '\v')
            pos[] += 1
        end
    end
    peek() = pos[] > len ? '\0' : chars[pos[]]
    bad() = throw(ErrorException("malformed bracketed matrix literal $(repr(text))"))
    pos[] = 2 # consume opening '[' (caller checked it)
    skip_ws()
    row_texts = String[]
    if peek() == '['
        while true
            peek() == '[' || bad()
            pos[] += 1
            start = pos[]
            while pos[] <= len && peek() != ']'
                peek() == '[' && bad()
                pos[] += 1
            end
            pos[] <= len || bad()
            push!(row_texts, join(chars[start:(pos[] - 1)]))
            pos[] += 1 # consume ']'
            skip_ws()
            c = peek()
            if c == ','
                pos[] += 1
                skip_ws()
                peek() == '[' || bad()
            elseif c == ']'
                pos[] += 1
                break
            else
                bad()
            end
        end
    else
        start = pos[]
        while pos[] <= len && peek() != ']'
            peek() == '[' && bad()
            pos[] += 1
        end
        pos[] <= len || bad()
        inner = join(chars[start:(pos[] - 1)])
        pos[] += 1 # consume ']'
        row_texts = String.(split(inner, ';'))
    end
    skip_ws()
    pos[] <= len && bad()
    return row_texts
end

function parse_literal(literal::AbstractString)
    text = strip(literal)
    if isempty(text)
        throw(ErrorException("empty matrix literal"))
    end
    row_texts = nothing
    if startswith(text, "[")
        row_texts = _parse_bracketed_rows(text)
    elseif occursin('[', text) || occursin(']', text)
        throw(ErrorException("malformed matrix literal $(repr(literal))"))
    else
        row_texts = split(text, ';')
    end
    rows_data = Vector{Vector{Float64}}()
    for row_text in row_texts
        if isempty(strip(row_text))
            throw(ErrorException("empty row in matrix literal $(repr(literal))"))
        end
        row = Float64[]
        for entry in split(row_text, ',')
            token = strip(entry)
            if isempty(token)
                throw(ErrorException("empty entry in matrix literal $(repr(literal))"))
            end
            v = tryparse(Float64, token)
            if v === nothing || !isfinite(v)
                throw(ErrorException("bad number $(repr(token)) in matrix literal"))
            end
            push!(row, v)
        end
        push!(rows_data, row)
    end
    return from_rows(rows_data)  # rejects ragged / empty rows
end
parse_literal(literal) = throw(ErrorException("matrix literal must be a string, got $(typeof(literal))"))

"""Format a matrix back to literal form, e.g. `"1,2;3,4"`."""
function format_matrix(m)
    mat = _to_mat(m)
    r, c = size(mat)
    rows = [join((fmt(mat[i, j]) for j in 1:c), ",") for i in 1:r]
    return join(rows, ";")
end

# ---------------------------------------------------------------------------
# Operations
# ---------------------------------------------------------------------------

_shape(m) = "$(size(m, 1))x$(size(m, 2))"

function _check_same_shape(op::AbstractString, a, b)
    if size(a) != size(b)
        throw(ErrorException("dimension mismatch in $op: $(_shape(a)) vs $(_shape(b))"))
    end
end

function _require_square(op::AbstractString, m)
    r, c = size(m)
    if r != c
        throw(ErrorException("$op requires a square matrix, got $(r)x$(c)"))
    end
    return r
end

function _check_finite_result(mat)
    for v in mat
        if !isfinite(v)
            throw(ErrorException("non-finite result"))
        end
    end
    return mat
end

# Scale-aware singularity from LU pivot magnitudes (never from |det|, whose
# magnitude scales with entry magnitude: [1e-13] is well-conditioned while
# [[1e13,2e13],[2e13,4e13]] is singular). eps = PIVOT_TOL * max|entry|.
function _lu_pivot_singular(ma::Matrix{Float64})
    F = LinearAlgebra.lu(ma; check = false)
    scale = maximum(abs, ma) # ma is validated non-empty by _to_mat
    eps = PIVOT_TOL * scale
    singular = any(abs(F.U[i, i]) <= eps for i in 1:size(ma, 1))
    return singular, F
end

function add(a::AbstractMatrix, b::AbstractMatrix)
    ma = _to_mat(a)
    mb = _to_mat(b)
    _check_same_shape("add", ma, mb)
    return _check_finite_result(Matrix{Float64}(ma .+ mb))
end
add(a, b) = throw(ErrorException("add operands must be matrices, got $(typeof(a)) and $(typeof(b))"))

function sub(a::AbstractMatrix, b::AbstractMatrix)
    ma = _to_mat(a)
    mb = _to_mat(b)
    _check_same_shape("sub", ma, mb)
    return _check_finite_result(Matrix{Float64}(ma .- mb))
end
sub(a, b) = throw(ErrorException("sub operands must be matrices, got $(typeof(a)) and $(typeof(b))"))

function mul(a::AbstractMatrix, b::AbstractMatrix)
    ma = _to_mat(a)
    mb = _to_mat(b)
    if size(ma, 2) != size(mb, 1)
        throw(ErrorException("dimension mismatch in mul: $(_shape(ma)) vs $(_shape(mb))"))
    end
    return _check_finite_result(Matrix{Float64}(ma * mb))
end
mul(a::Real, b::AbstractMatrix) = scale(b, a)
mul(a::AbstractMatrix, b::Real) = scale(a, b)
mul(a, b) = throw(ErrorException("mul operands must be matrices, got $(typeof(a)) and $(typeof(b))"))

function scale(a::AbstractMatrix, s::Real)
    if !isfinite(Float64(s))
        throw(ErrorException("scalar must be finite, got $s"))
    end
    ma = _to_mat(a)
    return _check_finite_result(Matrix{Float64}(ma .* Float64(s)))
end
scale(s::Real, a::AbstractMatrix) = scale(a, s)
scale(a, s) = throw(ErrorException("scale expects a matrix and a scalar, got $(typeof(a)) and $(typeof(s))"))

function transpose(a::AbstractMatrix{<:Real})
    ma = _to_mat(a)
    r, c = size(ma)
    return Matrix{Float64}([ma[i, j] for j in 1:c, i in 1:r])
end

# `det` extends LinearAlgebra.det for Matrix{Float64}; the determinant is
# computed via the LU factorization`s determinant (not LinearAlgebra.det on
# the matrix itself, which would dispatch back to this method). `lu(;
# check=false)` lets singular matrices yield determinant 0.
function det(a::AbstractMatrix)
    ma = _to_mat(a)
    _require_square("det", ma)
    singular, F = _lu_pivot_singular(ma)
    if singular
        return 0.0
    end
    return Float64(LinearAlgebra.det(F))
end

function inverse(a::AbstractMatrix)
    ma = _to_mat(a)
    _require_square("inverse", ma)
    singular, _F = _lu_pivot_singular(ma)
    if singular
        throw(ErrorException("singular matrix"))
    end
    result = try
        LinearAlgebra.inv(ma)
    catch e
        if e isa LinearAlgebra.SingularException
            throw(ErrorException("singular matrix"))
        end
        throw(ErrorException(sprint(showerror, e)))
    end
    return _check_finite_result(Matrix{Float64}(result))
end
inverse(a) = throw(ErrorException("inverse operand must be a matrix, got $(typeof(a))"))

end # module EigenMat
