-- CLI: lua main.lua <op> <a> [b]   |   lua main.lua scale <scalar> <a>
-- ops: add sub mul transpose det inverse; scale takes a scalar first.
-- Matrices use the literal format "1,2;3,4" (rows ';', entries ',').

local script = arg[0] or ""
local dir = script:match("^(.*/)") or "./"
package.path = dir .. "?.lua;" .. package.path

local eigen = require("eigen")

local function usage()
  io.stderr:write("usage: lua main.lua <op> <a> [b]\n")
  io.stderr:write("       lua main.lua scale <scalar> <a>\n")
  io.stderr:write("ops: add sub mul scale transpose det inverse\n")
  os.exit(2)
end

local op = arg[1]
if op == nil then
  usage()
end

local arity = {
  add = 3,
  sub = 3,
  mul = 3,
  scale = 3,
  transpose = 2,
  det = 2,
  inverse = 2,
}

if arity[op] == nil or #arg ~= arity[op] then
  usage()
end

local function run()
  if op == "scale" then
    local scalar = tonumber(arg[2])
    if scalar == nil then
      error("invalid scalar '" .. tostring(arg[2]) .. "'", 0)
    end
    return eigen.format(eigen.scale(eigen.parse_literal(arg[3]), scalar))
  elseif op == "det" then
    return eigen.format_number(eigen.det(eigen.parse_literal(arg[2])))
  elseif op == "transpose" then
    return eigen.format(eigen.transpose(eigen.parse_literal(arg[2])))
  elseif op == "inverse" then
    return eigen.format(eigen.inverse(eigen.parse_literal(arg[2])))
  else
    local a = eigen.parse_literal(arg[2])
    local b = eigen.parse_literal(arg[3])
    return eigen.format(eigen[op](a, b))
  end
end

local ok, result = pcall(run)
if not ok then
  io.stderr:write("error: " .. tostring(result) .. "\n")
  os.exit(1)
end

print(result)
