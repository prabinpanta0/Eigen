-- Pure-Lua (5.4, stdlib only) dense matrix library.
-- Matrices are tables of row tables of numbers: {{1, 2}, {3, 4}}.

local eigen = {}

local PIVOT_TOL = 1e-12

local function fail(msg)
  error(msg, 0)
end

local function is_finite_number(v)
  return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Validate m as a non-empty rectangular matrix; return rows, cols.
local function validate(m)
  if type(m) ~= "table" or #m == 0 then
    fail("matrix must be a non-empty table of rows")
  end
  local cols = nil
  for i = 1, #m do
    local row = m[i]
    if type(row) ~= "table" or #row == 0 then
      fail("matrix rows must be non-empty tables of numbers")
    end
    if cols == nil then
      cols = #row
    elseif #row ~= cols then
      fail("ragged matrix: rows have different lengths")
    end
    for j = 1, #row do
      if not is_finite_number(row[j]) then
        fail("matrix entry must be a finite number")
      end
    end
  end
  return #m, cols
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
  return out
end

function eigen.scale(a, s)
  local ar, ac = validate(a)
  if not is_finite_number(s) then
    fail("scalar must be a finite number")
  end
  local out = {}
  for i = 1, ar do
    local row = {}
    for j = 1, ac do
      row[j] = a[i][j] * s
    end
    out[i] = row
  end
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
  return out
end

local function require_square(a, op)
  local rows, cols = validate(a)
  if rows ~= cols then
    fail(op .. " requires a square matrix, got " .. shape(rows, cols))
  end
  return rows
end

-- Determinant via Gaussian elimination with partial pivoting.
-- Returns 0 when the best available pivot is within PIVOT_TOL of zero.
function eigen.det(a)
  local n = require_square(a, "det")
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
    if best <= PIVOT_TOL then
      return 0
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
  return result
end

eigen.determinant = eigen.det

-- Inverse via Gauss-Jordan elimination with partial pivoting.
function eigen.inverse(a)
  local n = require_square(a, "inverse")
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
    if best <= PIVOT_TOL then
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

function eigen.parse_literal(s)
  if type(s) ~= "string" then
    fail("matrix literal must be a string")
  end
  local text = trim(s)
  if text == "" then
    fail("empty matrix literal")
  end
  local row_texts
  if text:sub(1, 1) == "[" and text:sub(-1) == "]" then
    row_texts = {}
    for inner in text:gmatch("%[([^%[%]]*)%]") do
      row_texts[#row_texts + 1] = inner
    end
    if #row_texts == 0 then
      -- Single bracketed form, e.g. "[1,2;3,4]".
      row_texts = split(text:sub(2, -2), ";")
    end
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
