;; Runs the shared Eigen test vectors with plain Clojure.
;; Usage: clojure -M tests/vectors_test.clj [path-to-vectors.txt]
;; Default path is relative to the clients/clojure cwd:
;; ../../tests/vectors.txt

(require '[clojure.java.io :as io]
         '[clojure.string :as str])
(let [f (io/file *file*)]
  (load-file (str (io/file (.getParent (io/file (.getParent f))) "eigen.clj"))))
(ns eigen-test
  (:require [eigen :as eigen]
            [clojure.java.io :as io]
            [clojure.string :as str]))

(def path (or (first *command-line-args*) "../../tests/vectors.txt"))

(defn read-tokens [p]
  (when-not (.exists (io/file p))
    (binding [*out* *err*]
      (println (str "error: cannot open vectors file '" p "'")))
    (System/exit 1))
  (->> (slurp p)
       str/split-lines
       (remove #(str/starts-with? (str/triml %) "#"))
       (mapcat #(str/split (str/trim %) #"\s+"))
       (remove empty?)
       vec))

(def tokens (atom (read-tokens path)))
(def pos (atom 0))

(defn peek-tok []
  (when (< @pos (count @tokens)) (nth @tokens @pos)))

(defn next-tok []
  (let [t (peek-tok)]
    (swap! pos inc)
    t))

(defn next-number []
  (let [t (next-tok)]
    (try
      (Double/parseDouble t)
      (catch Exception _
        (throw (ex-info (str "bad number token in vectors file: " t) {}))))))

(defn next-dim []
  (let [v (next-number)]
    (when (not= v (Math/floor v))
      (throw (ex-info "bad dimension token in vectors file" {})))
    (long v)))

(defn read-matrix []
  (let [r (next-dim) c (next-dim)]
    (vec (repeatedly r (fn [] (vec (repeatedly c next-number)))))))

(defn finite? [v]
  (and (number? v)
       (not (Double/isNaN (double v)))
       (not (Double/isInfinite (double v)))))

(defn matrices-close? [got expected tol]
  (and (sequential? got)
       (= (count got) (count expected))
       (every? (fn [[grow erow]]
                 (and (= (count grow) (count erow))
                      (every? (fn [[gv ev]]
                                (and (finite? gv)
                                     (<= (Math/abs (- (double gv) (double ev))) tol)))
                              (map vector grow erow))))
               (map vector got expected))))

(def passed (atom 0))
(def failed (atom 0))

(while (peek-tok)
  (let [kw (next-tok)]
    (when (not= kw "case")
      (binding [*out* *err*]
        (println (str "error: expected 'case', got '" kw "'")))
      (System/exit 1)))
  (let [name (next-tok)
        op (next-tok)
        status (next-tok)]
    (loop [tol 1e-9 scalar nil]
      (let [p (peek-tok)]
        (if (and p (re-matches #"^[A-Za-z0-9_]+=.*" p))
          (let [[k v] (str/split (next-tok) #"=" 2)
                v (Double/parseDouble v)]
            (recur (if (= k "tol") v tol)
                   (if (= k "scalar") v scalar)))
          ;; proceed with case body using tol/scalar
          (do
            (when (not= (next-tok) "a")
              (throw (ex-info (str "expected 'a' in case " name) {})))
            (let [a (read-matrix)]
              (let [b (when (= (peek-tok) "b") (next-tok) (read-matrix))
                    expected (when (= (peek-tok) "expect") (next-tok) (read-matrix))]
                (when (= (peek-tok) "end") (next-tok))
                (let [[ok-call result]
                      (try
                        [true (case op
                                "add" (eigen/add a b)
                                "sub" (eigen/sub a b)
                                "mul" (eigen/mul a b)
                                "scale" (eigen/scale a scalar)
                                "transpose" (eigen/transpose a)
                                "det" [[(eigen/det a)]]
                                "inverse" (eigen/inverse a)
                                (throw (ex-info (str "unknown op '" op "'") {})))]
                        (catch Exception _ [false nil]))
                      case-ok (cond
                                (= status "error") (not ok-call)
                                (= status "ok") (and ok-call
                                                      (matrices-close? result expected tol))
                                :else false)]
                  (if case-ok
                    (do (println (str "ok " name)) (swap! passed inc))
                    (do (println (str "FAIL " name)) (swap! failed inc))))))))))))

(println (str @passed " passed, " @failed " failed, " (+ @passed @failed) " total"))
(System/exit (if (pos? @failed) 1 0))
