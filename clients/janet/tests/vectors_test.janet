# Runs the shared Eigen test vectors with plain Janet.
# Usage:
#   cat ../eigen.janet tests/vectors_test.janet > /tmp/test.janet
#   janet /tmp/test.janet tests/vectors.txt
# (the flake check and build.sh concatenate eigen.janet likewise)

# Janet's string/split is literal-only; tokenize by scanning:
(defn vt-tokenize [text]
  (def out @[])
  (var start nil)
  (for i 0 (inc (length text))
    (def at-end (= i (length text)))
    (def ch (if at-end nil (string/slice text i (inc i))))
    (def is-ws (or at-end (= ch " ") (= ch "\t") (= ch "\r") (= ch "\n")))
    (if is-ws
      (when start
        (array/push out (string/slice text start i))
        (set start nil))
      (when (nil? start) (set start i))))
  out)

(defn vt-tokens-of-file [path]
  (unless (os/stat path)
    (eprint (string "error: cannot open vectors file '" path "'"))
    (os/exit 1))
  (def lines (string/split "\n" (slurp path)))
  (def kept (filter (fn [line]
                      (def t (string/trim line))
                      (not (and (pos? (length t)) (= (string/slice t 0 1) "#"))))
                    lines))
  (vt-tokenize (string/join kept "\n")))

(def vt-args (array/slice (dyn :args) 1))
(def vt-path (if (empty? vt-args) "../../tests/vectors.txt" (vt-args 0)))
(def vt-toks (vt-tokens-of-file vt-path))
(var vt-pos 0)

(defn vt-peek []
  (if (< vt-pos (length vt-toks)) (vt-toks vt-pos) nil))

(defn vt-next []
  (def t (vt-peek))
  (++ vt-pos)
  t)

(defn vt-number []
  (def t (vt-next))
  (def v (and t (scan-number t)))
  (when (nil? v)
    (eprint (string "error: bad number token in vectors file: " t))
    (os/exit 1))
  (* v 1.0))

(defn vt-read-matrix []
  (def r (vt-number))
  (def c (vt-number))
  (def ri (math/floor r))
  (def ci (math/floor c))
  (when (or (not= r ri) (not= c ci) (neg? ri) (neg? ci))
    (eprint "error: bad dimension token in vectors file")
    (os/exit 1))
  (map (fn [_] (map (fn [_] (vt-number)) (range ci))) (range ri)))

(defn vt-zip [a b]
  (map (fn [i] [(a i) (b i)]) (range (min (length a) (length b)))))

(defn vt-close? [got expected tol]
  (and (eigen-indexable? got)
       (= (length got) (length expected))
       (all (fn [[grow erow]]
              (and (= (length grow) (length erow))
                   (all (fn [[gv ev]]
                          (and (eigen-finite? gv)
                               (<= (math/abs (- gv ev)) tol)))
                        (vt-zip grow erow))))
            (vt-zip got expected))))

(var vt-passed 0)
(var vt-failed 0)

(while (vt-peek)
  (def kw (vt-next))
  (when (not= kw "case")
    (eprint (string "error: expected 'case', got '" kw "'"))
    (os/exit 1))
  (def name (vt-next))
  (def op (vt-next))
  (def status (vt-next))
  (var tol 1e-9)
  (var scalar nil)
  (while (and (vt-peek) (string/find "=" (vt-peek)))
    (def kv (vt-next))
    (def eq (string/find "=" kv))
    (def k (string/slice kv 0 eq))
    (def v (scan-number (string/slice kv (inc eq))))
    (when (= k "tol") (set tol v))
    (when (= k "scalar") (set scalar v)))
  (when (not= (vt-next) "a")
    (eprint (string "error: expected 'a' in case " name))
    (os/exit 1))
  (def a (vt-read-matrix))
  (var b nil)
  (when (= (vt-peek) "b")
    (vt-next)
    (set b (vt-read-matrix)))
  (var expected nil)
  (when (= (vt-peek) "expect")
    (vt-next)
    (set expected (vt-read-matrix)))
  (when (= (vt-peek) "end") (vt-next))
  (var ok-call true)
  (var result nil)
  (try
    (set result
         (cond
           (= op "add") (eigen-add a b)
           (= op "sub") (eigen-sub a b)
           (= op "mul") (eigen-mul a b)
           (= op "scale") (eigen-scale a scalar)
           (= op "transpose") (eigen-transpose a)
           (= op "det") @[@[(eigen-det a)]]
           (= op "inverse") (eigen-inverse a)
           (error (string "unknown op '" op "'"))))
    ([err] (set ok-call false)))
  (def case-ok
    (cond
      (= status "error") (not ok-call)
      (= status "ok") (and ok-call (vt-close? result expected tol))
      true false))
  (if case-ok
    (do (print (string "ok " name)) (++ vt-passed))
    (do (print (string "FAIL " name)) (++ vt-failed))))

(print (string vt-passed " passed, " vt-failed " failed, " (+ vt-passed vt-failed) " total"))
(os/exit (if (pos? vt-failed) 1 0))
