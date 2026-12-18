include(joinpath(@__DIR__, "..", "eigen.jl"))
using .EigenMat

const VECTORS_PATH = length(ARGS) >= 1 ? ARGS[1] :
    joinpath(@__DIR__, "..", "..", "..", "tests", "vectors.txt")

function tokenize(path)
    tokens = String[]
    for line in eachline(path)
        stripped = strip(line)
        if startswith(stripped, "#")
            continue
        end
        for token in split(stripped)
            if startswith(token, "#")
                break
            end
            push!(tokens, String(token))
        end
    end
    return tokens
end

struct VecCase
    name::String
    op::String
    status::String
    tol::Float64
    scalar::Union{Nothing, Float64}
    a::Union{Nothing, Matrix{Float64}}
    b::Union{Nothing, Matrix{Float64}}
    expect::Union{Nothing, Matrix{Float64}}
end

function parse_cases(tokens)
    cases = VecCase[]
    pos = Ref(1)
    n = length(tokens)
    take!() = begin
        t = tokens[pos[]]
        pos[] += 1
        return t
    end
    function take_matrix()
        rows = parse(Int, take!())
        cols = parse(Int, take!())
        values = [parse(Float64, take!()) for _ in 1:(rows * cols)]
        return EigenMat.from_flat(rows, cols, values)
    end
    while pos[] <= n
        keyword = take!()
        if keyword != "case"
            error("expected 'case', got $(repr(keyword)) at token $(pos[] - 1)")
        end
        name = take!()
        op = take!()
        status = take!()
        tol = 1e-9
        scalar = nothing
        while pos[] <= n && occursin('=', tokens[pos[]])
            tok = take!()
            parts = split(tok, '='; limit=2)
            key = parts[1]
            value = parts[2]
            if key == "tol"
                tol = parse(Float64, value)
            elseif key == "scalar"
                scalar = parse(Float64, value)
            else
                error("unknown case option $(repr(key)) in case $name")
            end
        end
        a = nothing
        b = nothing
        expect = nothing
        while true
            tag = take!()
            if tag == "end"
                break
            elseif tag == "a"
                a = take_matrix()
            elseif tag == "b"
                b = take_matrix()
            elseif tag == "expect"
                expect = take_matrix()
            else
                error("unknown tag $(repr(tag)) in case $name")
            end
        end
        push!(cases, VecCase(name, op, status, tol, scalar, a, b, expect))
    end
    return cases
end

function run_case(c::VecCase)
    a = c.a
    if a === nothing
        throw(ErrorException("case $(c.name) has no operand a"))
    end
    if c.op == "add"
        return EigenMat.add(a, c.b)
    elseif c.op == "sub"
        return EigenMat.sub(a, c.b)
    elseif c.op == "mul"
        return EigenMat.mul(a, c.b)
    elseif c.op == "scale"
        if c.scalar === nothing
            throw(ErrorException("scale case $(c.name) lacks scalar="))
        end
        return EigenMat.scale(a, c.scalar)
    elseif c.op == "transpose"
        return EigenMat.transpose(a)
    elseif c.op == "det"
        return Matrix{Float64}(reshape([EigenMat.det(a)], 1, 1))
    elseif c.op == "inverse"
        return EigenMat.inverse(a)
    else
        throw(ErrorException("unknown op $(repr(c.op))"))
    end
end

_errmsg(e) = e isa ErrorException ? e.msg : sprint(showerror, e)

function main()
    if !isfile(VECTORS_PATH)
        println("FAIL vectors: missing $VECTORS_PATH")
        println("summary: 0 passed, 1 failed (0 total)")
        return 1
    end
    cases = try
        parse_cases(tokenize(VECTORS_PATH))
    catch e
        println("FAIL parse: $(_errmsg(e))")
        println("summary: 0 passed, 1 failed (0 total)")
        return 1
    end

    passed = 0
    failed = 0
    for c in cases
        if c.status == "error"
            # Only an EigenMat rejection (ErrorException) counts as the
            # expected error; unrelated exceptions (MethodError, bugs)
            # are failures. Formatting happens outside the try.
            outcome = try
                (:ok, run_case(c))
            catch e
                (:err, e)
            end
            if outcome[1] === :err && outcome[2] isa ErrorException
                println("ok $(c.name)")
                passed += 1
            elseif outcome[1] === :err
                println("FAIL $(c.name): unexpected exception $(_errmsg(outcome[2]))")
                failed += 1
            else
                println("FAIL $(c.name): expected error, got $(EigenMat.format_matrix(outcome[2]))")
                failed += 1
            end
        elseif c.status == "ok"
            try
                result = run_case(c)
                expect = c.expect
                if expect === nothing
                    println("FAIL $(c.name): missing expect")
                    failed += 1
                elseif size(result) != size(expect)
                    println("FAIL $(c.name): got size $(size(result)), expect $(size(expect))")
                    failed += 1
                else
                    maxdiff = 0.0
                    for i in eachindex(result)
                        maxdiff = max(maxdiff, abs(result[i] - expect[i]))
                    end
                    if maxdiff <= c.tol
                        println("ok $(c.name)")
                        passed += 1
                    else
                        println("FAIL $(c.name): got $(EigenMat.format_matrix(result)), " *
                                "expect $(EigenMat.format_matrix(expect)) (tol=$(c.tol))")
                        failed += 1
                    end
                end
            catch e
                println("FAIL $(c.name): $(_errmsg(e))")
                failed += 1
            end
        else
            println("FAIL $(c.name): unknown status $(repr(c.status))")
            failed += 1
        end
    end

    total = passed + failed
    println("summary: $passed/$total passed, $failed failed")
    return failed > 0 ? 1 : 0
end

exit(main())
