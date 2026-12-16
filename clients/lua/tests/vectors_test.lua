-- Runs the shared Eigen test vectors with plain Lua (no test framework).
-- Usage: lua tests/vectors_test.lua [path-to-vectors.txt]
-- Default path "../../tests/vectors.txt" is relative to the clients/lua cwd.

local script = arg[0] or ""
local dir = script:match("^(.*/)") or "./"
package.path = dir .. "../?.lua;" .. dir .. "?.lua;" .. "./?.lua;" .. package.path

local eigen = require("eigen")

local path = arg[1] or "../../tests/vectors.txt"

local fh, ferr = io.open(path, "r")
if not fh then
  io.stderr:write("error: cannot open vectors file '" .. path .. "': " .. tostring(ferr) .. "\n")
  os.exit(1)
end
local content = fh:read("*a")
fh:close()

-- Tokenize: skip comment lines (first non-space char '#'), split on whitespace.
local tokens = {}
for line in (content .. "\n"):gmatch("(.-)\n") do
  local stripped = line:gsub("\r$", "")
  if not stripped:match("^%s*#") then
    for tok in stripped:gmatch("%S+") do
      tokens[#tokens + 1] = tok
    end
  end
end

local pos = 1
local function peek()
  return tokens[pos]
end
local function next_tok()
  local t = tokens[pos]
  pos = pos + 1
  return t
end

local function read_matrix()
  -- Current token should be a rows count after a header like "a"/"b"/"expect".
  local rows = tonumber(next_tok())
  local cols = tonumber(next_tok())
  if rows == nil or cols == nil then
    error("malformed matrix dimensions in vectors file")
  end
  local m = {}
  for i = 1, rows do
    local row = {}
    for j = 1, cols do
      local v = tonumber(next_tok())
      if v == nil then
        error("malformed matrix entry in vectors file")
      end
      row[j] = v
    end
    m[i] = row
  end
  return m
end

local function matrices_close(got, expected, tol)
  if type(got) ~= "table" or #got ~= #expected then
    return false
  end
  for i = 1, #expected do
    if type(got[i]) ~= "table" or #got[i] ~= #expected[i] then
      return false
    end
    for j = 1, #expected[i] do
      local v = got[i][j]
      -- NaN/inf must fail: NaN > tol is false, so a bare abs diff check passes them.
      if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
        return false
      end
      if math.abs(v - expected[i][j]) > tol then
        return false
      end
    end
  end
  return true
end

local passed, failed = 0, 0

while peek() ~= nil do
  local kw = next_tok()
  if kw ~= "case" then
    io.stderr:write("error: expected 'case', got '" .. tostring(kw) .. "'\n")
    os.exit(1)
  end
  local name = next_tok()
  local op = next_tok()
  local status = next_tok()
  local tol = 1e-9
  local scalar = nil
  while peek() ~= nil and peek():match("^[%w_]+=") do
    local kv = next_tok()
    local k, v = kv:match("^([%w_]+)=(.*)$")
    if k == "tol" then
      tol = tonumber(v)
    elseif k == "scalar" then
      scalar = tonumber(v)
    end
  end

  if next_tok() ~= "a" then error("expected 'a' in case " .. tostring(name)) end
  local a = read_matrix()
  local b = nil
  if peek() == "b" then
    next_tok()
    b = read_matrix()
  end
  local expected = nil
  if peek() == "expect" then
    next_tok()
    expected = read_matrix()
  end
  if peek() == "end" then
    next_tok()
  end

  local function compute()
    if op == "add" then return eigen.add(a, b)
    elseif op == "sub" then return eigen.sub(a, b)
    elseif op == "mul" then return eigen.mul(a, b)
    elseif op == "scale" then return eigen.scale(a, scalar)
    elseif op == "transpose" then return eigen.transpose(a)
    elseif op == "det" then return { { eigen.det(a) } }
    elseif op == "inverse" then return eigen.inverse(a)
    else error("unknown op '" .. tostring(op) .. "'", 0) end
  end

  local ok_call, result = pcall(compute)
  local case_ok
  if status == "error" then
    case_ok = not ok_call
  elseif status == "ok" then
    case_ok = ok_call and matrices_close(result, expected, tol)
  else
    case_ok = false
  end

  if case_ok then
    print("ok " .. name)
    passed = passed + 1
  else
    print("FAIL " .. name)
    failed = failed + 1
  end
end

print(string.format("%d passed, %d failed, %d total", passed, failed, passed + failed))
os.exit(failed > 0 and 1 or 0)
