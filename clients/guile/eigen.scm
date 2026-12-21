;;; Pure-Guile (stdlib only) dense matrix library.
;;; Matrices are lists of lists of numbers: '((1 2) (3 4)).
;;; Literal format: rows by ';', entries by ',' e.g. "1,2;3,4".
;;; Also accepts bracketed forms "[1,2;3,4]" and "[[1,2],[3,4]]".
;;; All validation failures raise (error "eigen: ...").

(use-modules (srfi srfi-13)
             (srfi srfi-1)
             (ice-9 regex))

(define eigen-pivot-rel-tol 1e-12)

(define (eigen-fail msg)
  (error (string-append "eigen: " msg)))

(define (eigen-contains-char s ch)
  (let loop ((i 0))
    (cond ((>= i (string-length s)) #f)
          ((char=? (string-ref s i) ch) #t)
          (else (loop (+ i 1))))))

(define (eigen-finite? x)
  (and (real? x) (finite? x)))

(define (eigen-shape rows cols)
  (string-append (number->string rows) "x" (number->string cols)))

;;; --- Validation -----------------------------------------------------

(define (eigen-validate m)
  "Return (values rows cols) for a non-empty rectangular matrix,
lengths via list-length (strict: improper lists are rejected)."
  (unless (list? m)
    (eigen-fail "matrix must be a non-empty list of rows"))
  (when (null? m)
    (eigen-fail "matrix must be non-empty"))
  (let loop ((rows m) (cols #f) (n 0))
    (if (null? rows)
        (values n cols)
        (let ((row (car rows)))
          (unless (list? row)
            (eigen-fail "matrix rows must be non-empty lists of numbers"))
          (when (null? row)
            (eigen-fail "matrix rows must be non-empty"))
          (let ((len (length row)))
            (when (and cols (not (= len cols)))
              (eigen-fail "ragged matrix: rows have different lengths"))
            (for-each (lambda (v)
                        (unless (eigen-finite? v)
                          (eigen-fail "matrix entry must be a finite number")))
                      row)
            (loop (cdr rows) (or cols len) (+ n 1)))))))

(define (eigen-require-square m op)
  (call-with-values (lambda () (eigen-validate m))
    (lambda (rows cols)
      (unless (= rows cols)
        (eigen-fail (string-append op " requires a square matrix, got "
                                   (eigen-shape rows cols))))
      rows)))

;;; --- Basic operations ------------------------------------------------

(define (eigen-elementwise op-name a b f)
  (call-with-values (lambda () (eigen-validate a))
    (lambda (ar ac)
      (call-with-values (lambda () (eigen-validate b))
        (lambda (br bc)
          (unless (and (= ar br) (= ac bc))
            (eigen-fail (string-append "dimension mismatch in " op-name ": "
                                       (eigen-shape ar ac) " vs "
                                       (eigen-shape br bc))))
          (map (lambda (ra rb) (map f ra rb)) a b))))))

(define (eigen-add a b)
  (eigen-elementwise "add" a b +))

(define (eigen-sub a b)
  (eigen-elementwise "sub" a b -))

(define (eigen-mul a b)
  (call-with-values (lambda () (eigen-validate a))
    (lambda (ar ac)
      (call-with-values (lambda () (eigen-validate b))
        (lambda (br bc)
          (unless (= ac br)
            (eigen-fail (string-append "dimension mismatch in mul: "
                                       (eigen-shape ar ac) " vs "
                                       (eigen-shape br bc))))
          (let ((bv (list->vector (map list->vector b))))
            (map (lambda (row)
                   (let loop-j ((j 0) (acc '()))
                     (if (= j bc)
                         (reverse acc)
                         (let loop-k ((k 0) (sum 0))
                           (if (= k ac)
                               (loop-j (+ j 1) (cons sum acc))
                               (loop-k (+ k 1)
                                       (+ sum (* (list-ref row k)
                                                 (vector-ref (vector-ref bv k) j)))))))))
                  a)))))))

(define (eigen-scale m scalar)
  ;; (eigen-scale matrix scalar)
  (eigen-validate m)
  (unless (eigen-finite? scalar)
    (eigen-fail "scalar must be a finite number"))
  (map (lambda (row) (map (lambda (v) (* v scalar)) row)) m))

(define (eigen-transpose m)
  (call-with-values (lambda () (eigen-validate m))
    (lambda (rows cols)
      (let loop ((j 0) (acc '()))
        (if (= j cols)
            (reverse acc)
            (loop (+ j 1)
                  (cons (map (lambda (row) (list-ref row j)) m) acc)))))))

;;; Scale-aware pivot threshold: eps = 1e-12 * max|entry| over input.
(define (eigen-pivot-eps m)
  (* eigen-pivot-rel-tol
     (fold (lambda (row best)
             (fold (lambda (v b) (max b (abs v))) best row))
           0 m)))

(define (eigen->mutable-vector m)
  (list->vector (map list->vector m)))

(define (eigen-det m)
  (let* ((n (eigen-require-square m "det"))
         (eps (eigen-pivot-eps m))
         (a (eigen->mutable-vector m))
         (result 1))
    (let loop ((col 0) (result result))
      (if (= col n)
          (begin
            (unless (eigen-finite? result)
              (eigen-fail "det result must be a finite number"))
            result)
          (let* ((best-row (let scan ((r col) (best-row col)
                                      (best (abs (vector-ref (vector-ref a col) col))))
                             (if (= r n)
                                 best-row
                                 (let ((v (abs (vector-ref (vector-ref a r) col))))
                                   (if (> v best)
                                       (scan (+ r 1) r v)
                                       (scan (+ r 1) best-row best))))))
                 (best (abs (vector-ref (vector-ref a best-row) col))))
            (if (<= best eps)
                0
                (begin
                  (when (not (= best-row col))
                    (let ((tmp (vector-ref a col)))
                      (vector-set! a col (vector-ref a best-row))
                      (vector-set! a best-row tmp)))
                  (let* ((piv (vector-ref (vector-ref a col) col))
                         (new-result (if (= best-row col)
                                         (* result piv)
                                         (- (* result piv)))))
                    (let elim ((r (+ col 1)))
                      (when (< r n)
                        (let ((factor (/ (vector-ref (vector-ref a r) col) piv)))
                          (unless (zero? factor)
                            (let inner ((j col))
                              (when (< j n)
                                (vector-set! (vector-ref a r) j
                                             (- (vector-ref (vector-ref a r) j)
                                                (* factor (vector-ref (vector-ref a col) j))))
                                (inner (+ j 1))))))
                        (elim (+ r 1))))
                    (loop (+ col 1) new-result)))))))))

(define eigen-determinant eigen-det)

(define (eigen-inverse m)
  (let* ((n (eigen-require-square m "inverse"))
         (eps (eigen-pivot-eps m))
         (width (* 2 n))
         (aug (list->vector
               (map (lambda (i)
                      (list->vector
                       (append (list-ref m i)
                               (map (lambda (j) (if (= i j) 1 0))
                                    (iota n)))))
                    (iota n)))))
    (let loop ((col 0))
      (when (< col n)
        (let* ((best-row (let scan ((r col) (best-row col)
                                    (best (abs (vector-ref (vector-ref aug col) col))))
                           (if (= r n)
                               best-row
                               (let ((v (abs (vector-ref (vector-ref aug r) col))))
                                 (if (> v best)
                                     (scan (+ r 1) r v)
                                     (scan (+ r 1) best-row best))))))
               (best (abs (vector-ref (vector-ref aug best-row) col))))
          (when (<= best eps)
            (eigen-fail "singular matrix: no inverse exists"))
          (when (not (= best-row col))
            (let ((tmp (vector-ref aug col)))
              (vector-set! aug col (vector-ref aug best-row))
              (vector-set! aug best-row tmp)))
          (let ((piv (vector-ref (vector-ref aug col) col)))
            (let norm ((j 0))
              (when (< j width)
                (vector-set! (vector-ref aug col) j
                             (/ (vector-ref (vector-ref aug col) j) piv))
                (norm (+ j 1))))
            (let elim ((r 0))
              (when (< r n)
                (unless (= r col)
                  (let ((factor (vector-ref (vector-ref aug r) col)))
                    (unless (zero? factor)
                      (let inner ((j 0))
                        (when (< j width)
                          (vector-set! (vector-ref aug r) j
                                       (- (vector-ref (vector-ref aug r) j)
                                          (* factor (vector-ref (vector-ref aug col) j))))
                          (inner (+ j 1)))))))
                (elim (+ r 1))))
            (loop (+ col 1))))))
    (map (lambda (row)
           (map (lambda (j) (vector-ref row (+ n j))) (iota n)))
         (vector->list aug))))

(define eigen-inv eigen-inverse)

;;; --- Formatting --------------------------------------------------------

(define (eigen-format-number value)
  (unless (eigen-finite? value)
    (eigen-fail "value to format must be a finite number"))
  (cond
   ((zero? value) "0")
   ((and (exact? value) (integer? value))
    (number->string value))
   ((and (inexact? value) (= value (truncate value))
         (< (abs value) 1e15))
    (number->string (inexact->exact value)))
   (else
    ;; %.12g-style: round inexact to 12 significant digits, then print.
    (let* ((x (exact->inexact value))
           (s (number->string x)))
      ;; number->string on doubles already prints a shortest-ish form in
      ;; Guile; trim a trailing ".0" left by integral inexact values.
      (if (string-suffix? ".0" s)
          (string-drop-right s 2)
          s)))))

(define (eigen-format m)
  (eigen-validate m)
  (string-join
   (map (lambda (row)
          (string-join (map eigen-format-number row) ","))
        m)
   ";"))

;;; --- Parsing -------------------------------------------------------------

(define eigen-number-regexp
  (make-regexp "^[+-]?([0-9]+(\\.[0-9]*)?|\\.[0-9]+)([eE][+-]?[0-9]+)?$"))

(define (eigen-parse-number-token token)
  (unless (regexp-exec eigen-number-regexp token)
    (eigen-fail (string-append "bad number '" token "' in matrix literal")))
  (let ((v (string->number token)))
    (unless (and v (eigen-finite? v))
      (eigen-fail (string-append "bad number '" token "' in matrix literal")))
    v))

(define (eigen-parse-scalar token)
  (unless (string? token)
    (eigen-fail "scalar must be a string"))
  (eigen-parse-number-token (string-trim-both token)))

(define (eigen-split-preserve s delim)
  "Split s on single-char delimiter delim, preserving empty fields."
  (string-split s delim))

(define (eigen-strip-brackets text)
  "Return row texts for bracketed forms, or #f if text is not bracketed."
  (cond
   ((string-prefix? "[[" text)
    (unless (string-suffix? "]]" text)
      (eigen-fail "malformed bracketed matrix literal"))
    (let* ((inner (string-trim-both
                   (substring text 2 (- (string-length text) 2))))
           (joined (regexp-substitute/global #f "\\]\\s*,\\s*\\[" inner 'pre ";"
                                             'post)))
      (when (or (eigen-contains-char inner #\[)
                (eigen-contains-char inner #\]))
        ;; After the global replace above, remaining brackets are only
        ;; the row brackets at the ends, already stripped; any left
        ;; means nesting was deeper than supported.
        (when (regexp-exec (make-regexp "[\\[\\]]") joined)
          (eigen-fail "malformed bracketed matrix literal")))
      (eigen-split-preserve joined #\;)))
   ((string-prefix? "[" text)
    (unless (string-suffix? "]" text)
      (eigen-fail "malformed bracketed matrix literal"))
    (let ((inner (string-trim-both
                  (substring text 1 (- (string-length text) 1)))))
      (when (or (eigen-contains-char inner #\[)
                (eigen-contains-char inner #\]))
        (eigen-fail "malformed bracketed matrix literal"))
      (eigen-split-preserve inner #\;)))
   (else #f)))

(define (eigen-parse-literal s)
  (unless (string? s)
    (eigen-fail "matrix literal must be a string"))
  (let* ((text (string-trim-both s)))
    (when (string-null? text)
      (eigen-fail "empty matrix literal"))
    (when (and (not (string-prefix? "[" text))
               (or (eigen-contains-char text #\[)
                   (eigen-contains-char text #\])))
      (eigen-fail "malformed matrix literal"))
    (let ((row-texts (or (eigen-strip-brackets text)
                         (eigen-split-preserve text #\;))))
      (let ((rows
             (map (lambda (row-text)
                    (when (string-null? (string-trim-both row-text))
                      (eigen-fail "empty row in matrix literal"))
                    (map (lambda (entry)
                           (let ((token (string-trim-both entry)))
                             (when (string-null? token)
                               (eigen-fail "empty entry in matrix literal"))
                             (eigen-parse-number-token token)))
                         (eigen-split-preserve row-text #\,)))
                  row-texts)))
        (eigen-validate rows)
        rows))))
