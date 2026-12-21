# CLI: ruby main.rb <op> <a> [b]  |  ruby main.rb scale <scalar> <a>
# ops: add sub mul scale transpose det inverse; scale takes a scalar first.
# Matrices use the literal format "1,2;3,4" (rows ';', entries ',').

require_relative "eigen"

def usage
  $stderr.puts "usage: ruby main.rb <op> <a> [b]"
  $stderr.puts "       ruby main.rb scale <scalar> <a>"
  $stderr.puts "ops: add sub mul scale transpose det inverse"
  exit 2
end

op = ARGV[0]
usage if op.nil?
arity = { "add" => 3, "sub" => 3, "mul" => 3, "scale" => 3, "transpose" => 2, "det" => 2, "inverse" => 2 }
usage if !arity.key?(op) || ARGV.length != arity[op]

begin
  result =
    case op
    when "scale"
      tok = ARGV[1].strip
      raise ArgumentError, "invalid scalar '#{ARGV[1]}'" unless tok.match?(Eigen::NUMBER_RE)
      scalar = Float(tok)
      raise ArgumentError, "invalid scalar '#{ARGV[1]}'" unless scalar.finite?
      Eigen.format(Eigen.scale(Eigen.parse_literal(ARGV[2]), scalar))
    when "det"
      Eigen.format_number(Eigen.det(Eigen.parse_literal(ARGV[1])))
    when "transpose"
      Eigen.format(Eigen.transpose(Eigen.parse_literal(ARGV[1])))
    when "inverse"
      Eigen.format(Eigen.inverse(Eigen.parse_literal(ARGV[1])))
    else
      a = Eigen.parse_literal(ARGV[1]); b = Eigen.parse_literal(ARGV[2])
      Eigen.format(Eigen.public_send(op, a, b))
    end
rescue StandardError => e
  $stderr.puts "error: #{e.message}"
  exit 1
end
puts result
