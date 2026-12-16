use eigen::{det, inverse, mul, parse_literal, scale, transpose, EigenError, Matrix};
use eigen::{add, sub};
use std::process::exit;

fn sanitize(s: &str) -> String {
    s.chars()
        .map(|c| if c.is_control() { '?' } else { c })
        .collect()
}

fn print_usage(prog: &str) {
    let prog = sanitize(prog);
    eprintln!("usage: {} <op> <a> [b]", prog);
    eprintln!("       {} scale <scalar> <a>", prog);
    eprintln!("ops: add sub mul transpose det inverse (a, b are literals like \"1,2;3,4\")");
}

fn fail(e: &EigenError) -> ! {
    eprintln!("error: {}", e);
    exit(1)
}

fn parse_arg(s: &str) -> Matrix {
    match parse_literal(s) {
        Ok(m) => m,
        Err(e) => fail(&e),
    }
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let prog = args.first().map(|s| s.as_str()).unwrap_or("eigen");
    if args.len() < 2 {
        print_usage(prog);
        exit(2);
    }
    let op = args[1].as_str();
    match op {
        "add" | "sub" | "mul" => {
            if args.len() != 4 {
                print_usage(prog);
                exit(2);
            }
            let a = parse_arg(&args[2]);
            let b = parse_arg(&args[3]);
            let result = match op {
                "add" => add(&a, &b),
                "sub" => sub(&a, &b),
                _ => mul(&a, &b),
            };
            match result {
                Ok(m) => println!("{}", m),
                Err(e) => fail(&e),
            }
        }
        "transpose" | "det" | "inverse" => {
            if args.len() != 3 {
                print_usage(prog);
                exit(2);
            }
            let a = parse_arg(&args[2]);
            match op {
                "transpose" => match transpose(&a) {
                    Ok(m) => println!("{}", m),
                    Err(e) => fail(&e),
                },
                "det" => match det(&a) {
                    Ok(d) => println!("{}", d),
                    Err(e) => fail(&e),
                },
                _ => match inverse(&a) {
                    Ok(m) => println!("{}", m),
                    Err(e) => fail(&e),
                },
            }
        }
        "scale" => {
            if args.len() != 4 {
                print_usage(prog);
                exit(2);
            }
            let scalar: f64 = match args[2].parse::<f64>() {
                Ok(v) if v.is_finite() => v,
                Ok(_) => {
                    eprintln!(
                        "error: invalid scalar '{}': {}",
                        sanitize(&args[2]),
                        EigenError::NonFiniteEntry
                    );
                    exit(1);
                }
                Err(e) => {
                    eprintln!(
                        "error: invalid scalar '{}': {}",
                        sanitize(&args[2]),
                        e
                    );
                    exit(1);
                }
            };
            let a = parse_arg(&args[3]);
            match scale(&a, scalar) {
                Ok(m) => println!("{}", m),
                Err(e) => fail(&e),
            }
        }
        _ => {
            print_usage(prog);
            exit(2);
        }
    }
}
