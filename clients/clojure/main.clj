;; CLI: eigen <op> <a> [b]  |  eigen scale <scalar> <a>
;; ops: add sub mul scale transpose det inverse
;; Matrices use the literal format "1,2;3,4" (rows ';', entries ',').
;; Run: clojure -M clients/clojure/main.clj <args...>

(require '[clojure.java.io :as io])
(load-file (str (io/file (.getParent (io/file *file*)) "eigen.clj")))
(ns eigen-main
  (:require [eigen :as eigen]))

(defn usage []
  (binding [*out* *err*]
    (println "usage: eigen <op> <a> [b]")
    (println "       eigen scale <scalar> <a>")
    (println "ops: add sub mul scale transpose det inverse"))
  (System/exit 2))

(let [args (vec *command-line-args*)]
  (when (empty? args) (usage))
  (let [op (first args)
        n (count args)]
    (try
      (println
       (cond
         (= op "scale")
         (do (when (not= n 3) (usage))
             (eigen/format-matrix
              (eigen/scale (eigen/parse-literal (nth args 2))
                           (eigen/parse-scalar (nth args 1)))))

         (= op "det")
         (do (when (not= n 2) (usage))
             (eigen/format-number
              (eigen/det (eigen/parse-literal (nth args 1)))))

         (= op "transpose")
         (do (when (not= n 2) (usage))
             (eigen/format-matrix
              (eigen/transpose (eigen/parse-literal (nth args 1)))))

         (= op "inverse")
         (do (when (not= n 2) (usage))
             (eigen/format-matrix
              (eigen/inverse (eigen/parse-literal (nth args 1)))))

         (contains? #{"add" "sub" "mul"} op)
         (do (when (not= n 3) (usage))
             (eigen/format-matrix
              ((get {:add eigen/add :sub eigen/sub :mul eigen/mul}
                    (keyword op))
               (eigen/parse-literal (nth args 1))
               (eigen/parse-literal (nth args 2)))))

         :else (usage)))
      (catch clojure.lang.ExceptionInfo e
        (binding [*out* *err*]
          (println (str "error: " (.getMessage e))))
        (System/exit 1))
      (catch Exception e
        (binding [*out* *err*]
          (println (str "error: " (.getMessage e))))
        (System/exit 1))))
  (System/exit 0))
