#lang racket/main

;; CLI: racket main.rkt <op> <a> [b]
;;   op: add|sub|mul <a> <b>
;;       scale <scalar> <a>
;;       transpose|det|inverse <a>
;; Matrices use the literal format of eigen.rkt, e.g. "1,2;3,4".
;; det prints the determinant as a plain number; other ops print a
;; matrix literal. Errors print "error: ..." and exit 1; bad usage
;; prints usage and exits 2.

(require racket/math
         "eigen.rkt")

;; Racket base has no finite? predicate (and real? accepts +nan.0
;; and ±inf.0), so define it via racket/math's nan?/infinite?.
(define (finite? x)
  (and (real? x) (not (nan? x)) (not (infinite? x))))

(define (usage)
  (eprintf "usage: racket main.rkt <op> <a> [b]\n")
  (eprintf "  add|sub|mul <a> <b>\n")
  (eprintf "  scale <scalar> <a>\n")
  (eprintf "  transpose|det|inverse <a>\n")
  (exit 2))

(define (parse-scalar s)
  (define v (string->number s))
  (unless (and v (real? v) (finite? v))
    (error 'eigen (format "invalid scalar: ~a" (sanitize s))))
  v)

(define (run args)
  (match args
    [(list "add" a b)
     (displayln (format-literal (add (parse-literal a) (parse-literal b))))]
    [(list "sub" a b)
     (displayln (format-literal (sub (parse-literal a) (parse-literal b))))]
    [(list "mul" a b)
     (displayln (format-literal (mul (parse-literal a) (parse-literal b))))]
    [(list "scale" scalar a)
     (displayln (format-literal (scale (parse-scalar scalar) (parse-literal a))))]
    [(list "transpose" a)
     (displayln (format-literal (transpose (parse-literal a))))]
    [(list "det" a)
     (displayln (format-literal (vector (vector (det (parse-literal a))))))]
    [(list "inverse" a)
     (displayln (format-literal (inverse (parse-literal a))))]
    [else (usage)]))

(define (main)
  (with-handlers ([exn:fail?
                   (lambda (e)
                     (eprintf "error: ~a\n" (sanitize (exn-message e)))
                     (exit 1))])
    (run (vector->list (current-command-line-arguments)))))

(module+ main
  (main))
