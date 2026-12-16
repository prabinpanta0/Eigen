use eigen::{add, det, inverse, mul, scale, sub, transpose, EigenError, Matrix};
use std::path::{Path, PathBuf};

fn read_tokens() -> Vec<String> {
    // cargo test cwd = clients/rust, so "../../tests/vectors.txt" relative.
    let rel = Path::new("../../tests/vectors.txt");
    let path: PathBuf = if rel.exists() {
        rel.to_path_buf()
    } else {
        Path::new(env!("CARGO_MANIFEST_DIR")).join("../../tests/vectors.txt")
    };
    let content = std::fs::read_to_string(&path)
        .unwrap_or_else(|e| panic!("failed to read {}: {}", path.display(), e));
    let mut stripped = String::new();
    for line in content.lines() {
        if line.trim_start().starts_with('#') {
            continue;
        }
        stripped.push_str(line);
        stripped.push('\n');
    }
    stripped
        .split_whitespace()
        .map(|s| s.to_string())
        .collect()
}

fn parse_matrix(tokens: &[String], pos: &mut usize, tag: &str) -> Matrix {
    assert_eq!(&tokens[*pos], tag, "expected '{}' at token {}", tag, *pos);
    *pos += 1;
    let rows: usize = tokens[*pos].parse().expect("rows parse");
    *pos += 1;
    let cols: usize = tokens[*pos].parse().expect("cols parse");
    *pos += 1;
    let n = rows * cols;
    let mut data = Vec::with_capacity(n);
    for _ in 0..n {
        data.push(
            tokens[*pos]
                .parse::<f64>()
                .unwrap_or_else(|_| panic!("bad float {}", tokens[*pos])),
        );
        *pos += 1;
    }
    Matrix::new(rows, cols, data).expect("matrix construction from vectors")
}

fn assert_close(name: &str, got: &Matrix, expect: &Matrix, tol: f64) {
    assert_eq!(
        got.rows(),
        expect.rows(),
        "case {}: row count mismatch",
        name
    );
    assert_eq!(
        got.cols(),
        expect.cols(),
        "case {}: col count mismatch",
        name
    );
    for (i, (g, e)) in got.data().iter().zip(expect.data().iter()).enumerate() {
        assert!(
            (g - e).abs() <= tol,
            "case {}: element {} mismatch: got {}, expect {} (tol {})",
            name,
            i,
            g,
            e,
            tol
        );
    }
}

#[test]
fn shared_vectors() {
    let tokens = read_tokens();
    let mut pos = 0usize;
    let mut count = 0usize;

    while pos < tokens.len() {
        assert_eq!(&tokens[pos], "case", "expected 'case' at token {}", pos);
        pos += 1;
        let name = tokens[pos].clone();
        pos += 1;
        let op = tokens[pos].clone();
        pos += 1;
        let status = tokens[pos].clone();
        pos += 1;
        assert!(
            status == "ok" || status == "error",
            "case {}: bad status {}",
            name,
            status
        );
        let is_ok = status == "ok";
        let mut tol = 1e-9f64;
        let mut scalar: Option<f64> = None;
        while pos < tokens.len()
            && (tokens[pos].starts_with("tol=") || tokens[pos].starts_with("scalar="))
        {
            let tok = &tokens[pos];
            if let Some(v) = tok.strip_prefix("tol=") {
                tol = v.parse().expect("tol parse");
            } else if let Some(v) = tok.strip_prefix("scalar=") {
                scalar = Some(v.parse().expect("scalar parse"));
            }
            pos += 1;
        }

        let a = parse_matrix(&tokens, &mut pos, "a");
        let needs_b = matches!(op.as_str(), "add" | "sub" | "mul");
        let b: Option<Matrix> = if needs_b {
            Some(parse_matrix(&tokens, &mut pos, "b"))
        } else {
            None
        };

        let expect: Option<Matrix> = if is_ok {
            Some(parse_matrix(&tokens, &mut pos, "expect"))
        } else {
            None
        };

        assert_eq!(&tokens[pos], "end", "case {}: expected 'end'", name);
        pos += 1;
        count += 1;

        if op == "det" {
            let result: Result<f64, EigenError> = det(&a);
            if is_ok {
                let expect = expect.expect("det ok case needs expect");
                let got = result.unwrap_or_else(|e| panic!("case {}: det error {}", name, e));
                let want = expect.data()[0];
                assert!(
                    (got - want).abs() <= tol,
                    "case {}: det got {}, expect {} (tol {})",
                    name,
                    got,
                    want,
                    tol
                );
            } else {
                assert!(result.is_err(), "case {}: det expected error, got {:?}", name, result);
            }
            continue;
        }

        let result: Result<Matrix, EigenError> = match op.as_str() {
            "add" => add(&a, b.as_ref().expect("b for add")),
            "sub" => sub(&a, b.as_ref().expect("b for sub")),
            "mul" => mul(&a, b.as_ref().expect("b for mul")),
            "scale" => scale(&a, scalar.expect("scalar for scale case")),
            "transpose" => transpose(&a),
            "inverse" => inverse(&a),
            _ => panic!("case {}: unknown op {}", name, op),
        };

        if is_ok {
            let expect = expect.expect("ok case needs expect");
            let got = result.unwrap_or_else(|e| panic!("case {}: {} error {}", name, op, e));
            assert_close(&name, &got, &expect, tol);
        } else {
            assert!(
                result.is_err(),
                "case {}: expected error, got {:?}",
                name,
                result
            );
        }
    }

    assert_eq!(count, 24, "expected 24 cases in vectors.txt, ran {}", count);
}
