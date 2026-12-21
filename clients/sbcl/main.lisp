;;;; CLI: eigen <op> <a> [b]  |  eigen scale <scalar> <a>
;;;; ops: add sub mul scale transpose det inverse
;;;; Matrices use the literal format "1,2;3,4" (rows ';', entries ',').
;;;;
;;;; Run: sbcl --non-interactive --load main.lisp -- <args...>
;;;; (the flake wrapper does exactly this)

;;;; Load eigen.lisp relative to this script. SBCL strips --load from
;;;; *posix-argv*, but *load-pathname* is bound to this file while loading.
(load (merge-pathnames "eigen.lisp" *load-pathname*))

(defun cli-usage ()
  (format *error-output* "usage: eigen <op> <a> [b]~%")
  (format *error-output* "       eigen scale <scalar> <a>~%")
  (format *error-output* "ops: add sub mul scale transpose det inverse~%")
  (sb-ext:exit :code 2))

(defun cli-args ()
  "User args: *posix-argv* minus the program name and an optional --."
  (let ((rest (cdr sb-ext:*posix-argv*)))
    (if (and rest (string= (first rest) "--"))
        (cdr rest)
        rest)))

(defun cli-main ()
  (let ((args (cli-args)))
    (unless args (cli-usage))
    (let ((op (first args))
          (n (length args)))
      (flet ((need (arity)
               (unless (= n arity) (cli-usage))))
        (handler-case
            (format t "~A~%"
                    (cond
                      ((string= op "scale")
                       (need 3)
                       (eigen:format-matrix
                        (eigen:scale (eigen:parse-literal (third args))
                                     (eigen:parse-scalar (second args)))))
                      ((string= op "det")
                       (need 2)
                       (eigen:format-number
                        (eigen:det (eigen:parse-literal (second args)))))
                      ((string= op "transpose")
                       (need 2)
                       (eigen:format-matrix
                        (eigen:transpose (eigen:parse-literal (second args)))))
                      ((string= op "inverse")
                       (need 2)
                       (eigen:format-matrix
                        (eigen:inverse (eigen:parse-literal (second args)))))
                      ((member op '("add" "sub" "mul") :test #'string=)
                       (need 3)
                       (eigen:format-matrix
                        (funcall (symbol-function (find-symbol (string-upcase op) :eigen))
                                 (eigen:parse-literal (second args))
                                 (eigen:parse-literal (third args)))))
                      (t (cli-usage))))
          (error (e)
            (format *error-output* "error: ~A~%" e)
            (sb-ext:exit :code 1))))
      (sb-ext:exit :code 0))))

(cli-main)
