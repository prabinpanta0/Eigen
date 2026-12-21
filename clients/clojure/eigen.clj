;; Pure-Clojure (stdlib + JDK interop for parsing/formatting) matrix library.
;; Matrices are vectors of vectors of doubles: [[1.0 2.0] [3.0 4.0]].
;; Literal format: rows ';', entries ',' e.g. "1,2;3,4".
;; Validation failures throw ex-info with :type ::error.

(ns eigen)

(def pivot-rel-tol 1e-12)

(defn fail [msg]
  (throw (ex-info (str "eigen: " msg) {:type ::error})))

(defn- finite-double? [v]
  (and (number? v)
       (let [d (double v)]
         (and (not (Double/isNaN d)) (not (Double/isInfinite d))))))

(defn validate
  "Return [rows cols] or throw."
  [m]
  (when (or (not (sequential? m)) (empty? m))
    (fail "matrix must be a non-empty sequence of rows"))
  (let [cols (count (first m))]
    (when (zero? cols)
      (fail "matrix rows must be non-empty"))
    (doseq [row m]
      (when (not (sequential? row))
        (fail "matrix rows must be sequences of numbers"))
      (when (not= (count row) cols)
        (fail "ragged matrix: rows have different lengths"))
      (doseq [v row]
        (when (not (finite-double? v))
          (fail "matrix entry must be a finite number"))))
    [(count m) cols]))

(defn- shape [r c] (str r "x" c))

(defn- to-double-matrix [m]
  (mapv (fn [row] (mapv double row)) m))

(defn add [a b]
  (let [[ar ac] (validate a) [br bc] (validate b)]
    (when (not (and (= ar br) (= ac bc)))
      (fail (str "dimension mismatch in add: " (shape ar ac) " vs " (shape br bc))))
    (mapv (fn [ra rb] (mapv (fn [x y] (+ (double x) (double y))) ra rb)) a b)))

(defn sub [a b]
  (let [[ar ac] (validate a) [br bc] (validate b)]
    (when (not (and (= ar br) (= ac bc)))
      (fail (str "dimension mismatch in sub: " (shape ar ac) " vs " (shape br bc))))
    (mapv (fn [ra rb] (mapv (fn [x y] (- (double x) (double y))) ra rb)) a b)))

(defn mul [a b]
  (let [[ar ac] (validate a) [br bc] (validate b)]
    (when (not= ac br)
      (fail (str "dimension mismatch in mul: " (shape ar ac) " vs " (shape br bc))))
    (let [bv (mapv vec b)]
      (mapv (fn [row]
              (mapv (fn [j]
                      (reduce (fn [s k] (+ s (* (double (nth row k))
                                                 (double (nth (nth bv k) j)))))
                              0.0 (range ac)))
                    (range bc)))
            a))))

(defn scale [m s]
  (validate m)
  (when (not (finite-double? s))
    (fail "scalar must be a finite number"))
  (let [sd (double s)]
    (mapv (fn [row] (mapv (fn [v] (* (double v) sd)) row)) m)))

(defn transpose [m]
  (let [[_ c] (validate m)]
    (mapv (fn [j] (mapv (fn [row] (double (nth row j))) m)) (range c))))

(defn- require-square [m op]
  (let [[r c] (validate m)]
    (when (not= r c)
      (fail (str op " requires a square matrix, got " (shape r c))))
    r))

(defn- pivot-eps [m]
  (* pivot-rel-tol
     (reduce max 0.0 (for [row m v row] (Math/abs (double v))))))

(defn det [m]
  (let [n (require-square m "det")
        eps (pivot-eps m)]
    (loop [w (to-double-matrix m) col 0 result 1.0]
      (if (>= col n)
        (let [r (double result)]
          (when (not (finite-double? r))
            (fail "det result must be a finite number"))
          r)
        (let [best-row (reduce (fn [best r]
                                 (if (> (Math/abs (nth (nth w r) col))
                                        (Math/abs (nth (nth w best) col)))
                                   r best))
                               col (range col n))
              best (Math/abs (nth (nth w best-row) col))]
          (if (<= best eps)
            0.0
            (let [swapped (not= best-row col)
                  w (if swapped
                        (assoc w col (nth w best-row) best-row (nth w col))
                        w)
                  result (if swapped (- result) result)
                  piv (nth (nth w col) col)
                  result (* result piv)
                  w (reduce (fn [w r]
                              (let [factor (/ (nth (nth w r) col) piv)]
                                (if (zero? factor)
                                  w
                                  (assoc w r (mapv (fn [x y] (- x (* factor y)))
                                                   (nth w r) (nth w col))))))
                            w (range (inc col) n))]
              (recur w (inc col) result))))))))

(defn inverse [m]
  (let [n (require-square m "inverse")
        eps (pivot-eps m)
        aug0 (mapv (fn [i]
                     (vec (concat (nth (to-double-matrix m) i)
                                  (map (fn [j] (if (= i j) 1.0 0.0)) (range n)))))
                   (range n))]
    (loop [aug aug0 col 0]
      (if (< col n)
        (let [best-row (reduce (fn [best r]
                                 (if (> (Math/abs (nth (nth aug r) col))
                                        (Math/abs (nth (nth aug best) col)))
                                   r best))
                               col (range col n))
              best (Math/abs (nth (nth aug best-row) col))]
          (when (<= best eps)
            (fail "singular matrix: no inverse exists"))
          (let [aug (if (= best-row col)
                        aug
                        (assoc aug col (nth aug best-row) best-row (nth aug col)))
                piv (nth (nth aug col) col)
                aug (assoc aug col (mapv (fn [v] (/ v piv)) (nth aug col)))
                aug (reduce (fn [aug r]
                              (if (= r col)
                                aug
                                (let [factor (nth (nth aug r) col)]
                                  (if (zero? factor)
                                    aug
                                    (assoc aug r (mapv (fn [x y] (- x (* factor y)))
                                                       (nth aug r) (nth aug col)))))))
                            aug (range n))]
            (recur aug (inc col))))
        (let [out (mapv (fn [row] (subvec row n)) aug)]
          (validate out)
          out)))))

;;;; Numbers and literals: rows ';', entries ',' e.g. "1,2;3,4".

(defn format-number [value]
  (when (not (finite-double? value))
    (fail "value to format must be a finite number"))
  (let [v (double value)]
    (cond
      (zero? v) "0"
      (and (== v (Math/floor v)) (< (Math/abs v) 1e15))
      (str (long v))
      :else (format "%.12g" v))))

(defn format-matrix [m]
  (validate m)
  (apply str (interpose ";" (map (fn [row]
                                   (apply str (interpose ","
                                                         (map format-number row))))
                                 m))))

(defn- trim [s] (.trim s))

(defn parse-number-token [token]
  (let [t (trim token)]
    (when (empty? t)
      (fail "empty entry in matrix literal"))
    (try
      (let [v (Double/parseDouble t)]
        (when (not (finite-double? v))
          (fail (str "bad number '" t "' in matrix literal")))
        v)
      (catch NumberFormatException _
        (fail (str "bad number '" t "' in matrix literal"))))))

(defn parse-scalar [token]
  (parse-number-token token))

(defn- split-preserve [s ch]
  ;; Java String.split drops trailing empty strings; use limit -1.
  (vec (.split s (java.util.regex.Pattern/quote ch) -1)))

(defn parse-literal [s]
  (when (not (string? s))
    (fail "matrix literal must be a string"))
  (let [text (trim s)]
    (when (empty? text)
      (fail "empty matrix literal"))
    (let [row-texts (cond
                      (and (pos? (count text)) (= (nth text 0) \[))
                      (do (when (not= (nth text (dec (count text))) \])
                            (fail "malformed bracketed matrix literal"))
                          (let [inner (trim (subs text 1 (dec (count text))))]
                            (if (and (pos? (count inner)) (= (nth inner 0) \[))
                              ;; [[1,2],[3,4]] — strip group brackets.
                              (let [clean (-> inner
                                              (.replaceAll "\\]\\s*,\\s*\\[" ";")
                                              (.replaceAll "^\\[|\\]$" ""))]
                                (when (re-find #"[\[\]]" clean)
                                  (fail "malformed bracketed matrix literal"))
                                (split-preserve clean ";"))
                              (do (when (re-find #"[\[\]]" inner)
                                    (fail "malformed bracketed matrix literal"))
                                  (split-preserve inner ";")))))
                      (re-find #"[\[\]]" text)
                      (fail "malformed matrix literal")
                      :else (split-preserve text ";"))]
      (let [rows (mapv (fn [row-text]
                         (when (empty? (trim row-text))
                           (fail "empty row in matrix literal"))
                         (mapv parse-number-token (split-preserve row-text ",")))
                       row-texts)]
        (validate rows)
        rows))))
