# Pure-Ruby (stdlib only) dense matrix library.
# Matrices are Arrays of row Arrays of numerics: [[1.0, 2.0], [3.0, 4.0]].
module Eigen
  PIVOT_REL_TOL = 1e-12
  NUMBER_RE = /\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?\z/

  module_function

  def fail_with(msg)
    raise ArgumentError, msg
  end

  def finite_number?(v)
    (v.is_a?(Integer) || v.is_a?(Float)) && v.to_f.finite?
  end

  # Validate m; return [copy_with_floats, rows, cols].
  def validate(m)
    fail_with("matrix must be a non-empty array of rows") unless m.is_a?(Array) && !m.empty?
    cols = nil
    copy = []
    m.each do |row|
      unless row.is_a?(Array) && !row.empty?
        fail_with("matrix rows must be non-empty arrays of numbers")
      end
      cols ||= row.length
      fail_with("ragged matrix: rows have different lengths") if row.length != cols
      out_row = []
      row.each do |v|
        fail_with("matrix entry must be a finite number") unless finite_number?(v)
        out_row << v.to_f
      end
      copy << out_row
    end
    [copy, m.length, cols]
  end

  def shape(r, c)
    "#{r}x#{c}"
  end

  def add(a, b)
    a, ar, ac = validate(a); b, br, bc = validate(b)
    fail_with("dimension mismatch in add: #{shape(ar, ac)} vs #{shape(br, bc)}") if ar != br || ac != bc
    out = Array.new(ar) { |i| Array.new(ac) { |j| a[i][j] + b[i][j] } }
    validate(out)[0]
  end

  def sub(a, b)
    a, ar, ac = validate(a); b, br, bc = validate(b)
    fail_with("dimension mismatch in sub: #{shape(ar, ac)} vs #{shape(br, bc)}") if ar != br || ac != bc
    out = Array.new(ar) { |i| Array.new(ac) { |j| a[i][j] - b[i][j] } }
    validate(out)[0]
  end

  def mul(a, b)
    a, ar, ac = validate(a); b, br, bc = validate(b)
    fail_with("dimension mismatch in mul: #{shape(ar, ac)} vs #{shape(br, bc)}") if ac != br
    out = Array.new(ar) { Array.new(bc, 0.0) }
    ar.times do |i|
      ac.times do |k|
        aik = a[i][k]
        next if aik == 0.0
        bc.times { |j| out[i][j] += aik * b[k][j] }
      end
    end
    validate(out)[0]
  end

  def scale(a, s)
    a, ar, ac = validate(a)
    fail_with("scalar must be a finite number") unless finite_number?(s)
    s = s.to_f
    out = Array.new(ar) { |i| Array.new(ac) { |j| a[i][j] * s } }
    validate(out)[0]
  end

  def transpose(a)
    a, ar, ac = validate(a)
    out = Array.new(ac) { |j| Array.new(ar) { |i| a[i][j] } }
    validate(out)[0]
  end

  def require_square(a, op)
    copy, rows, cols = validate(a)
    fail_with("#{op} requires a square matrix, got #{shape(rows, cols)}") if rows != cols
    [copy, rows]
  end

  # eps = 1e-12 * max|entry| of input (0 for all-zero; zero pivot <= eps still singular).
  def pivot_eps(a, n)
    scale = 0.0
    n.times { |i| n.times { |j| v = a[i][j].abs; scale = v if v > scale } }
    PIVOT_REL_TOL * scale
  end

  def det(a)
    m, n = require_square(a, "det")
    eps = pivot_eps(m, n)
    result = 1.0
    n.times do |col|
      pivot = col; best = m[col][col].abs
      (col + 1...n).each do |r|
        v = m[r][col].abs
        if v > best; best = v; pivot = r; end
      end
      return 0.0 if best <= eps
      if pivot != col
        m[col], m[pivot] = m[pivot], m[col]
        result = -result
      end
      piv = m[col][col]
      result *= piv
      (col + 1...n).each do |r|
        factor = m[r][col] / piv
        next if factor == 0.0
        (col...n).each { |j| m[r][j] -= factor * m[col][j] }
      end
    end
    fail_with("det result must be a finite number") unless result.finite?
    result
  end
  alias determinant det

  def inverse(a)
    m, n = require_square(a, "inverse")
    eps = pivot_eps(m, n)
    aug = Array.new(n) do |i|
      Array.new(n) { |j| m[i][j] } + Array.new(n) { |j| i == j ? 1.0 : 0.0 }
    end
    n.times do |col|
      pivot = col; best = aug[col][col].abs
      (col + 1...n).each do |r|
        v = aug[r][col].abs
        if v > best; best = v; pivot = r; end
      end
      fail_with("singular matrix: no inverse exists") if best <= eps
      aug[col], aug[pivot] = aug[pivot], aug[col] if pivot != col
      piv = aug[col][col]
      (0...(2 * n)).each { |j| aug[col][j] /= piv }
      n.times do |r|
        next if r == col
        factor = aug[r][col]
        next if factor == 0.0
        (0...(2 * n)).each { |j| aug[r][j] -= factor * aug[col][j] }
      end
    end
    out = Array.new(n) { |i| Array.new(n) { |j| aug[i][n + j] } }
    validate(out)[0]
  end
  alias inv inverse

  def format_number(value)
    fail_with("value to format must be a finite number") unless finite_number?(value)
    f = value.to_f
    return "0" if f == 0.0
    return f.to_i.to_s if f == f.truncate && f.abs < 1e15
    sprintf("%.12g", f)
  end

  def format(m)
    copy, rows, cols = validate(m)
    copy.map { |row| row.map { |v| format_number(v) }.join(",") }.join(";")
  end

  def parse_number_token(token)
    t = token.strip
    fail_with("empty entry in matrix literal") if t.empty?
    fail_with("bad number '#{t}' in matrix literal") unless t.match?(NUMBER_RE)
    v = Float(t)
    fail_with("bad number '#{t}' in matrix literal") unless v.finite?
    v
  end

  # Accepts "1,2;3,4", "[1,2;3,4]" and "[[1,2],[3,4]]".
  def parse_literal(s)
    fail_with("matrix literal must be a string") unless s.is_a?(String)
    text = s.strip
    fail_with("empty matrix literal") if text.empty?
    row_texts = nil
    if text.start_with?("[")
      fail_with("malformed bracketed matrix literal") unless text.end_with?("]")
      inner = text[1...-1].strip
      if inner.start_with?("[")
        transformed = inner.gsub(/\]\s*,\s*\[/, ";")
        fail_with("malformed bracketed matrix literal") if transformed.count("[") != 1 || transformed.count("]") != 1 ||
          !transformed.start_with?("[") || !transformed.end_with?("]")
        inner2 = transformed[1...-1]
        fail_with("malformed bracketed matrix literal") if inner2.include?("[") || inner2.include?("]")
        row_texts = inner2.split(";", -1)
      else
        fail_with("malformed bracketed matrix literal") if inner.include?("[") || inner.include?("]")
        row_texts = inner.split(";", -1)
      end
    elsif text.include?("[") || text.include?("]")
      fail_with("malformed matrix literal")
    else
      row_texts = text.split(";", -1)
    end
    rows = row_texts.map do |row_text|
      fail_with("empty row in matrix literal") if row_text.strip.empty?
      row_text.split(",", -1).map { |tok| parse_number_token(tok) }
    end
    validate(rows)[0] # rejects ragged rows
  end
end
