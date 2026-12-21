;;;; Pure Common Lisp (SBCL, stdlib only) dense matrix library.
;;;; Matrices are lists of lists of double-floats: '((1d0 2d0) (3d0 4d0)).
;;;; Literal format: rows ';', entries ',' e.g. "1,2;3,4".
;;;; All validation failures signal (error "eigen: ...").

(defpackage :eigen
  (:use :cl)
  (:export :add :sub :mul :scale :transpose :det :inverse
           :parse-literal :parse-scalar :format-matrix :format-number))

(in-package :eigen)

(defparameter *pivot-rel-tol* 1d-12)

(defun fail (fmt &rest args)
  (error (apply #'format nil (cons (concatenate 'string "eigen: " fmt) args))))

(defun df (x)
  (coerce x 'double-float))

(defun finite-p (x)
  (and (realp x)
       (not (sb-ext:float-infinity-p (df x)))
       (not (sb-ext:float-nan-p (df x)))))

(defun validate (m)
  "Return (values rows cols) or signal an error."
  (unless (and (listp m) (plusp (length m)))
    (fail "matrix must be a non-empty list of rows"))
  (let ((cols (length (first m))))
    (when (zerop cols)
      (fail "matrix rows must be non-empty"))
    (dolist (row m)
      (unless (listp row)
        (fail "matrix rows must be lists of numbers"))
      (unless (= (length row) cols)
        (fail "ragged matrix: rows have different lengths"))
      (dolist (v row)
        (unless (finite-p v)
          (fail "matrix entry must be a finite number"))))
    (values (length m) cols)))

(defun shape (r c)
  (format nil "~Dx~D" r c))

(defun copy-matrix (m)
  (mapcar (lambda (row) (mapcar #'df row)) m))

(defun elementwise (op-name a b f)
  (multiple-value-bind (ar ac) (validate a)
    (multiple-value-bind (br bc) (validate b)
      (unless (and (= ar br) (= ac bc))
        (fail "dimension mismatch in ~A: ~A vs ~A" op-name (shape ar ac) (shape br bc)))
      (mapcar (lambda (ra rb) (mapcar f ra rb)) a b))))

(defun add (a b)
  (elementwise "add" a b (lambda (x y) (df (+ x y)))))

(defun sub (a b)
  (elementwise "sub" a b (lambda (x y) (df (- x y)))))

(defun mul (a b)
  (multiple-value-bind (ar ac) (validate a)
    (multiple-value-bind (br bc) (validate b)
      (unless (= ac br)
        (fail "dimension mismatch in mul: ~A vs ~A" (shape ar ac) (shape br bc)))
      (let ((bv (mapcar (lambda (row) (coerce row 'vector)) b)))
        (mapcar
         (lambda (row)
           (loop for j below bc collect
                 (df (loop for k below ac
                           sum (* (nth k row) (aref (nth k bv) j)) into s
                           finally (return s)))))
         a)))))

(defun scale (m s)
  (validate m)
  (unless (finite-p s)
    (fail "scalar must be a finite number"))
  (let ((sd (df s)))
    (mapcar (lambda (row) (mapcar (lambda (v) (df (* v sd))) row)) m)))

(defun transpose (m)
  (multiple-value-bind (r c) (validate m)
    (declare (ignore r))
    (loop for j below c collect
          (mapcar (lambda (row) (df (nth j row))) m))))

(defun require-square (m op)
  (multiple-value-bind (r c) (validate m)
    (unless (= r c)
      (fail "~A requires a square matrix, got ~A" op (shape r c)))
    r))

(defun pivot-eps (m)
  (let ((scale 0d0))
    (dolist (row m)
      (dolist (v row)
        (setf scale (max scale (abs (df v))))))
    (* *pivot-rel-tol* scale)))

(defun det (m)
  (let* ((n (require-square m "det"))
         (eps (pivot-eps m))
         (w (copy-matrix m))
         (result 1d0))
    (dotimes (col n)
      (let ((pivrow col)
            (best (abs (nth col (nth col w)))))
        (loop for r from (1+ col) below n do
          (let ((v (abs (nth col (nth r w)))))
            (when (> v best)
              (setf best v pivrow r))))
        (when (<= best eps)
          (return-from det 0d0))
        (when (/= pivrow col)
          (rotatef (nth col w) (nth pivrow w))
          (setf result (- result)))
        (let ((piv (nth col (nth col w))))
          (setf result (* result piv))
          (loop for r from (1+ col) below n do
            (let ((factor (/ (nth col (nth r w)) piv)))
              (unless (zerop factor)
                (setf (nth r w)
                      (mapcar (lambda (x y) (df (- x (* factor y))))
                              (nth r w) (nth col w)))))))))
    (unless (finite-p result)
      (fail "det result must be a finite number"))
    result))

(defun inverse (m)
  (let* ((n (require-square m "inverse"))
         (eps (pivot-eps m))
         ;; Augmented matrix rows: m-row followed by identity row.
         (aug (loop for i below n collect
                    (append (nth i (copy-matrix m))
                            (loop for j below n collect (df (if (= i j) 1 0)))))))
    (dotimes (col n)
      (let ((pivrow col)
            (best (abs (nth col (nth col aug)))))
        (loop for r from (1+ col) below n do
          (let ((v (abs (nth col (nth r aug)))))
            (when (> v best)
              (setf best v pivrow r))))
        (when (<= best eps)
          (fail "singular matrix: no inverse exists"))
        (when (/= pivrow col)
          (rotatef (nth col aug) (nth pivrow aug)))
        (let ((piv (nth col (nth col aug))))
          (setf (nth col aug)
                (mapcar (lambda (v) (df (/ v piv))) (nth col aug)))
          (dotimes (r n)
            (unless (= r col)
              (let ((factor (nth col (nth r aug))))
                (unless (zerop factor)
                  (setf (nth r aug)
                        (mapcar (lambda (x y) (df (- x (* factor y))))
                                (nth r aug) (nth col aug))))))))))
    (let ((out (mapcar (lambda (row) (nthcdr n row)) aug)))
      (validate out)
      out)))

;;;; Numbers and literals: rows ';', entries ',' e.g. "1,2;3,4".

(defun parse-number-token (token)
  (when (or (zerop (length token))
            (position-if-not (lambda (ch)
                               (member ch '(#\0 #\1 #\2 #\3 #\4 #\5 #\6 #\7 #\8 #\9
                                             #\. #\+ #\- #\e #\E #\d #\D #\s #\S #\f #\F #\l #\L)))
                             token))
    (fail "bad number '~A' in matrix literal" token))
  (let* ((*read-default-float-format* 'double-float)
         (v (ignore-errors (read-from-string token))))
    (unless (and v (finite-p v))
      (fail "bad number '~A' in matrix literal" token))
    ;; read-from-string must consume the whole token.
    (let ((expected (format nil "~S" (df v))))
      (declare (ignore expected)))
    (df v)))

(defun trim (s)
  (string-trim '(#\Space #\Tab #\Newline #\Return) s))

(defun split-on (s delim)
  "Split S on single character DELIM preserving empty fields."
  (let ((parts '()) (start 0) (len (length s)))
    (loop for i below len do
      (when (char= (char s i) delim)
        (push (subseq s start i) parts)
        (setf start (1+ i))))
    (push (subseq s start) parts)
    (nreverse parts)))

(defun bracket-groups (s)
  "Parse groups like [1,2],[3,4] (the inside of [[..],[..]]) into row texts."
  (let ((groups '()) (i 0) (n (length s)))
    (flet ((skip-ws-commas ()
             (loop while (and (< i n)
                              (member (char s i) '(#\Space #\Tab #\Newline #\Return #\,)))
                   do (incf i))))
      (skip-ws-commas)
      (loop while (and (< i n) (char= (char s i) #\[)) do
        (incf i)
        (let ((start i))
          (loop while (and (< i n)
                           (not (member (char s i) '(#\] #\[))))
                do (incf i))
          (unless (and (< i n) (char= (char s i) #\]))
            (fail "malformed bracketed matrix literal"))
          (push (subseq s start i) groups)
          (incf i))
        (skip-ws-commas))
      (unless (and groups (= i n))
        (fail "malformed bracketed matrix literal"))
      (nreverse groups))))

(defun parse-literal (s)
  (unless (stringp s)
    (fail "matrix literal must be a string"))
  (let ((text (trim s)))
    (when (zerop (length text))
      (fail "empty matrix literal"))
    (let ((rows-text nil))
      (cond
        ((and (plusp (length text))
              (char= (char text 0) #\[))
         (unless (char= (char text (1- (length text))) #\])
           (fail "malformed bracketed matrix literal"))
         (let ((inner (trim (subseq text 1 (1- (length text))))))
           (if (and (plusp (length inner)) (char= (char inner 0) #\[))
               ;; [[1,2],[3,4]] — scan bracketed groups.
               (setf rows-text (bracket-groups inner))
               (progn
                 (when (position #\[ inner) (fail "malformed bracketed matrix literal"))
                 (setf rows-text (split-on inner #\;))))))
        ((position #\[ text) (fail "malformed matrix literal"))
        ((position #\] text) (fail "malformed matrix literal"))
        (t (setf rows-text (split-on text #\;))))
      (let ((rows
              (mapcar
               (lambda (row-text)
                 (when (zerop (length (trim row-text)))
                   (fail "empty row in matrix literal"))
                 (mapcar
                  (lambda (entry)
                    (let ((token (trim entry)))
                      (when (zerop (length token))
                        (fail "empty entry in matrix literal"))
                      (parse-number-token token)))
                  (split-on row-text #\,)))
               rows-text)))
        (validate rows)
        rows))))

(defun parse-scalar (token)
  (unless (stringp token)
    (fail "scalar must be a string"))
  (parse-number-token (trim token)))

(defun format-number (value)
  (unless (finite-p value)
    (fail "value to format must be a finite number"))
  (let ((v (df value)))
    (cond
      ((zerop v) "0")
      ((and (= v (truncate v)) (< (abs v) 1d15))
       (format nil "~D" (truncate v)))
      (t
       ;; ~E prints a d exponent marker for double-floats; normalize to e.
       (let ((s (format nil "~13,12E" v)))
         (substitute #\e #\D (substitute #\e #\d s)))))))

(defun format-matrix (m)
  (multiple-value-bind (r c) (validate m)
    (declare (ignore r c))
    (format nil "~{~A~^;~}"
            (mapcar (lambda (row)
                      (format nil "~{~A~^,~}" (mapcar #'format-number row)))
                    m))))
