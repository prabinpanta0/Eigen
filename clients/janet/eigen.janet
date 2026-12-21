# Pure-Janet (stdlib only) dense matrix library.
# Matrices are arrays of arrays of numbers: @[@[1 2] @[3 4]].
# Literal format: rows ';', entries ',' e.g. "1,2;3,4".
# Validation failures raise (error "eigen: ...").

(var eigen-pivot-rel-tol 1e-12)

(defn eigen-fail [msg]
  (error (string "eigen: " msg)))

(defn eigen-finite? [x]
  (and (number? x) (= (- x x) 0)))

(defn eigen-indexable? [x]
  (or (array? x) (tuple? x) (string? x) (buffer? x)))

(defn eigen-validate [m]
  # Returns [rows cols] or errors. Entries must be finite numbers.
  (when (or (not (eigen-indexable? m)) (zero? (length m)))
    (eigen-fail "matrix must be a non-empty array of rows"))
  (var cols -1)
  (loop [row :in m]
    (when (not (eigen-indexable? row))
      (eigen-fail "matrix rows must be arrays of numbers"))
    (when (zero? (length row))
      (eigen-fail "matrix rows must be non-empty"))
    (if (neg? cols)
      (set cols (length row))
      (when (not= (length row) cols)
        (eigen-fail "ragged matrix: rows have different lengths")))
    (loop [v :in row]
      (when (not (eigen-finite? v))
        (eigen-fail "matrix entry must be a finite number"))))
  [(length m) cols])

(defn eigen-shape [r c] (string r "x" c))

(defn eigen-to-float-row [row]
  (map |(* $ 1.0) row))

(defn eigen-copy [m]
  (map eigen-to-float-row m))

(defn eigen-add [a b]
  (def [ar ac] (eigen-validate a))
  (def [br bc] (eigen-validate b))
  (when (or (not= ar br) (not= ac bc))
    (eigen-fail (string "dimension mismatch in add: " (eigen-shape ar ac) " vs " (eigen-shape br bc))))
  (map (fn [ra rb] (map (fn [x y] (* (+ x y) 1.0)) ra rb)) a b))

(defn eigen-sub [a b]
  (def [ar ac] (eigen-validate a))
  (def [br bc] (eigen-validate b))
  (when (or (not= ar br) (not= ac bc))
    (eigen-fail (string "dimension mismatch in sub: " (eigen-shape ar ac) " vs " (eigen-shape br bc))))
  (map (fn [ra rb] (map (fn [x y] (* (- x y) 1.0)) ra rb)) a b))

(defn eigen-mul [a b]
  (def [ar ac] (eigen-validate a))
  (def [br bc] (eigen-validate b))
  (when (not= ac br)
    (eigen-fail (string "dimension mismatch in mul: " (eigen-shape ar ac) " vs " (eigen-shape br bc))))
  (map (fn [row]
         (map (fn [j]
                (var s 0.0)
                (for k 0 ac
                  (set s (+ s (* (row k) ((b k) j)))))
                s)
              (range bc)))
       a))

(defn eigen-scale [m s]
  (eigen-validate m)
  (when (not (eigen-finite? s))
    (eigen-fail "scalar must be a finite number"))
  (map (fn [row] (map (fn [v] (* v (* s 1.0))) row)) m))

(defn eigen-transpose [m]
  (def [r c] (eigen-validate m))
  (map (fn [j] (map (fn [row] (* (row j) 1.0)) m)) (range c)))

(defn eigen-require-square [m op]
  (def [r c] (eigen-validate m))
  (when (not= r c)
    (eigen-fail (string op " requires a square matrix, got " (eigen-shape r c))))
  r)

(defn eigen-pivot-eps [m]
  (var scale 0.0)
  (loop [row :in m]
    (loop [v :in row]
      (set scale (max scale (math/abs (* v 1.0))))))
  (* eigen-pivot-rel-tol scale))

(defn eigen-det [m]
  (def n (eigen-require-square m "det"))
  (def eps (eigen-pivot-eps m))
  (var w (eigen-copy m))
  (var result 1.0)
  (var singular false)
  (label eigen-det-singular
    (for col 0 n
    (var pivrow col)
    (var best (math/abs ((w col) col)))
    (for r col n
      (def v (math/abs ((w r) col)))
      (when (> v best)
        (set best v) (set pivrow r)))
    (when (<= best eps)
      (set singular true)
      (break eigen-det-singular))
    (when (not= pivrow col)
      (def tmp (w col))
      (put w col (w pivrow))
      (put w pivrow tmp)
      (set result (- result)))
    (def piv ((w col) col))
    (set result (* result piv))
    (for r (inc col) n
      (def factor (/ ((w r) col) piv))
      (when (not= factor 0.0)
        (put w r (map (fn [x y] (* (- x (* factor y)) 1.0)) (w r) (w col))))))
    result)
  (def det-val (if singular 0.0 result))
  (when (not (eigen-finite? det-val))
    (eigen-fail "det result must be a finite number"))
  det-val)

(defn eigen-inverse [m]
  (def n (eigen-require-square m "inverse"))
  (def eps (eigen-pivot-eps m))
  (var aug (map (fn [i]
                  (array/concat (eigen-to-float-row (m i))
                                (map (fn [j] (if (= i j) 1.0 0.0)) (range n))))
                (range n)))
  (for col 0 n
    (var pivrow col)
    (var best (math/abs ((aug col) col)))
    (for r col n
      (def v (math/abs ((aug r) col)))
      (when (> v best)
        (set best v) (set pivrow r)))
    (when (<= best eps)
      (eigen-fail "singular matrix: no inverse exists"))
    (when (not= pivrow col)
      (def tmp (aug col))
      (put aug col (aug pivrow))
      (put aug pivrow tmp))
    (def piv ((aug col) col))
    (put aug col (map (fn [v] (/ v piv)) (aug col)))
    (for r 0 n
      (when (not= r col)
        (def factor ((aug r) col))
        (when (not= factor 0)
          (put aug r (map (fn [x y] (* (- x (* factor y)) 1.0)) (aug r) (aug col)))))))
  (def out (map (fn [row] (array/slice row n)) aug))
  (eigen-validate out)
  out)

# ---------------------------------------------------------------------------
# Numbers and literals: rows ';', entries ',' e.g. "1,2;3,4".
# ---------------------------------------------------------------------------

(defn eigen-format-number [value]
  (when (not (eigen-finite? value))
    (eigen-fail "value to format must be a finite number"))
  (def v (* value 1.0))
  (if (= v 0.0)
    "0"
    (string/format "%.12g" v)))

(defn eigen-format [m]
  (eigen-validate m)
  (string/join (map (fn [row]
                      (string/join (map eigen-format-number row) ","))
                    m)
               ";"))

(defn eigen-trim [s]
  (string/trim s))

(defn eigen-parse-number-token [token]
  (def t (eigen-trim token))
  (when (= "" t)
    (eigen-fail "empty entry in matrix literal"))
  (def v (scan-number t))
  (when (or (nil? v) (not (eigen-finite? v)))
    (eigen-fail (string "bad number '" t "' in matrix literal")))
  (* v 1.0))

(defn eigen-parse-scalar [token]
  (eigen-parse-number-token token))

(defn eigen-split-preserve [s delim]
  (string/split delim s))

(defn eigen-parse-literal [s]
  (when (not (string? s))
    (eigen-fail "matrix literal must be a string"))
  (def text (eigen-trim s))
  (when (= "" text)
    (eigen-fail "empty matrix literal"))
  (var row-texts nil)
  (if (and (pos? (length text)) (= (string/slice text 0 1) "["))
    (do
      (when (not= (string/slice text (- (length text) 1)) "]")
        (eigen-fail "malformed bracketed matrix literal"))
      (def inner (eigen-trim (string/slice text 1 (- (length text) 1))))
      (if (and (pos? (length inner)) (= (string/slice inner 0 1) "["))
        (do
          # [[1,2],[3,4]] — strip group brackets.
          (def clean (string/replace-all "],[" ";" inner))
          (def clean2 (string/slice clean 1 (- (length clean) 1)))
          (when (or (string/find "[" clean2) (string/find "]" clean2))
            (eigen-fail "malformed bracketed matrix literal"))
          (set row-texts (eigen-split-preserve clean2 ";")))
        (do
          (when (or (string/find "[" inner) (string/find "]" inner))
            (eigen-fail "malformed bracketed matrix literal"))
          (set row-texts (eigen-split-preserve inner ";")))))
    (do
      (when (or (string/find "[" text) (string/find "]" text))
        (eigen-fail "malformed matrix literal"))
      (set row-texts (eigen-split-preserve text ";"))))
  (def rows (map (fn [row-text]
                   (when (= "" (eigen-trim row-text))
                     (eigen-fail "empty row in matrix literal"))
                   (map eigen-parse-number-token (eigen-split-preserve row-text ",")))
                 row-texts))
  (eigen-validate rows)
  rows)
