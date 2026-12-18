include(joinpath(@__DIR__, "eigen.jl"))
using .EigenMat

function usage()
    println(stderr, "usage: julia main.jl <op> <a> [b]")
    println(stderr, "       julia main.jl scale <scalar> <a>")
end

function _error_msg(e)
    if e isa ErrorException
        return e.msg
    end
    return sprint(showerror, e)
end

function _parse_scalar(text)
    v = tryparse(Float64, text)
    if v === nothing || !isfinite(v)
        throw(ErrorException("bad scalar $(repr(text))"))
    end
    return v
end

function main(args = ARGS)
    if isempty(args)
        usage()
        return 2
    end
    op = args[1]
    try
        if op in ("add", "sub", "mul")
            if length(args) != 3
                usage()
                return 2
            end
            a = EigenMat.parse_literal(args[2])
            b = EigenMat.parse_literal(args[3])
            result = if op == "add"
                EigenMat.add(a, b)
            elseif op == "sub"
                EigenMat.sub(a, b)
            else
                EigenMat.mul(a, b)
            end
            println(EigenMat.format_matrix(result))
        elseif op == "scale"
            if length(args) != 3
                usage()
                return 2
            end
            scalar = _parse_scalar(args[2])
            a = EigenMat.parse_literal(args[3])
            println(EigenMat.format_matrix(EigenMat.scale(a, scalar)))
        elseif op == "transpose"
            if length(args) != 2
                usage()
                return 2
            end
            a = EigenMat.parse_literal(args[2])
            println(EigenMat.format_matrix(EigenMat.transpose(a)))
        elseif op == "det"
            if length(args) != 2
                usage()
                return 2
            end
            a = EigenMat.parse_literal(args[2])
            println(EigenMat.fmt(EigenMat.det(a)))
        elseif op == "inverse"
            if length(args) != 2
                usage()
                return 2
            end
            a = EigenMat.parse_literal(args[2])
            println(EigenMat.format_matrix(EigenMat.inverse(a)))
        else
            usage()
            return 2
        end
    catch e
        println(stderr, "error: ", _error_msg(e))
        return 1
    end
    return 0
end

exit(main())
