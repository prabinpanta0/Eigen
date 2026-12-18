#lang racket

;; Runs the shared vectors in ../../../tests/vectors.txt (24 cases)
;; against eigen.rkt, plus literal round-trip and ragged-rejection
;; tests. Run with: raco test clients/racket/tests

(require rackunit
         racket/string
         racket/runtime-path
         "../eigen.rkt")

;; Note: (find-system-path 'load-relative-directory) is not a valid
;; symbol under Racket 9.3 (contract violation, verified), and
;; current-load-relative-directory is #f under `raco test`.
;; define-runtime-path gives the load-relative directory reliably.
(define-runtime-path load-relative-directory ".")
(define vectors-path
  (build-path load-relative-directory "../../../tests/vectors.txt"))

;; --- Tokenize: drop #-comment lines, then string-split. -----------

(define tokens
  (let* ([lines (file->lines vectors-path)]
         [kept (filter (lambda (l)
                         (not (string-prefix? (string-trim l) "#")))
                       lines)])
    (string-split (string-join kept "\n"))))

;; --- Parse the token stream into cases. ----------------------------

(struct vec-case (name op ok? tol scalar a b expect) #:transparent)

(define cases
  (let ([toks (list->vector tokens)]
        [pos 0])
    (define (at-end?) (>= pos (vector-length toks)))
    (define (peek) (if (at-end?) #f (vector-ref toks pos)))
    (define (next!)
      (define t (peek))
      (set! pos (add1 pos))
      t)
    (define (expect-token wanted)
      (define t (next!))
      (unless (equal? t wanted)
        (error 'vectors-test "expected token ~a, got ~a" wanted t)))
    (define (next-number)
      (define t (next!))
      (define v (string->number t))
      (unless v (error 'vectors-test "bad number token: ~a" t))
      v)
    (define (next-uint)
      (define v (next-number))
      (unless (and (exact-integer? v) (>= v 0))
        (error 'vectors-test "bad dimension token: ~a" v))
      (inexact->exact v))
    (define (read-matrix) ; after the a/b/expect keyword
      (define r (next-uint))
      (define c (next-uint))
      (for/vector ([_ (in-range r)])
        (for/vector ([_ (in-range c)]) (next-number))))
    (let loop ([acc '()])
      (if (at-end?)
          (reverse acc)
          (let ()
            (expect-token "case")
            (define name (next!))
            (define op (next!))
            (define status (next!))
            (define ok? (equal? status "ok"))
            (unless (or ok? (equal? status "error"))
              (error 'vectors-test "case ~a: bad status ~a" name status))
            (define tol 1e-9)
            (define scalar #f)
            (let opts ()
              (define p (peek))
              (when (and p (string-contains? p "="))
                (define kv (string-split (next!) "="))
                (cond
                  [(equal? (first kv) "tol")
                   (set! tol (string->number (second kv)))]
                  [(equal? (first kv) "scalar")
                   (set! scalar (string->number (second kv)))]
                  [else (error 'vectors-test "case ~a: unknown option ~a" name p)])
                (opts)))
            (define a #f)
            (define b #f)
            (define expect #f)
            (let blocks ()
              (define p (peek))
              (cond
                [(equal? p "end") (next!)]
                [(equal? p "a") (next!) (set! a (read-matrix)) (blocks)]
                [(equal? p "b") (next!) (set! b (read-matrix)) (blocks)]
                [(equal? p "expect") (next!) (set! expect (read-matrix)) (blocks)]
                [else (error 'vectors-test "case ~a: unexpected token ~a" name p)]))
            (loop (cons (vec-case name op ok? tol scalar a b expect) acc)))))))

;; --- Run one case. --------------------------------------------------

(define (run-case c)
  (define a (vec-case-a c))
  (define b (vec-case-b c))
  (case (string->symbol (vec-case-op c))
    [(add) (add a b)]
    [(sub) (sub a b)]
    [(mul) (mul a b)]
    [(scale) (scale (vec-case-scalar c) a)]
    [(transpose) (transpose a)]
    [(det) (det a)]
    [(inverse) (inverse a)]
    [else (error 'vectors-test "unknown op ~a" (vec-case-op c))]))

(define (check-matrix-within actual expected tol who)
  (check-equal? (vector-length actual) (vector-length expected)
                (format "~a: row count" who))
  (for ([arow (in-vector actual)] [erow (in-vector expected)]
        [i (in-naturals)])
    (check-equal? (vector-length arow) (vector-length erow)
                  (format "~a: row ~a length" who i))
    (for ([av (in-vector arow)] [ev (in-vector erow)] [j (in-naturals)])
      (check-within av ev tol
                    (format "~a: entry (~a,~a)" who i j)))))

(check-equal? (length cases) 24 "shared vectors should contain 24 cases")

(for ([c (in-list cases)])
  (define who (vec-case-name c))
  (if (vec-case-ok? c)
      (let ([result (run-case c)])
        (if (equal? (vec-case-op c) "det")
            (check-within result
                          (vector-ref (vector-ref (vec-case-expect c) 0) 0)
                          (vec-case-tol c) who)
            (check-matrix-within result (vec-case-expect c) (vec-case-tol c) who)))
      ;; Error cases must raise (error 'eigen ...).
      (check-exn #rx"eigen" (lambda () (run-case c)) who)))

;; --- Literal round-trips. -------------------------------------------

(check-equal? (format-literal (parse-literal "1,2;3,4")) "1,2;3,4")
(check-equal? (format-literal (parse-literal "2.5,-5;0,10")) "2.5,-5;0,10")
(check-equal? (format-literal (parse-literal "-7")) "-7")
(check-equal? (format-literal (parse-literal " 1 , 2 ; 3 , 4 ")) "1,2;3,4")
(check-equal? (parse-literal (format-literal (parse-literal "1,2;3,4")))
              (parse-literal "1,2;3,4")
              "parse/format/parse round-trip")
(check-equal? (matrix->string (parse-literal "4,7;2,6")) "4,7;2,6")
(check-equal? (format-literal (inverse (parse-literal "4,7;2,6")))
              "0.6,-0.7;-0.2,0.4")
(check-equal? (format-literal (scale 2.5 (parse-literal "1,-2;0,4")))
              "2.5,-5;0,10")

;; --- Ragged / invalid input rejection. ------------------------------

(check-exn exn:fail? (lambda () (parse-literal "1,2;3")) "ragged literal")
(check-exn exn:fail? (lambda () (parse-literal "")) "empty literal")
(check-exn exn:fail? (lambda () (parse-literal "1,x;3,4")) "bad number")
(check-exn exn:fail? (lambda () (parse-literal "1,2;;3,4")) "empty row")
(check-exn exn:fail? (lambda () (add #(#(1 2) #(3)) #(#(1 2) #(3 4))))
           "ragged matrix to add")
(check-exn exn:fail? (lambda () (add '() '())) "empty matrix")
(check-exn exn:fail? (lambda () (add '((1 2) (3)) '((1 2) (3 4))))
           "ragged list matrix")
(check-exn exn:fail? (lambda () (det (parse-literal "1,2,3;4,5,6")))
           "det of non-square")
(check-exn exn:fail? (lambda () (inverse (parse-literal "1,2;2,4")))
           "inverse of singular")
(check-exn exn:fail?
           (lambda () (mul (parse-literal "1,2,3;4,5,6") (parse-literal "1,2;3,4")))
           "mul dimension mismatch")

;; --- Non-finite rejection. ------------------------------------------
;; Note: in Racket (string->number "nan") and "+inf" are #f; the
;; spellings that actually parse to non-finite reals are "+nan.0"
;; and "+inf.0"/"-inf.0", which real? accepts but finite? rejects.

(check-exn exn:fail? (lambda () (parse-literal "nan,1;2,3")) "nan literal rejected")
(check-exn exn:fail? (lambda () (parse-literal "+nan.0,1;2,3")) "+nan.0 literal rejected")
(check-exn exn:fail? (lambda () (parse-literal "+inf.0,1;2,3")) "+inf.0 literal rejected")
(check-exn exn:fail? (lambda () (parse-literal "-inf.0,1;2,3")) "-inf.0 literal rejected")
(check-exn exn:fail?
           (lambda () (add (vector (vector +nan.0 1) (vector 2 3))
                           (parse-literal "1,1;1,1")))
           "add with NaN matrix rejected")
(check-exn exn:fail?
           (lambda () (add (vector (vector +inf.0 1) (vector 2 3))
                           (parse-literal "1,1;1,1")))
           "add with +inf matrix rejected")
(check-exn exn:fail?
           (lambda () (scale +nan.0 (parse-literal "1,2;3,4")))
           "scale by NaN rejected")
(check-exn exn:fail?
           (lambda () (scale +inf.0 (parse-literal "1,2;3,4")))
           "scale by +inf rejected")

;; --- Pivot policy is scale-aware: eps = 1e-12 * max|entry|. -------
;; [[1e-12]] is well-scaled relative to itself (eps = 1e-24), so it
;; is NOT singular merely for being small in absolute terms.

(check-within (det (vector (vector 1e-12))) 1e-12 1e-24
              "det of [[1e-12]] is 1e-12 (scale-aware)")
(check-within (det (parse-literal "1e-12")) 1e-12 1e-24
              "det of parsed [[1e-12]] is 1e-12 (scale-aware)")
(check-within (vector-ref (vector-ref (inverse (vector (vector 1e-12))) 0) 0)
              1e12 (/ 1e12 1e9)
              "inverse of [[1e-12]] is [[1e12]] (scale-aware)")
(check-within (vector-ref (vector-ref (inverse (parse-literal "1e-12")) 0) 0)
              1e12 (/ 1e12 1e9)
              "inverse of parsed [[1e-12]] is [[1e12]] (scale-aware)")
(check-equal? (det (parse-literal "10000000000000,20000000000000;20000000000000,40000000000000")) 0
              "det of scaled singular matrix is 0")
(check-exn exn:fail?
           (lambda () (inverse (parse-literal "10000000000000,20000000000000;20000000000000,40000000000000")))
           "inverse of scaled singular matrix is singular")

;; --- Exact-rationals that underflow to 0.0 when made inexact. -------

;; Prescribed case: 1/10^21 made inexact is 1e-21 (not zero), and
;; its formatted literal must not collapse to "0".
(define tiny-1e21 (vector (vector (/ 1 1000000000000000000000))))
(check-not-equal? (format-literal tiny-1e21) "0"
                  "format of exact 1/1000000000000000000000 is not 0")
(check-not-equal? (vector-ref (vector-ref (parse-literal (format-literal tiny-1e21)) 0) 0) 0
                  "exact 1/1000000000000000000000 round-trips nonzero")

;; True underflow: 1/10^400 becomes exactly 0.0 inexactly, so
;; format-number must print the exact rational instead.
(define tiny-underflow (vector (vector (/ 1 (expt 10 400)))))
(check-not-equal? (format-literal tiny-underflow) "0"
                  "format of exact 1/10^400 underflow is not 0")
(check-equal? (parse-literal (format-literal tiny-underflow)) tiny-underflow
              "exact 1/10^400 underflow round-trips exactly")

;; --- Terminal-escape sanitization. ----------------------------------

(define esc-msg
  (with-handlers ([exn:fail? (lambda (e) (exn-message e))])
    (parse-literal "1,\u001b[31mX;3,4")
    "no error raised"))
(check-not-equal? esc-msg "no error raised"
                  "ESC-containing literal raises an error")
(check-false (regexp-match? #rx"\u001b" esc-msg)
             "parse-literal error message contains no raw ESC")
(check-false (string-contains? esc-msg "\u001b")
             "parse-literal error message contains no raw ESC (string check)")
