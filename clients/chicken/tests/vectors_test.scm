;;; Runs the shared Eigen test vectors with plain Chicken Scheme.
;;; Usage:
;;;   cat ../eigen.scm tests/vectors_test.scm > /tmp/test.scm
;;;   csi -s /tmp/test.scm tests/vectors.txt
;;; (the flake check and build.sh concatenate eigen.scm likewise)

(import (chicken process-context)
        (chicken condition)
        (chicken file))

(define eigen-test-args (command-line-arguments))
(define eigen-test-path
  (if (pair? eigen-test-args) (car eigen-test-args) "../../tests/vectors.txt"))

(define (eigen-test-read-tokens path)
  (unless (file-exists? path)
    (display (string-append "error: cannot open vectors file '" path "'\n")
             (current-error-port))
    (exit 1))
  (call-with-input-file path
    (lambda (port)
      (let loop ((tokens '()) (at-line-start #t) (in-comment #f)
                 (cur "") (cur-started #f))
        (let ((ch (read-char port)))
          (cond
           ((eof-object? ch)
            (reverse (if cur-started (cons cur tokens) tokens)))
           (in-comment
            (loop tokens (char=? ch #\newline) (not (char=? ch #\newline)) cur cur-started))
           ((and at-line-start (char=? ch #\#))
            (loop tokens #t #t cur cur-started))
           ((or (char=? ch #\space) (char=? ch #\tab) (char=? ch #\return))
            (loop (if cur-started (cons cur tokens) tokens) at-line-start #f "" #f))
           ((char=? ch #\newline)
            (loop (if cur-started (cons cur tokens) tokens) #t #f "" #f))
           (else
            (loop tokens #f #f (string-append cur (string ch)) #t))))))))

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

(define (eigen-test-next-number!)
  (let* ((t (eigen-test-next!))
         (v (and t (string->number t))))
    (unless v
      (display (string-append "error: bad number token in vectors file: "
                              (if t t "<eof>") "\n")
               (current-error-port))
      (exit 1))
    (exact->inexact v)))

(define (eigen-test-next-dim!)
  (let ((v (eigen-test-next-number!)))
    (unless (and (= v (truncate v)) (>= v 0))
      (display "error: bad dimension token in vectors file\n" (current-error-port))
      (exit 1))
    (inexact->exact v)))

(define (eigen-test-read-matrix!)
  (let ((rows (eigen-test-next-dim!))
        (cols (eigen-test-next-dim!)))
    (let loop-i ((i 0) (acc '()))
      (if (= i rows)
          (reverse acc)
          (let loop-j ((j 0) (row '()))
            (if (= j cols)
                (loop-i (+ i 1) (cons (reverse row) acc))
                (loop-j (+ j 1) (cons (eigen-test-next-number!) row))))))))

(define (eigen-test-matrices-close? got expected tol)
  (and (list? got)
       (= (length got) (length expected))
       (let loop ((grows got) (erows expected))
         (or (null? erows)
             (and (= (length (car grows)) (length (car erows)))
                  (let loop2 ((gcells (car grows)) (ecells (car erows)))
                    (or (null? ecells)
                        (and (eigen-finite? (car gcells))
                             (<= (abs (- (car gcells) (car ecells))) tol)
                             (loop2 (cdr gcells) (cdr ecells)))))
                  (loop (cdr grows) (cdr erows)))))))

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
            (when (and p (eigen-contains-char p #\=))
              (let* ((kv (eigen-test-next!))
                     (eqpos (let loop ((i 0))
                              (if (char=? (string-ref kv i) #\=) i (loop (+ i 1)))))
                     (k (substring kv 0 eqpos))
                     (v (string->number (substring kv (+ eqpos 1) (string-length kv)))))
                (cond ((string=? k "tol") (set-car! tol-box v))
                      ((string=? k "scalar") (set-car! scalar-box v))
                      (else #f))
                (opts)))))
        (unless (equal? (eigen-test-next!) "a")
          (error (string-append "expected 'a' in case " name)))
        (let ((a (eigen-test-read-matrix!))
              (b #f)
              (expected #f))
          (when (equal? (eigen-test-peek) "b")
            (eigen-test-next!)
            (set! b (eigen-test-read-matrix!)))
          (when (equal? (eigen-test-peek) "expect")
            (eigen-test-next!)
            (set! expected (eigen-test-read-matrix!)))
          (when (equal? (eigen-test-peek) "end")
            (eigen-test-next!))
          (let ((ok-call #t)
                (result #f)
                (tol (car tol-box))
                (scalar (car scalar-box)))
            (condition-case
                (set! result
                      (cond ((string=? op "add") (eigen-add a b))
                            ((string=? op "sub") (eigen-sub a b))
                            ((string=? op "mul") (eigen-mul a b))
                            ((string=? op "scale") (eigen-scale a scalar))
                            ((string=? op "transpose") (eigen-transpose a))
                            ((string=? op "det") (list (list (eigen-det a))))
                            ((string=? op "inverse") (eigen-inverse a))
                            (else (error (string-append "unknown op '" op "'")))))
              (e (exn) (set! ok-call #f)))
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
