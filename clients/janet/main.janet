# CLI: eigen <op> <a> [b]  |  eigen scale <scalar> <a>
# ops: add sub mul scale transpose det inverse
# Matrices use the literal format "1,2;3,4" (rows ';', entries ',').
#
# This file is concatenated after eigen.janet (the flake package and
# build.sh do that), so the eigen-* functions are in scope directly.

(defn eigen-usage []
  (eprint "usage: eigen <op> <a> [b]")
  (eprint "       eigen scale <scalar> <a>")
  (eprint "ops: add sub mul scale transpose det inverse")
  (os/exit 2))

(def eigen-args (array/slice (dyn :args) 1))

(when (empty? eigen-args) (eigen-usage))
(def eigen-op (eigen-args 0))
(def eigen-n (length eigen-args))

(defn eigen-need [arity]
  (when (not= eigen-n arity) (eigen-usage)))

(def eigen-result
  (try
    (cond
      (= eigen-op "scale")
      (do (eigen-need 3)
          (eigen-format (eigen-scale (eigen-parse-literal (eigen-args 2))
                                     (eigen-parse-scalar (eigen-args 1)))))
      (= eigen-op "det")
      (do (eigen-need 2)
          (eigen-format-number (eigen-det (eigen-parse-literal (eigen-args 1)))))
      (= eigen-op "transpose")
      (do (eigen-need 2)
          (eigen-format (eigen-transpose (eigen-parse-literal (eigen-args 1)))))
      (= eigen-op "inverse")
      (do (eigen-need 2)
          (eigen-format (eigen-inverse (eigen-parse-literal (eigen-args 1)))))
      (or (= eigen-op "add") (= eigen-op "sub") (= eigen-op "mul"))
      (do (eigen-need 3)
          (eigen-format ((if (= eigen-op "add") eigen-add (if (= eigen-op "sub") eigen-sub eigen-mul))
                         (eigen-parse-literal (eigen-args 1))
                         (eigen-parse-literal (eigen-args 2)))))
      (eigen-usage))
    ([err]
     (eprintf "error: %s" err)
     (os/exit 1))))

(print eigen-result)
(os/exit 0)
