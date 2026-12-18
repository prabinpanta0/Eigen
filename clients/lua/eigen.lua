-- Pure-Lua (5.4, stdlib only) dense matrix library.
-- Matrices are tables of row tables of numbers: {{1, 2}, {3, 4}}.

local eigen = {}

-- Relative pivot tolerance; see pivot_eps below.
local PIVOT_REL_TOL = 1e-12

local function fail(msg)
  error(msg, 0)
end

local function is_finite_number(v)
  return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Dense length of t: keys must be exactly the integers 1..n (n >= 1).
-- #t alone silently truncates at holes, so count keys via pairs and
-- require every i in 1..count to be present.
local function dense_length(t, what)
  local count = 0
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
      fail(what .. " must be a dense 1..n sequence")
    end
    count = count + 1
  end
  if count == 0 then
    fail(what .. " must be non-empty")
  end
  for i = 1, count do
    if t[i] == nil then
      fail(what .. " must be a dense 1..n sequence (missing index " .. i .. ")")
    end
  end
  if #t ~= count then
    fail(what .. " must be a dense 1..n sequence")
  end
  return count
end

-- Validate m as a non-empty rectangular matrix; return rows, cols.
-- Entries are normalized in place to floats (v * 1.0) so that later
-- arithmetic never wraps on integer overflow.
local function validate(m)
  if type(m) ~= "table" then
    fail("matrix must be a non-empty table of rows")
  end
  local rows = dense_length(m, "matrix")
  local cols = nil
  for i = 1, rows do
    local row = m[i]
    if type(row) ~= "table" then
      fail("matrix rows must be non-empty tables of numbers")
    end
    local row_len = dense_length(row, "matrix row")
    if cols == nil then
      cols = row_len
    elseif row_len ~= cols then
      fail("ragged matrix: rows have different lengths")
    end
    for j = 1, row_len do
      local v = row[j]
      if not is_finite_number(v) then
        fail("matrix entry must be a finite number")
      end
      row[j] = v * 1.0
    end
  end
  return rows, cols
end

local function shape(rows, cols)
  return rows .. "x" .. cols
end

local function copy(m)
  local out = {}
  for i = 1, #m do
    local row = {}
    for j = 1, #m[i] do
      row[j] = m[i][j] + 0.0
    end
    out[i] = row
  end
  return out
end

function eigen.add(a, b)
  local ar, ac = validate(a)
  local br, bc = validate(b)
  if ar ~= br or ac ~= bc then
    fail("dimension mismatch in add: " .. shape(ar, ac) .. " vs " .. shape(br, bc))
  end
  local out = {}
  for i = 1, ar do
    local row = {}
    for j = 1, ac do
      row[j] = a[i][j] + b[i][j]
    end
    out[i] = row
  end
  validate(out)
  return out
end

function eigen.sub(a, b)
  local ar, ac = validate(a)
  local br, bc = validate(b)
  if ar ~= br or ac ~= bc then
    fail("dimension mismatch in sub: " .. shape(ar, ac) .. " vs " .. shape(br, bc))
  end
  local out = {}
  for i = 1, ar do
    local row = {}
    for j = 1, ac do
      row[j] = a[i][j] - b[i][j]
    end
    out[i] = row
  end
  validate(out)
  return out
end

function eigen.mul(a, b)
  local ar, ac = validate(a)
  local br, bc = validate(b)
  if ac ~= br then
    fail("dimension mismatch in mul: " .. shape(ar, ac) .. " vs " .. shape(br, bc))
  end
  local out = {}
  for i = 1, ar do
    local row = {}
    for j = 1, bc do
      row[j] = 0
    end
    out[i] = row
  end
  for i = 1, ar do
    for k = 1, ac do
      local aik = a[i][k]
      if aik ~= 0 then
        for j = 1, bc do
          out[i][j] = out[i][j] + aik * b[k][j]
        end
      end
    end
  end
  validate(out)
  return out
end

function eigen.scale(a, s)
  local ar, ac = validate(a)
  if not is_finite_number(s) then
    fail("scalar must be a finite number")
  end
  s = s * 1.0
  local out = {}
  for i = 1, ar do
    local row = {}
    for j = 1, ac do
      row[j] = a[i][j] * s
    end
    out[i] = row
  end
  validate(out)
  return out
end

function eigen.transpose(a)
  local ar, ac = validate(a)
  local out = {}
  for j = 1, ac do
    local row = {}
    for i = 1, ar do
      row[i] = a[i][j]
    end
    out[j] = row
  end
  validate(out)
  return out
end

local function require_square(a, op)
  local rows, cols = validate(a)
  if rows ~= cols then
    fail(op .. " requires a square matrix, got " .. shape(rows, cols))
  end
  return rows
end

-- Scale-aware pivot threshold: eps = PIVOT_REL_TOL * max|a_ij| over the
-- input matrix (eps = 0 if all entries are zero). A pivot with
-- |pivot| <= eps is treated as zero, so uniformly tiny (or huge)
-- matrices are judged relative to their own scale, not absolutely.
-- For the all-zero matrix eps is 0 and a zero pivot still satisfies
-- |pivot| <= eps, so it is correctly reported singular.
local function pivot_eps(a, n)
  local scale = 0.0
  for i = 1, n do
    for j = 1, n do
      local v = math.abs(a[i][j])
      if v > scale then
        scale = v
      end
    end
  end
  return PIVOT_REL_TOL * scale
end

-- Determinant via Gaussian elimination with partial pivoting.
-- Returns 0.0 when the best available pivot is within the scale-aware
-- pivot threshold (see pivot_eps) of zero.
function eigen.det(a)
  local n = require_square(a, "det")
  local eps = pivot_eps(a, n)
  local m = copy(a)
  local result = 1.0
  for col = 1, n do
    local pivot = col
    local best = math.abs(m[col][col])
    for r = col + 1, n do
      local v = math.abs(m[r][col])
      if v > best then
        best = v
        pivot = r
      end
    end
    if best <= eps then
      return 0.0
    end
    if pivot ~= col then
      m[col], m[pivot] = m[pivot], m[col]
      result = -result
    end
    local piv = m[col][col]
    result = result * piv
    for r = col + 1, n do
      local factor = m[r][col] / piv
      if factor ~= 0 then
        for j = col, n do
          m[r][j] = m[r][j] - factor * m[col][j]
        end
      end
    end
  end
  if not is_finite_number(result) then
    fail("det result must be a finite number")
  end
  return result
end

eigen.determinant = eigen.det

-- Inverse via Gauss-Jordan elimination with partial pivoting.
-- Errors as singular when the best available pivot is within the
-- scale-aware pivot threshold (see pivot_eps) of zero.
function eigen.inverse(a)
  local n = require_square(a, "inverse")
  local eps = pivot_eps(a, n)
  local aug = {}
  for i = 1, n do
    local row = {}
    for j = 1, n do
      row[j] = a[i][j] + 0.0
    end
    for j = 1, n do
      row[n + j] = (i == j) and 1.0 or 0.0
    end
    aug[i] = row
  end
  for col = 1, n do
    local pivot = col
    local best = math.abs(aug[col][col])
    for r = col + 1, n do
      local v = math.abs(aug[r][col])
      if v > best then
        best = v
        pivot = r
      end
    end
    if best <= eps then
      fail("singular matrix: no inverse exists")
    end
    if pivot ~= col then
      aug[col], aug[pivot] = aug[pivot], aug[col]
    end
    local piv = aug[col][col]
    for j = 1, 2 * n do
      aug[col][j] = aug[col][j] / piv
    end
    for r = 1, n do
      if r ~= col then
        local factor = aug[r][col]
        if factor ~= 0 then
          for j = 1, 2 * n do
            aug[r][j] = aug[r][j] - factor * aug[col][j]
          end
        end
      end
    end
  end
  local out = {}
  for i = 1, n do
    local row = {}
    for j = 1, n do
      row[j] = aug[i][n + j]
    end
    out[i] = row
  end
  validate(out)
  return out
end

eigen.inv = eigen.inverse

-- ---------------------------------------------------------------------------
-- Numbers and CLI literals: rows by ';', entries by ',' e.g. "1,2;3,4".
-- ---------------------------------------------------------------------------

function eigen.format_number(value)
  if not is_finite_number(value) then
    fail("value to format must be a finite number")
  end
  if value == 0 then -- also normalizes -0.0
    return "0"
  end
  if math.type(value) == "integer" then
    return tostring(value)
  end
  if value == math.floor(value) and math.abs(value) < 1e15 then
    return string.format("%.0f", value)
  end
  local s = string.format("%.12g", value)
  return s
end

function eigen.format(m)
  local rows, cols = validate(m)
  local row_strs = {}
  for i = 1, rows do
    local entries = {}
    for j = 1, cols do
      entries[j] = eigen.format_number(m[i][j])
    end
    row_strs[i] = table.concat(entries, ",")
  end
  return table.concat(row_strs, ";")
end

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Split preserving empty fields (so "1,,2" is rejected downstream).
local function split(s, sep)
  local parts = {}
  local start = 1
  while true do
    local i, j = s:find(sep, start, true)
    if not i then
      parts[#parts + 1] = s:sub(start)
      break
    end
    parts[#parts + 1] = s:sub(start, i - 1)
    start = j + 1
  end
  return parts
end

-- Strict full-consumption parser for bracketed literals.
-- Accepts exactly "[[r1],[r2],...]" (rows separated by commas) or the
-- single-bracketed "[1,2;3,4]" form, allowing whitespace around tokens.
-- Any stray text before, between, or after the brackets is rejected.
local function parse_bracketed_rows(text)
  local pos = 1
  local len = #text
  local function skip_ws()
    while pos <= len do
      local c = text:sub(pos, pos)
      if c == " " or c == "\t" or c == "\n" or c == "\r" or c == "\f" or c == "\v" then
        pos = pos + 1
      else
        break
      end
    end
  end
  local function peek()
    if pos > len then
      return ""
    end
    return text:sub(pos, pos)
  end
  local function bad()
    fail("malformed bracketed matrix literal")
  end
  pos = pos + 1 -- consume opening '[' (caller checked it)
  skip_ws()
  local row_texts = {}
  if peek() == "[" then
    while true do
      if peek() ~= "[" then
        bad()
      end
      pos = pos + 1
      local start = pos
      while pos <= len and peek() ~= "]" do
        if peek() == "[" then
          bad()
        end
        pos = pos + 1
      end
      if pos > len then
        bad()
      end
      row_texts[#row_texts + 1] = text:sub(start, pos - 1)
      pos = pos + 1 -- consume ']'
      skip_ws()
      local c = peek()
      if c == "," then
        pos = pos + 1
        skip_ws()
        if peek() ~= "[" then
          bad()
        end
      elseif c == "]" then
        pos = pos + 1
        break
      else
        bad()
      end
    end
  else
    local start = pos
    while pos <= len and peek() ~= "]" do
      if peek() == "[" then
        bad()
      end
      pos = pos + 1
    end
    if pos > len then
      bad()
    end
    local inner = text:sub(start, pos - 1)
    pos = pos + 1 -- consume ']'
    row_texts = split(inner, ";")
  end
  skip_ws()
  if pos <= len then
    bad()
  end
  return row_texts
end

function eigen.parse_literal(s)
  if type(s) ~= "string" then
    fail("matrix literal must be a string")
  end
  local text = trim(s)
  if text == "" then
    fail("empty matrix literal")
  end
  local row_texts
  if text:sub(1, 1) == "[" then
    row_texts = parse_bracketed_rows(text)
  elseif text:find("[", 1, true) or text:find("]", 1, true) then
    fail("malformed matrix literal")
  else
    row_texts = split(text, ";")
  end
  local rows = {}
  for i = 1, #row_texts do
    local row_text = row_texts[i]
    if trim(row_text) == "" then
      fail("empty row in matrix literal")
    end
    local entries = split(row_text, ",")
    local row = {}
    for j = 1, #entries do
      local token = trim(entries[j])
      if token == "" then
        fail("empty entry in matrix literal")
      end
      local v = tonumber(token)
      if v == nil or not is_finite_number(v) then
        fail("bad number '" .. token .. "' in matrix literal")
      end
      row[j] = v
    end
    rows[i] = row
  end
  validate(rows) -- rejects ragged rows
  return rows
end

return eigen
