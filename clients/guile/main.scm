;;; CLI: guile -s main.scm <op> <a> [b]
;;;      guile -s main.scm scale <scalar> <a>
;;; ops: add sub mul transpose det inverse; scale takes a scalar first.
;;; Matrices use the literal format "1,2;3,4" (rows ';', entries ',').
;;; Run from clients/guile, or load eigen.scm relative to this script.

(define (eigen-script-dir)
  (let* ((argv (command-line))
         (script0 (if (null? argv) "main.scm" (car argv)))
         (script (if (and (> (string-length script0) 0)
                          (char=? (string-ref script0 0) #\/))
                     script0
                     (string-append (getcwd) "/" script0))))
    (let loop ((slash #f) (i 0))
      (if (>= i (string-length script))
          (if slash (substring script 0 (+ slash 1)) "./")
          (loop (if (char=? (string-ref script i) #\/) i slash) (+ i 1))))))

(load (string-append (eigen-script-dir) "eigen.scm"))

(define (eigen-usage)
  (display "usage: guile -s main.scm <op> <a> [b]\n" (current-error-port))
  (display "       guile -s main.scm scale <scalar> <a>\n" (current-error-port))
  (display "ops: add sub mul scale transpose det inverse\n" (current-error-port))
  (exit 2))

(define (eigen-error-message key args)
  (cond
   ;; Guile (error "msg") throws misc-error with args (#f "~A" ("msg")).
   ((and (eq? key 'misc-error)
         (pair? args) (pair? (cdr args)) (pair? (cddr args))
         (string? (cadr args)) (list? (caddr args)))
    (apply format #f (cadr args) (caddr args)))
   ((and (pair? args) (string? (car args)) (null? (cdr args)))
    (car args))
   ((pair? args)
    (call-with-output-string
      (lambda (p)
        (display key p)
        (for-each (lambda (a) (display " " p) (display a p)) args))))
   (else (format #f "~a" key))))

(define (eigen-run args)
  (unless (pair? args) (eigen-usage))
  (let ((op (car args))
        (n (length args)))
    (define (need arity)
      (if (not (= n arity)) (eigen-usage)))
    (cond
     ((string=? op "scale")
      (need 3)
      (eigen-format
       (eigen-scale (eigen-parse-literal (caddr args))
                    (eigen-parse-scalar (cadr args)))))
     ((string=? op "det")
      (need 2)
      (eigen-format-number (eigen-det (eigen-parse-literal (cadr args)))))
     ((string=? op "transpose")
      (need 2)
      (eigen-format (eigen-transpose (eigen-parse-literal (cadr args)))))
     ((string=? op "inverse")
      (need 2)
      (eigen-format (eigen-inverse (eigen-parse-literal (cadr args)))))
     ((or (string=? op "add") (string=? op "sub") (string=? op "mul"))
      (need 3)
      (let ((a (eigen-parse-literal (cadr args)))
            (b (eigen-parse-literal (caddr args))))
        (eigen-format
         (cond ((string=? op "add") (eigen-add a b))
               ((string=? op "sub") (eigen-sub a b))
               (else (eigen-mul a b))))))
     (else (eigen-usage)))))

(let ((args (cdr (command-line))))
  (catch #t
    (lambda ()
      (display (eigen-run args))
      (newline))
    (lambda (key . rest)
      (display (string-append "error: " (eigen-error-message key rest) "\n")
               (current-error-port))
      (exit 1))))
