// Driver for the shared test vectors in tests/vectors.txt.
// Token-stream format documented at the top of that file; the same file
// drives the Python, Go, Rust, and Java test suites.

#include "matcalc.h"

#include <cmath>
#include <fstream>
#include <iostream>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

namespace {

struct matrix {
    std::size_t rows = 0;
    std::size_t cols = 0;
    std::vector<double> data;
};

struct token_stream {
    std::vector<std::string> tokens;
    std::size_t pos = 0;

    std::string next() {
        if (pos >= tokens.size()) {
            throw std::runtime_error("unexpected end of vectors file");
        }
        return tokens[pos++];
    }
    bool at_end() const { return pos >= tokens.size(); }
    double next_double() { return std::stod(next()); }
    std::size_t next_dim() { return static_cast<std::size_t>(std::stoul(next())); }
    matrix next_matrix() {
        matrix m;
        m.rows = next_dim();
        m.cols = next_dim();
        m.data.reserve(m.rows * m.cols);
        for (std::size_t i = 0; i < m.rows * m.cols; ++i) {
            m.data.push_back(next_double());
        }
        return m;
    }
};

std::vector<std::string> read_tokens(const char* path) {
    std::ifstream in(path);
    if (!in) {
        throw std::runtime_error(std::string("cannot open ") + path);
    }
    std::vector<std::string> tokens;
    std::string line;
    while (std::getline(in, line)) {
        if (!line.empty() && line[0] == '#') {
            continue;
        }
        std::istringstream ss(line);
        std::string tok;
        while (ss >> tok) {
            tokens.push_back(tok);
        }
    }
    return tokens;
}

bool close_enough(const matrix& got, const matrix& want, double tol) {
    if (got.rows != want.rows || got.cols != want.cols ||
        got.data.size() != want.data.size()) {
        return false;
    }
    for (std::size_t i = 0; i < got.data.size(); ++i) {
        // !(abs <= tol) form: NaN comparisons are false, so a NaN
        // result must fail rather than slip through (abs > tol is
        // false for NaN).
        if (!(std::abs(got.data[i] - want.data[i]) <= tol)) {
            return false;
        }
    }
    return true;
}

}  // namespace

int main(int argc, char** argv) {
    if (argc != 2) {
        std::cerr << "usage: eigen_cpp_tests <vectors.txt>\n";
        return 2;
    }
    try {
        token_stream ts{read_tokens(argv[1])};
        int passed = 0;
        int failed = 0;
        while (!ts.at_end()) {
            std::string kw = ts.next();
            if (kw != "case") {
                throw std::runtime_error("expected 'case', got '" + kw + "'");
            }
            std::string name = ts.next();
            std::string op = ts.next();
            std::string status = ts.next();
            double tol = 1e-9;
            double scalar = 0.0;
            while (!ts.at_end() && ts.tokens[ts.pos].find('=') != std::string::npos) {
                std::string kv = ts.next();
                if (kv.rfind("tol=", 0) == 0) {
                    tol = std::stod(kv.substr(4));
                } else if (kv.rfind("scalar=", 0) == 0) {
                    scalar = std::stod(kv.substr(7));
                }
            }
            if (ts.next() != "a") throw std::runtime_error(name + ": expected 'a'");
            matrix a = ts.next_matrix();
            matrix b;
            bool has_b = (op == "add" || op == "sub" || op == "mul");
            if (has_b) {
                if (ts.next() != "b") throw std::runtime_error(name + ": expected 'b'");
                b = ts.next_matrix();
            }
            matrix expect;
            if (status == "ok") {
                if (ts.next() != "expect") {
                    throw std::runtime_error(name + ": expected 'expect'");
                }
                expect = ts.next_matrix();
            }
            if (ts.next() != "end") throw std::runtime_error(name + ": expected 'end'");

            matrix out;
            eigen_status st = EIGEN_OK;
            auto binary = [&](auto fn, std::size_t r, std::size_t c) {
                out = matrix{r, c, std::vector<double>(r * c, 0.0)};
                return fn(a.rows, a.cols, a.data.data(), b.rows, b.cols,
                          b.data.data(), out.data.data());
            };
            auto unary = [&](auto fn, std::size_t r, std::size_t c) {
                out = matrix{r, c, std::vector<double>(r * c, 0.0)};
                return fn(a.rows, a.cols, a.data.data(), out.data.data());
            };
            if (op == "add") {
                st = binary(eigen_add, a.rows, a.cols);
            } else if (op == "sub") {
                st = binary(eigen_sub, a.rows, a.cols);
            } else if (op == "mul") {
                // Always allocate a.rows*b.cols so a dimension mismatch
                // exercises EIGEN_ERR_DIM, not the null-buffer BADARG path.
                st = binary(eigen_mul, a.rows, b.cols);
            } else if (op == "scale") {
                out = matrix{a.rows, a.cols,
                             std::vector<double>(a.rows * a.cols, 0.0)};
                st = eigen_scale(a.rows, a.cols, a.data.data(), scalar,
                                 out.data.data());
            } else if (op == "transpose") {
                st = unary(eigen_transpose, a.cols, a.rows);
            } else if (op == "det") {
                out = matrix{1, 1, std::vector<double>(1, 0.0)};
                st = eigen_det(a.rows, a.cols, a.data.data(), out.data.data());
            } else if (op == "inverse") {
                st = unary(eigen_inverse, a.rows, a.cols);
            } else {
                throw std::runtime_error(name + ": unknown op '" + op + "'");
            }

            bool ok = (status == "ok")
                          ? (st == EIGEN_OK && close_enough(out, expect, tol))
                          : (st != EIGEN_OK);
            if (ok) {
                ++passed;
                std::cout << "ok " << name << "\n";
            } else {
                ++failed;
                std::cout << "FAIL " << name << " (status=" << eigen_status_str(st)
                          << ")\n";
            }
        }
        std::cout << passed << " passed, " << failed << " failed\n";
        return failed == 0 ? 0 : 1;
    } catch (const std::exception& e) {
        std::cerr << "error: " << e.what() << "\n";
        return 2;
    }
}
