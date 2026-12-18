-- Unit tests for Sourcery review fixes: integer-overflow wrap, non-finite
-- results, sparse tables, malformed bracketed literals, and the
-- scale-aware pivot tolerance in det/inverse.
-- Usage (from clients/lua): lua tests/eigen_test.lua
-- (via nix: nix run nixpkgs#lua5_4 -- tests/eigen_test.lua)

local script = arg[0] or ""
local dir = script:match("^(.*/)") or "./"
package.path = dir .. "../?.lua;" .. dir .. "?.lua;" .. "./?.lua;" .. package.path

local eigen = require("eigen")

local passed, failed = 0, 0

local function check(name, ok, detail)
  if ok then
    print("ok " .. name)
    passed = passed + 1
  else
    print("FAIL " .. name .. (detail and (" -- " .. detail) or ""))
    failed = failed + 1
  end
end

local function expect_error(name, fn)
  local ok, err = pcall(fn)
  check(name, not ok, ok and "expected error, got success" or nil)
  if ok then
    print("  result: " .. tostring(err))
  end
end

local function is_finite(v)
  return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function approx(a, b)
  return type(a) == "number" and is_finite(a) and math.abs(a - b) <= 1e-9 * math.max(1, math.abs(b))
end

-- 1. Integer overflow must not wrap (results are correct floats, not negative).
do
  local r = eigen.add({{math.maxinteger}}, {{math.maxinteger}})
  check("add_maxinteger_no_wrap",
    is_finite(r[1][1]) and r[1][1] > 0 and approx(r[1][1], (math.maxinteger * 1.0) * 2),
    tostring(r[1][1]))
  check("add_maxinteger_is_float", math.type(r[1][1]) == "float")

  local r2 = eigen.sub({{math.mininteger}}, {{math.maxinteger}})
  check("sub_overflow_no_wrap",
    is_finite(r2[1][1]) and r2[1][1] < 0 and approx(r2[1][1], (math.mininteger * 1.0) - (math.maxinteger * 1.0)),
    tostring(r2[1][1]))

  local r3 = eigen.mul({{math.maxinteger}}, {{2}})
  check("mul_maxinteger_no_wrap",
    is_finite(r3[1][1]) and r3[1][1] > 0 and approx(r3[1][1], (math.maxinteger * 1.0) * 2),
    tostring(r3[1][1]))

  local r4 = eigen.scale({{math.maxinteger}}, 2)
  check("scale_maxinteger_no_wrap",
    is_finite(r4[1][1]) and r4[1][1] > 0 and approx(r4[1][1], (math.maxinteger * 1.0) * 2),
    tostring(r4[1][1]))
end

-- Formatter still trims integral floats.
check("format_number_2_0", eigen.format_number(2.0) == "2", eigen.format_number(2.0))
check("format_integral_floats", eigen.format({{2, 2.5}, {3.0, -4}}) == "2,2.5;3,-4",
  eigen.format({{2, 2.5}, {3.0, -4}}))

-- 2. Non-finite results must be rejected, not returned.
expect_error("mul_inf_rejected", function()
  return eigen.mul({{1e308}}, {{10}})
end)
expect_error("add_inf_rejected", function()
  return eigen.add({{1e308}}, {{1e308}})
end)
expect_error("sub_inf_rejected", function()
  return eigen.sub({{-1e308}}, {{1e308}})
end)
expect_error("scale_inf_rejected", function()
  return eigen.scale({{1e308}}, 10)
end)
expect_error("det_inf_rejected", function()
  return eigen.det({{1e308, 0}, {0, 1e308}})
end)
expect_error("nan_input_rejected", function()
  return eigen.add({{0 / 0}}, {{1}})
end)
expect_error("inf_input_rejected", function()
  return eigen.format({{math.huge}})
end)

-- 3. Sparse tables (holes) must be rejected.
do
  local sparse_rows = {}
  sparse_rows[1] = {1, 2}
  sparse_rows[3] = {3, 4} -- hole at index 2
  expect_error("sparse_rows_rejected", function()
    return eigen.add(sparse_rows, sparse_rows)
  end)
  expect_error("sparse_rows_format_rejected", function()
    return eigen.format(sparse_rows)
  end)

  local sparse_row = {}
  sparse_row[1] = 1
  sparse_row[3] = 3 -- hole at index 2
  local m = {{1, 2}, sparse_row}
  expect_error("sparse_row_rejected", function()
    return eigen.mul(m, m)
  end)

  local extra_key = {{1, 2}, {3, 4}}
  extra_key["x"] = 1
  expect_error("extra_key_rejected", function()
    return eigen.format(extra_key)
  end)

  local zero_key = {{1, 2}}
  zero_key[1][0] = 9
  expect_error("zero_key_rejected", function()
    return eigen.format(zero_key)
  end)
end

-- 4. Malformed bracketed literals must be rejected; valid forms still parse.
local bad_literals = {
  "[[1,2]] junk [[3,4]]",
  "x[[1,2]]",
  "[[1,2]],",
  "[[1,2],[3,4]] extra",
  "[[1,2]]junk",
  "[[1,2],]",
  "[[1,2]",
  "[1,2;3,4",
  "[[1,2][3,4]]",
  "[[1,2] junk [3,4]]",
  "[1,2]]",
  "[[1,2],[3,4]",
  "1,2]",
}
for _, lit in ipairs(bad_literals) do
  expect_error("bad_literal " .. lit, function()
    return eigen.parse_literal(lit)
  end)
end

local function parse_eq(lit, expected)
  local ok, m = pcall(eigen.parse_literal, lit)
  if not ok then
    return false, tostring(m)
  end
  for i = 1, #expected do
    for j = 1, #expected[i] do
      if m[i][j] ~= expected[i][j] then
        return false, "entry mismatch at " .. i .. "," .. j
      end
    end
  end
  return #m == #expected
end

check("valid_nested", parse_eq("[[1,2],[3,4]]", {{1, 2}, {3, 4}}))
check("valid_nested_spaces", parse_eq(" [[1,2], [3,4]] ", {{1, 2}, {3, 4}}))
check("valid_single_row_nested", parse_eq("[[1,2]]", {{1, 2}}))
check("valid_single_bracketed", parse_eq("[1,2;3,4]", {{1, 2}, {3, 4}}))
check("valid_single_bracket", parse_eq("[1,2]", {{1, 2}}))
check("valid_plain", parse_eq("1,2;3,4", {{1, 2}, {3, 4}}))

-- 5. Scale-aware pivot tolerance: eps = 1e-12 * max|a_ij| over the input
-- (eps = 0 for the all-zero matrix); pivot <= eps is singular.
do
  check("det_tiny_1x1", eigen.det({{1e-13}}) == 1e-13,
    tostring(eigen.det({{1e-13}})))

  local ok, inv = pcall(eigen.inverse, {{1e-13}})
  check("inverse_tiny_1x1_ok", ok and approx(inv[1][1], 1e13),
    ok and tostring(inv[1][1]) or tostring(inv))

  check("det_scaled_singular",
    eigen.det({{1e13, 2e13}, {2e13, 4e13}}) == 0.0,
    tostring(eigen.det({{1e13, 2e13}, {2e13, 4e13}})))
  expect_error("inverse_scaled_singular", function()
    return eigen.inverse({{1e13, 2e13}, {2e13, 4e13}})
  end)

  check("det_zero_matrix", eigen.det({{0, 0}, {0, 0}}) == 0.0,
    tostring(eigen.det({{0, 0}, {0, 0}})))
  expect_error("inverse_zero_matrix", function()
    return eigen.inverse({{0, 0}, {0, 0}})
  end)
end

print(string.format("%d passed, %d failed, %d total", passed, failed, passed + failed))
os.exit(failed > 0 and 1 or 0)
