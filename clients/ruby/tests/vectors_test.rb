# Runs the shared Eigen test vectors with plain Ruby (no test framework).
# Usage: ruby tests/vectors_test.rb [path-to-vectors.txt]
# Default path is <repo>/tests/vectors.txt, resolved relative to this
# script (../../tests/vectors.txt relative to the clients/ruby directory).

require_relative "../eigen"

path = ARGV[0] || File.expand_path(File.join(__dir__, "..", "..", "..", "tests", "vectors.txt"))
begin
  content = File.read(path)
rescue SystemCallError => e
  $stderr.puts "error: cannot open vectors file '#{path}': #{e.message}"
  exit 1
end

# Tokenize: skip comment lines (first non-space char '#'), split on whitespace.
tokens = []
content.each_line do |line|
  stripped = line.sub(/\r$/, "")
  next if stripped.match?(/\A\s*#/)
  tokens.concat(stripped.split)
end

pos = 0
peek = -> { tokens[pos] }
next_tok = lambda do
  t = tokens[pos]; pos += 1; t
end

parse_num = lambda do |tok|
  raise "malformed number in vectors file" if tok.nil? || !tok.match?(Eigen::NUMBER_RE)
  Float(tok)
end

read_matrix = lambda do
  rows = parse_num.call(next_tok.call).to_i
  cols = parse_num.call(next_tok.call).to_i
  raise "malformed matrix dimensions in vectors file" if rows <= 0 || cols <= 0
  Array.new(rows) { Array.new(cols) { parse_num.call(next_tok.call) } }
end

def matrices_close(got, expected, tol)
  return false unless got.is_a?(Array) && got.length == expected.length
  expected.each_with_index do |exp_row, i|
    return false unless got[i].is_a?(Array) && got[i].length == exp_row.length
    exp_row.each_with_index do |ev, j|
      v = got[i][j]
      return false unless (v.is_a?(Integer) || v.is_a?(Float)) && v.to_f.finite?
      return false if (v.to_f - ev).abs > tol
    end
  end
  true
end

passed = 0; failed = 0
while !peek.call.nil?
  kw = next_tok.call
  unless kw == "case"
    $stderr.puts "error: expected 'case', got '#{kw}'"; exit 1
  end
  name = next_tok.call; op = next_tok.call; status = next_tok.call
  tol = 1e-9; scalar = nil
  while !peek.call.nil? && peek.call.match?(/\A\w+=/)
    kv = next_tok.call; k, v = kv.split("=", 2)
    tol = Float(v) if k == "tol"
    scalar = Float(v) if k == "scalar"
  end
  raise "expected 'a' in case #{name}" unless next_tok.call == "a"
  a = read_matrix.call
  b = nil
  if peek.call == "b"; next_tok.call; b = read_matrix.call; end
  expected = nil
  if peek.call == "expect"; next_tok.call; expected = read_matrix.call; end
  next_tok.call if peek.call == "end"

  compute = lambda do
    case op
    when "add" then Eigen.add(a, b)
    when "sub" then Eigen.sub(a, b)
    when "mul" then Eigen.mul(a, b)
    when "scale" then Eigen.scale(a, scalar)
    when "transpose" then Eigen.transpose(a)
    when "det" then [[Eigen.det(a)]]
    when "inverse" then Eigen.inverse(a)
    else raise ArgumentError, "unknown op '#{op}'"
    end
  end

  ok_call = true; result = nil
  begin
    result = compute.call
  rescue StandardError
    ok_call = false
  end
  case_ok = (status == "error") ? !ok_call : (status == "ok" && ok_call && matrices_close(result, expected, tol))

  if case_ok; puts "ok #{name}"; passed += 1
  else; puts "FAIL #{name}"; failed += 1; end
end
puts "#{passed} passed, #{failed} failed, #{passed + failed} total"
exit(failed > 0 ? 1 : 0)
