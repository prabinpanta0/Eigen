;;; CLI: eigen <op> <a> [b]  |  eigen scale <scalar> <a>
;;; ops: add sub mul scale transpose det inverse; scale takes a scalar first.
;;; Matrices use the literal format "1,2;3,4" (rows ';', entries ',').
;;;
;;; This file is concatenated after eigen.scm (the flake package and
;;; build.sh do that), so the eigen-* functions are in scope directly.

(import (chicken process-context)
        (chicken condition))

(define (eigen-usage)
  (display "usage: eigen <op> <a> [b]\n" (current-error-port))
  (display "       eigen scale <scalar> <a>\n" (current-error-port))
  (display "ops: add sub mul scale transpose det inverse\n" (current-error-port))
  (exit 2))

(define eigen-args (command-line-arguments))

(when (null? eigen-args) (eigen-usage))
(define eigen-op (car eigen-args))
(define eigen-n (length eigen-args))

(define (eigen-need arity)
  (when (not (= eigen-n arity)) (eigen-usage)))

(define (eigen-run)
  (cond
   ((string=? eigen-op "scale")
    (eigen-need 3)
    (eigen-format
     (eigen-scale (eigen-parse-literal (caddr eigen-args))
                  (eigen-parse-scalar (cadr eigen-args)))))
   ((string=? eigen-op "det")
    (eigen-need 2)
    (eigen-format-number (eigen-det (eigen-parse-literal (cadr eigen-args)))))
   ((string=? eigen-op "transpose")
    (eigen-need 2)
    (eigen-format (eigen-transpose (eigen-parse-literal (cadr eigen-args)))))
   ((string=? eigen-op "inverse")
    (eigen-need 2)
    (eigen-format (eigen-inverse (eigen-parse-literal (cadr eigen-args)))))
   ((or (string=? eigen-op "add") (string=? eigen-op "sub") (string=? eigen-op "mul"))
    (eigen-need 3)
    (eigen-format
     ((cond ((string=? eigen-op "add") eigen-add)
            ((string=? eigen-op "sub") eigen-sub)
            (else eigen-mul))
      (eigen-parse-literal (cadr eigen-args))
      (eigen-parse-literal (caddr eigen-args)))))
   (else (eigen-usage))))

(define eigen-result
  (condition-case (eigen-run)
    (e (exn)
       (let ((msg (get-condition-property e 'exn 'message)))
         (display (string-append "error: " (if msg msg "error") "\n")
                  (current-error-port)))
       (exit 1))))

(display eigen-result)
(newline)
(exit 0)
