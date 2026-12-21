;;; Runs the shared Eigen test vectors with plain Guile (no test framework).
;;; Usage: guile -s tests/vectors_test.scm [path-to-vectors.txt]
;;; Default path "../../tests/vectors.txt" is relative to the clients/guile cwd.
;;; Also try from repo root: guile -s clients/guile/tests/vectors_test.scm tests/vectors.txt

(use-modules (srfi srfi-13)
             (ice-9 rdelim))

(define (eigen-test-script-dir)
  (let* ((argv (command-line))
         (script0 (if (null? argv) "vectors_test.scm" (car argv)))
         (script (if (and (> (string-length script0) 0)
                          (char=? (string-ref script0 0) #\/))
                     script0
                     (string-append (getcwd) "/" script0))))
    (let loop ((slash #f) (i 0))
      (if (>= i (string-length script))
          (if slash (substring script 0 (+ slash 1)) "./")
          (loop (if (char=? (string-ref script i) #\/) i slash) (+ i 1))))))

(load (string-append (eigen-test-script-dir) "../eigen.scm"))

(define eigen-test-argv (command-line))
(define eigen-test-path
  (if (pair? (cdr eigen-test-argv))
      (cadr eigen-test-argv)
      "../../tests/vectors.txt"))

(define (eigen-test-read-tokens path)
  (unless (file-exists? path)
    (display (string-append "error: cannot open vectors file '" path "'\n")
             (current-error-port))
    (exit 1))
  (call-with-input-file path
    (lambda (port)
      (let loop ((tokens '()))
        (let ((line (read-line port)))
          (if (eof-object? line)
              tokens
              (let ((trim-left (string-trim-both line)))
                (if (and (not (string-null? trim-left))
                         (char=? (string-ref trim-left 0) #\#))
                    (loop tokens)
                    (loop (append tokens (string-tokenize line)))))))))))

(define eigen-test-tokens (list->vector (eigen-test-read-tokens eigen-test-path)))
(define eigen-test-pos 0)

(define (eigen-test-at-end?)
  (>= eigen-test-pos (vector-length eigen-test-tokens)))

(define (eigen-test-peek)
  (if (eigen-test-at-end?) #f (vector-ref eigen-test-tokens eigen-test-pos)))

(define (eigen-test-next!)
  (let ((t (eigen-test-peek)))
    (set! eigen-test-pos (+ eigen-test-pos 1))
    t))

(define (eigen-test-next-number)
  (let* ((t (eigen-test-next!))
         (v (and t (string->number t))))
    (unless v
      (error (string-append "bad number token in vectors file: "
                            (if t t "<eof>"))))
    v))

(define (eigen-test-next-dim)
  (let ((v (eigen-test-next-number)))
    (unless (and (integer? v) (>= v 0))
      (error "bad dimension token in vectors file"))
    (inexact->exact v)))

(define (eigen-test-read-matrix)
  (let ((rows (eigen-test-next-dim))
        (cols (eigen-test-next-dim)))
    (let loop-i ((i 0) (acc '()))
      (if (= i rows)
          (reverse acc)
          (let loop-j ((j 0) (row '()))
            (if (= j cols)
                (loop-i (+ i 1) (cons (reverse row) acc))
                (loop-j (+ j 1) (cons (eigen-test-next-number) row))))))))

(define (eigen-test-matrices-close? got expected tol)
  (cond
   ((not (list? got)) #f)
   ((not (= (length got) (length expected))) #f)
   (else
    (let row-loop ((grows got) (erows expected))
      (if (null? erows)
          #t
          (let ((grow (car grows)) (erow (car erows)))
            (if (or (not (list? grow)) (not (= (length grow) (length erow))))
                #f
                (let entry-loop ((g grow) (e erow))
                  (if (null? e)
                      (row-loop (cdr grows) (cdr erows))
                      (let ((v (car g)))
                        (and (eigen-finite? v)
                             (<= (abs (- v (car e))) tol)
                             (entry-loop (cdr g) (cdr e)))))))))))))

(define eigen-test-passed 0)
(define eigen-test-failed 0)

(let loop ()
  (unless (eigen-test-at-end?)
    (let ((kw (eigen-test-next!)))
      (unless (equal? kw "case")
        (display (string-append "error: expected 'case', got '"
                                (if kw kw "<eof>") "'\n")
                 (current-error-port))
        (exit 1))
      (let* ((name (eigen-test-next!))
             (op (eigen-test-next!))
             (status (eigen-test-next!))
             (tol-box (list 1e-9))
             (scalar-box (list #f)))
        (let opts ()
          (let ((p (eigen-test-peek)))
            (when (and p (string-contains p "=") (regexp-exec (make-regexp "^[A-Za-z0-9_]+=") p))
              (let* ((kv (eigen-test-next!))
                     (eqpos (string-index kv #\=))
                     (k (substring kv 0 eqpos))
                     (v (substring kv (+ eqpos 1))))
                (cond ((string=? k "tol") (set-car! tol-box (string->number v)))
                      ((string=? k "scalar") (set-car! scalar-box (string->number v)))
                      (else #f))
                (opts)))))
        (unless (equal? (eigen-test-next!) "a")
          (error (string-append "expected 'a' in case " name)))
        (let ((a (eigen-test-read-matrix))
              (b #f)
              (expected #f))
          (when (equal? (eigen-test-peek) "b")
            (eigen-test-next!)
            (set! b (eigen-test-read-matrix)))
          (when (equal? (eigen-test-peek) "expect")
            (eigen-test-next!)
            (set! expected (eigen-test-read-matrix)))
          (when (equal? (eigen-test-peek) "end")
            (eigen-test-next!))
          (let ((ok-call #t)
                (result #f)
                (tol (car tol-box))
                (scalar (car scalar-box)))
            (catch #t
              (lambda ()
                (set! result
                      (cond ((string=? op "add") (eigen-add a b))
                            ((string=? op "sub") (eigen-sub a b))
                            ((string=? op "mul") (eigen-mul a b))
                            ((string=? op "scale") (eigen-scale a scalar))
                            ((string=? op "transpose") (eigen-transpose a))
                            ((string=? op "det") (list (list (eigen-det a))))
                            ((string=? op "inverse") (eigen-inverse a))
                            (else (error (string-append "unknown op '" op "'"))))))
              (lambda args (set! ok-call #f)))
            (let ((case-ok
                   (cond ((string=? status "error") (not ok-call))
                         ((string=? status "ok")
                          (and ok-call
                               (eigen-test-matrices-close? result expected tol)))
                         (else #f))))
              (if case-ok
                  (begin (display (string-append "ok " name "\n"))
                         (set! eigen-test-passed (+ eigen-test-passed 1)))
                  (begin (display (string-append "FAIL " name "\n"))
                         (set! eigen-test-failed (+ eigen-test-failed 1))))))))
    (loop))))

(display (string-append (number->string eigen-test-passed) " passed, "
                        (number->string eigen-test-failed) " failed, "
                        (number->string (+ eigen-test-passed eigen-test-failed))
                        " total\n"))
(exit (if (zero? eigen-test-failed) 0 1))
