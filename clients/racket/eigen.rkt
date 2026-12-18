#lang racket

;; Eigen Racket client (stdlib only).
;;
;; Matrix representation: a vector of row vectors, each row being a
;; vector of real numbers, e.g. #(#(1 2) #(3 4)) is the 2x2 matrix
;;   1 2
;;   3 4
;; Public operations also accept lists of lists / mixed vector-list
;; shapes as input and normalize them to this canonical form; all
;; results are vectors of row vectors. det returns a plain number.
;;
;; Literal format: rows separated by ';', entries by ',':
;;   "1,2;3,4"
;; Numbers are trimmed: integer-valued numbers print without a
;; decimal point, others print via ~a (exact rationals such as 5/2
;; print in decimal form, e.g. "2.5").
;;
;; All validation failures raise (error 'eigen "...").

(require racket/string
         racket/math)

(provide add sub mul scale transpose det inverse
         parse-literal format-literal matrix->string
         matrix-rows matrix-cols
         sanitize)

;; Scale-aware pivot threshold: a pivot is singular when
;; |pivot| <= pivot-eps, where pivot-eps is
;; pivot-relative-tol * max-abs-entry over the original input
;; matrix (0 for an all-zero matrix, so a zero pivot there is
;; still singular via 0 <= 0). [[1e-12]] thus has eps 1e-24 and
;; is not singular merely for being small in absolute terms,
;; while a large scaled singular matrix is still detected.
(define pivot-relative-tol 1e-12)

;; pivot-eps : normalized-matrix -> number
(define (pivot-eps m)
  (* pivot-relative-tol
     (for/fold ([mx 0]) ([row (in-vector m)])
       (for/fold ([mx mx]) ([x (in-vector row)])
         (max mx (abs x))))))

;; Racket base has no finite? predicate (and real? accepts +nan.0
;; and ±inf.0), so define it via racket/math's nan?/infinite?.
(define (finite? x)
  (and (real? x) (not (nan? x)) (not (infinite? x))))

;; Replace control characters (incl. ESC) so untrusted input cannot
;; inject terminal escapes into messages printed by callers.
(define (sanitize s)
  (regexp-replace* #px"[\u0000-\u001f\u007f]" s "?"))

;; ------------------------------------------------------------------
;; Validation / normalization

(define (fail who fmt . args)
  ;; Sanitize the final message so no interpolated untrusted input
  ;; can smuggle terminal escapes to the CLI.
  (error 'eigen (sanitize (apply format (string-append (symbol->string who) ": " fmt) args))))

(define (row->list row who)
  (cond
    [(vector? row) (vector->list row)]
    [(list? row) row]
    [else (fail who "matrix row must be a vector or list, got: ~a" row)]))

;; Normalize any accepted matrix shape to a vector of row vectors,
;; validating that it is non-empty, rectangular, and numeric.
(define (normalize-matrix m [who 'eigen])
  (define rows
    (cond
      [(vector? m) (map (lambda (r) (row->list r who)) (vector->list m))]
      [(list? m) (map (lambda (r) (row->list r who)) m)]
      [else (fail who "matrix must be a vector of row vectors or list of lists, got: ~a" m)]))
  (when (null? rows)
    (fail who "matrix must be non-empty (zero rows)"))
  (define cols (length (first rows)))
  (when (zero? cols)
    (fail who "matrix must be non-empty (zero columns)"))
  (for ([row (in-list rows)] [i (in-naturals 1)])
    (unless (= (length row) cols)
      (fail who "matrix is ragged: row ~a has ~a entries, expected ~a" i (length row) cols))
    (for ([x (in-list row)])
      (unless (and (real? x) (finite? x))
        (fail who "matrix entry is not a finite real number: ~a" x))))
  (list->vector (map list->vector rows)))

(define (matrix-rows m [who 'eigen])
  (vector-length (normalize-matrix m who)))

(define (matrix-cols m [who 'eigen])
  (vector-length (first (vector->list (normalize-matrix m who)))))

(define (dimensions m who)
  (define n (normalize-matrix m who))
  (values n (vector-length n) (vector-length (vector-ref n 0))))

;; Mutable deep copy (vector of mutable row vectors).
(define (mutable-copy m)
  (list->vector (map (lambda (r) (vector-copy r)) (vector->list m))))

;; ------------------------------------------------------------------
;; Arithmetic

(define (elementwise a b who op)
  (define-values (ma ra ca) (dimensions a who))
  (define-values (mb rb cb) (dimensions b who))
  (unless (and (= ra rb) (= ca cb))
    (fail who "dimension mismatch: ~ax~a vs ~ax~a" ra ca rb cb))
  (for/vector ([i (in-range ra)])
    (for/vector ([j (in-range ca)])
      (op (vector-ref (vector-ref ma i) j)
          (vector-ref (vector-ref mb i) j)))))

(define (add a b)
  (elementwise a b 'add +))

(define (sub a b)
  (elementwise a b 'sub -))

(define (mul a b)
  (define-values (ma ra ca) (dimensions a 'mul))
  (define-values (mb rb cb) (dimensions b 'mul))
  (unless (= ca rb)
    (fail 'mul "dimension mismatch: ~ax~a times ~ax~a (inner dimensions ~a and ~a differ)"
          ra ca rb cb ca rb))
  (for/vector ([i (in-range ra)])
    (for/vector ([j (in-range cb)])
      (for/sum ([k (in-range ca)])
        (* (vector-ref (vector-ref ma i) k)
           (vector-ref (vector-ref mb k) j))))))

;; (scale scalar matrix) -- scalar first. A matrix first followed by
;; a number is also accepted for convenience.
(define (scale a b)
  (cond
    [(and (real? a) (finite? a) (not (real? b)))
     (define-values (m r c) (dimensions b 'scale))
     (for/vector ([row (in-vector m)])
       (for/vector ([x (in-vector row)]) (* a x)))]
    [(and (not (real? a)) (real? b) (finite? b))
     (scale b a)]
    [else (fail 'scale "expected (scale scalar matrix), got: ~a ~a" a b)]))

(define (transpose a)
  (define-values (m r c) (dimensions a 'transpose))
  (for/vector ([j (in-range c)])
    (for/vector ([i (in-range r)])
      (vector-ref (vector-ref m i) j))))

;; Row index (among rows >= k) with the largest |entry| in column k;
;; also returns that pivot value. Callers treat the pivot as
;; singular when |pivot| <= (pivot-eps original-input).
(define (find-pivot! aug k n who)
  (define best-row k)
  (define best-abs (abs (vector-ref (vector-ref aug k) k)))
  (for ([i (in-range (add1 k) n)])
    (define v (abs (vector-ref (vector-ref aug i) k)))
    (when (> v best-abs)
      (set! best-row i)
      (set! best-abs v)))
  (values best-row (vector-ref (vector-ref aug best-row) k)))

(define (swap-rows! aug i j)
  (unless (= i j)
    (define tmp (vector-ref aug i))
    (vector-set! aug i (vector-ref aug j))
    (vector-set! aug j tmp)))

(define (check-square m who op)
  (define-values (nmat r c) (dimensions m who))
  (unless (= r c)
    (fail who "matrix must be square, got ~ax~a" r c))
  (values nmat r))

(define (det a)
  (define-values (m n) (check-square a 'det 'det))
  (define eps (pivot-eps m))
  (define aug (mutable-copy m))
  (define sign 1)
  (for ([k (in-range n)])
    (define-values (piv-row piv-val) (find-pivot! aug k n 'det))
    (when (<= (abs piv-val) eps)
      (set! sign 0)) ; singular: determinant is 0
    (unless (zero? sign)
      (when (not (= piv-row k))
        (swap-rows! aug piv-row k)
        (set! sign (- sign)))
      ;; Eliminate below the pivot.
      (define pivot (vector-ref (vector-ref aug k) k))
      (for ([i (in-range (add1 k) n)])
        (define factor (/ (vector-ref (vector-ref aug i) k) pivot))
        (unless (zero? factor)
          (for ([j (in-range k n)])
            (vector-set! (vector-ref aug i) j
                         (- (vector-ref (vector-ref aug i) j)
                            (* factor (vector-ref (vector-ref aug k) j)))))))))
  (if (zero? sign)
      0
      (* sign
         (for/product ([i (in-range n)])
           (vector-ref (vector-ref aug i) i)))))

(define (inverse a)
  (define-values (m n) (check-square a 'inverse 'inverse))
  (define eps (pivot-eps m))
  ;; Augmented [A | I], width 2n.
  (define aug
    (for/vector ([i (in-range n)])
      (for/vector ([j (in-range (* 2 n))])
        (cond
          [(< j n) (vector-ref (vector-ref m i) j)]
          [(= j (+ n i)) 1]
          [else 0]))))
  (for ([k (in-range n)])
    (define-values (piv-row piv-val) (find-pivot! aug k n 'inverse))
    (when (<= (abs piv-val) eps)
      (fail 'inverse "matrix is singular (pivot ~a at column ~a)" piv-val k))
    (swap-rows! aug piv-row k)
    ;; Normalize pivot row.
    (define pivot (vector-ref (vector-ref aug k) k))
    (for ([j (in-range (* 2 n))])
      (vector-set! (vector-ref aug k) j
                   (/ (vector-ref (vector-ref aug k) j) pivot)))
    ;; Eliminate this column from every other row (Gauss-Jordan).
    (for ([i (in-range n)])
      (unless (= i k)
        (define factor (vector-ref (vector-ref aug i) k))
        (unless (zero? factor)
          (for ([j (in-range (* 2 n))])
            (vector-set! (vector-ref aug i) j
                         (- (vector-ref (vector-ref aug i) j)
                            (* factor (vector-ref (vector-ref aug k) j)))))))))
  ;; Extract the right half.
  (for/vector ([i (in-range n)])
    (for/vector ([j (in-range n)])
      (vector-ref (vector-ref aug i) (+ n j)))))

;; ------------------------------------------------------------------
;; Literal format

(define (format-number x)
  (cond
    [(integer? x) (number->string (inexact->exact x))]
    ;; Exact non-integer that underflows to 0.0 when made inexact:
    ;; print it exactly (string->number re-parses rationals) rather
    ;; than losing the value as "0". (exact->inexact is Racket's
    ;; `inexact` for exact inputs.)
    [(and (rational? x) (not (integer? x)) (exact? x)
          (zero? (exact->inexact x)) (not (zero? x)))
     (number->string x)]
    [(exact? x) (~a (exact->inexact x))]
    [else (~a x)]))

(define (format-literal m)
  (define n (normalize-matrix m 'format-literal))
  (string-join
   (for/list ([row (in-vector n)])
     (string-join (for/list ([x (in-vector row)]) (format-number x)) ","))
   ";"))

(define matrix->string format-literal)

(define (parse-literal s)
  (unless (string? s)
    (fail 'parse-literal "expected a string, got: ~a" s))
  (when (string=? (string-trim s) "")
    (fail 'parse-literal "empty matrix literal"))
  (define row-strs (regexp-split #rx";" s))
  (define rows
    (for/list ([rs (in-list row-strs)])
      (when (string=? (string-trim rs) "")
        (fail 'parse-literal "empty row in literal: ~a" (sanitize s)))
      (for/list ([es (in-list (regexp-split #rx"," rs))])
        (define e (string-trim es))
        (when (string=? e "")
          (fail 'parse-literal "empty entry in literal: ~a" (sanitize s)))
        (define v (string->number e))
        (unless (and v (real? v) (finite? v))
          (fail 'parse-literal "invalid number ~a in literal: ~a"
                (sanitize e) (sanitize s)))
        v)))
  (normalize-matrix rows 'parse-literal))
