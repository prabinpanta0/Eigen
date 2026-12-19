      *> math-proc.cpy -- shared math paragraphs for the Eigen COBOL
      *> clients. COPY this in PROCEDURE DIVISION.
      *>
      *> Conventions: operands in WS-A / WS-B, result in WS-R,
      *> determinant in WS-DETVAL, scale factor in WS-SCALAR.
      *> WS-STATUS: 0 ok, 1 dimension mismatch, 2 bad argument,
      *> 3 singular (matches the C++ engine's codes).
      *> Singularity is scale-aware: pivot <= 1e-12 * max|entry|.

       PARSE-NUMBER.
      *> Input WS-NUM-TOK (PIC X(64)), output WS-NUM-VAL / WS-STATUS.
           MOVE 0 TO WS-STATUS
           MOVE 0 TO WS-NUM-VAL
           MOVE 0 TO WS-NUM-POS
           PERFORM VARYING WS-IDX-N FROM 1 BY 1
               UNTIL WS-IDX-N > 64
               IF WS-NUM-TOK(WS-IDX-N:1) = "E"
                   OR WS-NUM-TOK(WS-IDX-N:1) = "e"
                   MOVE WS-IDX-N TO WS-NUM-POS
               END-IF
           END-PERFORM
           IF WS-NUM-POS > 0
               MOVE WS-NUM-TOK(1:WS-NUM-POS - 1)
                 TO WS-NUM-MANT
               COMPUTE WS-NUM-VAL =
                   FUNCTION NUMVAL(WS-NUM-MANT)
               MOVE WS-NUM-TOK(WS-NUM-POS + 1:)
                 TO WS-NUM-EXPS
               COMPUTE WS-NUM-EXP = FUNCTION NUMVAL(WS-NUM-EXPS)
               COMPUTE WS-NUM-VAL =
                   WS-NUM-VAL * (10 ** WS-NUM-EXP)
           ELSE
               COMPUTE WS-NUM-VAL = FUNCTION NUMVAL(WS-NUM-TOK)
           END-IF
           IF WS-NUM-VAL NOT = WS-NUM-VAL
               MOVE 2 TO WS-STATUS
           END-IF
           IF WS-NUM-VAL > 1.0E308 OR WS-NUM-VAL < -1.0E308
               MOVE 2 TO WS-STATUS
           END-IF
           IF FUNCTION LENGTH(FUNCTION TRIM(WS-NUM-TOK)) = 0
               MOVE 2 TO WS-STATUS
           END-IF
           .

       PARSE-LITERAL.
      *> Input WS-PARSE-STR / WS-TARGET (1=A 2=B 3=E).
      *> Output target table + dims, WS-STATUS.
           MOVE 0 TO WS-STATUS
           MOVE 1 TO WS-P-ROW WS-P-COL
           MOVE 0 TO WS-P-COLS0
           MOVE SPACES TO WS-CELL-BUF
           MOVE 1 TO WS-CELL-LEN
           PERFORM VARYING WS-P-POS FROM 1 BY 1
               UNTIL WS-P-POS > WS-PARSE-LEN
                   OR WS-STATUS NOT = 0
               EVALUATE WS-PARSE-STR(WS-P-POS:1)
                   WHEN ","
                       PERFORM STORE-CELL
                   WHEN ";"
                       PERFORM STORE-CELL
                       IF WS-STATUS = 0
                           PERFORM END-ROW
                       END-IF
                   WHEN OTHER
                       IF WS-CELL-LEN <= 64
                           MOVE WS-PARSE-STR(WS-P-POS:1)
                             TO WS-CELL-BUF(WS-CELL-LEN:1)
                           ADD 1 TO WS-CELL-LEN
                       ELSE
                           MOVE 2 TO WS-STATUS
                       END-IF
               END-EVALUATE
           END-PERFORM
           IF WS-STATUS = 0
               PERFORM STORE-CELL
           END-IF
           IF WS-STATUS = 0
               PERFORM END-ROW
               PERFORM ASSIGN-DIMS
           END-IF
           .

       STORE-CELL.
           MOVE WS-CELL-BUF TO WS-NUM-TOK
           PERFORM PARSE-NUMBER
           IF WS-STATUS NOT = 0
               EXIT PARAGRAPH
           END-IF
           IF WS-P-ROW > 10 OR WS-P-COL > 10
               MOVE 2 TO WS-STATUS
               EXIT PARAGRAPH
           END-IF
           EVALUATE WS-TARGET
               WHEN 1
                   MOVE WS-NUM-VAL TO WS-A-CELL(WS-P-ROW, WS-P-COL)
               WHEN 2
                   MOVE WS-NUM-VAL TO WS-B-CELL(WS-P-ROW, WS-P-COL)
               WHEN OTHER
                   MOVE WS-NUM-VAL TO WS-E-CELL(WS-P-ROW, WS-P-COL)
           END-EVALUATE
           ADD 1 TO WS-P-COL
           MOVE SPACES TO WS-CELL-BUF
           MOVE 1 TO WS-CELL-LEN
           .

       END-ROW.
           IF WS-P-COLS0 = 0
               COMPUTE WS-P-COLS0 = WS-P-COL - 1
               IF WS-P-COLS0 = 0
                   MOVE 2 TO WS-STATUS
               END-IF
           ELSE
               IF WS-P-COL - 1 NOT = WS-P-COLS0
                   MOVE 1 TO WS-STATUS
               END-IF
           END-IF
           ADD 1 TO WS-P-ROW
           MOVE 1 TO WS-P-COL
           .

       ASSIGN-DIMS.
           EVALUATE WS-TARGET
               WHEN 1
                   COMPUTE WS-A-ROWS = WS-P-ROW - 1
                   MOVE WS-P-COLS0 TO WS-A-COLS
               WHEN 2
                   COMPUTE WS-B-ROWS = WS-P-ROW - 1
                   MOVE WS-P-COLS0 TO WS-B-COLS
               WHEN OTHER
                   COMPUTE WS-E-ROWS = WS-P-ROW - 1
                   MOVE WS-P-COLS0 TO WS-E-COLS
           END-EVALUATE
           .

       CHECK-A-FINITE.
           MOVE 0 TO WS-STATUS
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-A-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-A-COLS
                   IF WS-A-CELL(WS-IDX-I, WS-IDX-J)
                       NOT = WS-A-CELL(WS-IDX-I, WS-IDX-J)
                       MOVE 2 TO WS-STATUS
                   END-IF
                   IF WS-A-CELL(WS-IDX-I, WS-IDX-J) > 1.0E308
                       OR WS-A-CELL(WS-IDX-I, WS-IDX-J) < -1.0E308
                       MOVE 2 TO WS-STATUS
                   END-IF
               END-PERFORM
           END-PERFORM
           .

       CHECK-B-FINITE.
           MOVE 0 TO WS-STATUS
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-B-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-B-COLS
                   IF WS-B-CELL(WS-IDX-I, WS-IDX-J)
                       NOT = WS-B-CELL(WS-IDX-I, WS-IDX-J)
                       MOVE 2 TO WS-STATUS
                   END-IF
                   IF WS-B-CELL(WS-IDX-I, WS-IDX-J) > 1.0E308
                       OR WS-B-CELL(WS-IDX-I, WS-IDX-J) < -1.0E308
                       MOVE 2 TO WS-STATUS
                   END-IF
               END-PERFORM
           END-PERFORM
           .

       CHECK-R-FINITE.
           MOVE 0 TO WS-STATUS
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-R-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-R-COLS
                   IF WS-R-CELL(WS-IDX-I, WS-IDX-J)
                       NOT = WS-R-CELL(WS-IDX-I, WS-IDX-J)
                       MOVE 2 TO WS-STATUS
                   END-IF
                   IF WS-R-CELL(WS-IDX-I, WS-IDX-J) > 1.0E308
                       OR WS-R-CELL(WS-IDX-I, WS-IDX-J) < -1.0E308
                       MOVE 2 TO WS-STATUS
                   END-IF
               END-PERFORM
           END-PERFORM
           .

       OP-ADD.
           PERFORM CHECK-A-FINITE
           IF WS-STATUS NOT = 0 EXIT PARAGRAPH END-IF
           PERFORM CHECK-B-FINITE
           IF WS-STATUS NOT = 0 EXIT PARAGRAPH END-IF
           IF WS-A-ROWS NOT = WS-B-ROWS OR WS-A-COLS NOT = WS-B-COLS
               MOVE 1 TO WS-STATUS
               EXIT PARAGRAPH
           END-IF
           MOVE WS-A-ROWS TO WS-R-ROWS
           MOVE WS-A-COLS TO WS-R-COLS
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-R-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-R-COLS
                   COMPUTE WS-R-CELL(WS-IDX-I, WS-IDX-J) =
                       WS-A-CELL(WS-IDX-I, WS-IDX-J)
                       + WS-B-CELL(WS-IDX-I, WS-IDX-J)
               END-PERFORM
           END-PERFORM
           PERFORM CHECK-R-FINITE
           .

       OP-SUB.
           PERFORM CHECK-A-FINITE
           IF WS-STATUS NOT = 0 EXIT PARAGRAPH END-IF
           PERFORM CHECK-B-FINITE
           IF WS-STATUS NOT = 0 EXIT PARAGRAPH END-IF
           IF WS-A-ROWS NOT = WS-B-ROWS OR WS-A-COLS NOT = WS-B-COLS
               MOVE 1 TO WS-STATUS
               EXIT PARAGRAPH
           END-IF
           MOVE WS-A-ROWS TO WS-R-ROWS
           MOVE WS-A-COLS TO WS-R-COLS
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-R-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-R-COLS
                   COMPUTE WS-R-CELL(WS-IDX-I, WS-IDX-J) =
                       WS-A-CELL(WS-IDX-I, WS-IDX-J)
                       - WS-B-CELL(WS-IDX-I, WS-IDX-J)
               END-PERFORM
           END-PERFORM
           PERFORM CHECK-R-FINITE
           .

       OP-MUL.
           PERFORM CHECK-A-FINITE
           IF WS-STATUS NOT = 0 EXIT PARAGRAPH END-IF
           PERFORM CHECK-B-FINITE
           IF WS-STATUS NOT = 0 EXIT PARAGRAPH END-IF
           IF WS-A-COLS NOT = WS-B-ROWS
               MOVE 1 TO WS-STATUS
               EXIT PARAGRAPH
           END-IF
           MOVE WS-A-ROWS TO WS-R-ROWS
           MOVE WS-B-COLS TO WS-R-COLS
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-R-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-R-COLS
                   MOVE 0 TO WS-TMP-VAL
                   PERFORM VARYING WS-IDX-K FROM 1 BY 1
                       UNTIL WS-IDX-K > WS-A-COLS
                       COMPUTE WS-TMP-VAL = WS-TMP-VAL
                           + WS-A-CELL(WS-IDX-I, WS-IDX-K)
                           * WS-B-CELL(WS-IDX-K, WS-IDX-J)
                   END-PERFORM
                   MOVE WS-TMP-VAL
                     TO WS-R-CELL(WS-IDX-I, WS-IDX-J)
               END-PERFORM
           END-PERFORM
           PERFORM CHECK-R-FINITE
           .

       OP-SCALE.
           IF WS-SCALAR NOT = WS-SCALAR
               MOVE 2 TO WS-STATUS
               EXIT PARAGRAPH
           END-IF
           IF WS-SCALAR > 1.0E308 OR WS-SCALAR < -1.0E308
               MOVE 2 TO WS-STATUS
               EXIT PARAGRAPH
           END-IF
           PERFORM CHECK-A-FINITE
           IF WS-STATUS NOT = 0 EXIT PARAGRAPH END-IF
           MOVE WS-A-ROWS TO WS-R-ROWS
           MOVE WS-A-COLS TO WS-R-COLS
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-R-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-R-COLS
                   COMPUTE WS-R-CELL(WS-IDX-I, WS-IDX-J) =
                       WS-A-CELL(WS-IDX-I, WS-IDX-J) * WS-SCALAR
               END-PERFORM
           END-PERFORM
           PERFORM CHECK-R-FINITE
           .

       OP-TRANSPOSE.
           PERFORM CHECK-A-FINITE
           IF WS-STATUS NOT = 0 EXIT PARAGRAPH END-IF
           MOVE WS-A-COLS TO WS-R-ROWS
           MOVE WS-A-ROWS TO WS-R-COLS
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-R-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-R-COLS
                   MOVE WS-A-CELL(WS-IDX-J, WS-IDX-I)
                     TO WS-R-CELL(WS-IDX-I, WS-IDX-J)
               END-PERFORM
           END-PERFORM
           MOVE 0 TO WS-STATUS
           .

       COMPUTE-EPS.
      *> WS-MAXABS = max |WS-A-CELL| (A dims), WS-EPS = 1e-12 * that.
           MOVE 0 TO WS-MAXABS
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-A-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-A-COLS
                   IF FUNCTION ABS(WS-A-CELL(WS-IDX-I, WS-IDX-J))
                       > WS-MAXABS
                       MOVE FUNCTION ABS(
                           WS-A-CELL(WS-IDX-I, WS-IDX-J))
                         TO WS-MAXABS
                   END-IF
               END-PERFORM
           END-PERFORM
           COMPUTE WS-EPS = 1.0E-12 * WS-MAXABS
           .

       OP-DET.
           PERFORM CHECK-A-FINITE
           IF WS-STATUS NOT = 0 EXIT PARAGRAPH END-IF
           IF WS-A-ROWS NOT = WS-A-COLS
               MOVE 1 TO WS-STATUS
               EXIT PARAGRAPH
           END-IF
           PERFORM COMPUTE-EPS
      *> Copy A into R as the work matrix.
           MOVE WS-A-ROWS TO WS-R-ROWS
           MOVE WS-A-COLS TO WS-R-COLS
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-R-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-R-COLS
                   MOVE WS-A-CELL(WS-IDX-I, WS-IDX-J)
                     TO WS-R-CELL(WS-IDX-I, WS-IDX-J)
               END-PERFORM
           END-PERFORM
           MOVE 1.0 TO WS-DETVAL
           MOVE 0 TO WS-STATUS
           MOVE 0 TO WS-SING-FLAG
           PERFORM VARYING WS-IDX-K FROM 1 BY 1
               UNTIL WS-IDX-K > WS-R-ROWS OR WS-SING-FLAG = 1
               PERFORM FIND-PIVOT-R
               IF WS-BEST <= WS-EPS
                   MOVE 0.0 TO WS-DETVAL
                   MOVE 1 TO WS-SING-FLAG
               ELSE
                   IF WS-IDX-IP NOT = WS-IDX-K
                       PERFORM SWAP-ROWS-R
                       COMPUTE WS-DETVAL = -WS-DETVAL
                   END-IF
                   MOVE WS-R-CELL(WS-IDX-K, WS-IDX-K)
                     TO WS-PIVVAL
                   COMPUTE WS-DETVAL = WS-DETVAL * WS-PIVVAL
                   PERFORM ELIM-BELOW-R
               END-IF
           END-PERFORM
           .

       FIND-PIVOT-R.
      *> Over rows K.. of WS-R column K: WS-IDX-IP = argmax row.
           MOVE WS-IDX-K TO WS-IDX-IP
           MOVE FUNCTION ABS(WS-R-CELL(WS-IDX-K, WS-IDX-K))
             TO WS-BEST
           PERFORM VARYING WS-IDX-FP FROM WS-IDX-K BY 1
               UNTIL WS-IDX-FP > WS-R-ROWS
               IF FUNCTION ABS(WS-R-CELL(WS-IDX-FP, WS-IDX-K))
                   > WS-BEST
                   MOVE FUNCTION ABS(
                       WS-R-CELL(WS-IDX-FP, WS-IDX-K)) TO WS-BEST
                   MOVE WS-IDX-FP TO WS-IDX-IP
               END-IF
           END-PERFORM
           .

       SWAP-ROWS-R.
           PERFORM VARYING WS-IDX-SW FROM 1 BY 1
               UNTIL WS-IDX-SW > WS-R-COLS
               MOVE WS-R-CELL(WS-IDX-K, WS-IDX-SW) TO WS-TMP-VAL
               MOVE WS-R-CELL(WS-IDX-IP, WS-IDX-SW)
                 TO WS-R-CELL(WS-IDX-K, WS-IDX-SW)
               MOVE WS-TMP-VAL TO WS-R-CELL(WS-IDX-IP, WS-IDX-SW)
           END-PERFORM
           .

       ELIM-BELOW-R.
           PERFORM VARYING WS-IDX-EI FROM 1 BY 1
               UNTIL WS-IDX-EI > WS-R-ROWS
               IF WS-IDX-EI > WS-IDX-K
                   COMPUTE WS-FACTOR =
                       WS-R-CELL(WS-IDX-EI, WS-IDX-K) / WS-PIVVAL
                   IF WS-FACTOR NOT = 0
                       PERFORM VARYING WS-IDX-EJ FROM WS-IDX-K BY 1
                           UNTIL WS-IDX-EJ > WS-R-COLS
                           COMPUTE WS-R-CELL(WS-IDX-EI, WS-IDX-EJ) =
                               WS-R-CELL(WS-IDX-EI, WS-IDX-EJ)
                               - WS-FACTOR
                               * WS-R-CELL(WS-IDX-K, WS-IDX-EJ)
                       END-PERFORM
                   END-IF
               END-IF
           END-PERFORM
           .

       OP-INVERSE.
           PERFORM CHECK-A-FINITE
           IF WS-STATUS NOT = 0 EXIT PARAGRAPH END-IF
           IF WS-A-ROWS NOT = WS-A-COLS
               MOVE 1 TO WS-STATUS
               EXIT PARAGRAPH
           END-IF
           PERFORM COMPUTE-EPS
      *> Build augmented [A | I] in WS-AUG (20 wide).
           MOVE WS-A-ROWS TO WS-R-ROWS
           MOVE WS-A-COLS TO WS-R-COLS
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-A-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > 20
                   MOVE 0 TO WS-AUG-CELL(WS-IDX-I, WS-IDX-J)
               END-PERFORM
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-A-COLS
                   MOVE WS-A-CELL(WS-IDX-I, WS-IDX-J)
                     TO WS-AUG-CELL(WS-IDX-I, WS-IDX-J)
               END-PERFORM
               COMPUTE WS-IDX-J = WS-A-COLS + WS-IDX-I
               MOVE 1.0 TO WS-AUG-CELL(WS-IDX-I, WS-IDX-J)
           END-PERFORM
           MOVE 0 TO WS-STATUS
           MOVE 0 TO WS-SING-FLAG
           PERFORM VARYING WS-IDX-K FROM 1 BY 1
               UNTIL WS-IDX-K > WS-A-ROWS OR WS-SING-FLAG = 1
               PERFORM FIND-PIVOT-AUG
               IF WS-BEST <= WS-EPS
                   MOVE 3 TO WS-STATUS
                   MOVE 1 TO WS-SING-FLAG
               ELSE
                   IF WS-IDX-IP NOT = WS-IDX-K
                       PERFORM SWAP-ROWS-AUG
                   END-IF
                   MOVE WS-AUG-CELL(WS-IDX-K, WS-IDX-K)
                     TO WS-PIVVAL
                   PERFORM VARYING WS-IDX-J FROM 1 BY 1
                       UNTIL WS-IDX-J > 20
                       COMPUTE WS-AUG-CELL(WS-IDX-K, WS-IDX-J) =
                           WS-AUG-CELL(WS-IDX-K, WS-IDX-J) / WS-PIVVAL
                   END-PERFORM
                   PERFORM ELIM-OTHERS-AUG
               END-IF
           END-PERFORM
           IF WS-STATUS = 0
               PERFORM VARYING WS-IDX-I FROM 1 BY 1
                   UNTIL WS-IDX-I > WS-R-ROWS
                   PERFORM VARYING WS-IDX-J FROM 1 BY 1
                       UNTIL WS-IDX-J > WS-R-COLS
                       COMPUTE WS-IDX-K = WS-A-COLS + WS-IDX-J
                       MOVE WS-AUG-CELL(WS-IDX-I, WS-IDX-K)
                         TO WS-R-CELL(WS-IDX-I, WS-IDX-J)
                   END-PERFORM
               END-PERFORM
               PERFORM CHECK-R-FINITE
           END-IF
           .

       FIND-PIVOT-AUG.
           MOVE WS-IDX-K TO WS-IDX-IP
           MOVE FUNCTION ABS(WS-AUG-CELL(WS-IDX-K, WS-IDX-K))
             TO WS-BEST
           PERFORM VARYING WS-IDX-FP FROM WS-IDX-K BY 1
               UNTIL WS-IDX-FP > WS-A-ROWS
               IF FUNCTION ABS(WS-AUG-CELL(WS-IDX-FP, WS-IDX-K))
                   > WS-BEST
                   MOVE FUNCTION ABS(
                       WS-AUG-CELL(WS-IDX-FP, WS-IDX-K)) TO WS-BEST
                   MOVE WS-IDX-FP TO WS-IDX-IP
               END-IF
           END-PERFORM
           .

       SWAP-ROWS-AUG.
           PERFORM VARYING WS-IDX-SW FROM 1 BY 1
               UNTIL WS-IDX-SW > 20
               MOVE WS-AUG-CELL(WS-IDX-K, WS-IDX-SW) TO WS-TMP-VAL
               MOVE WS-AUG-CELL(WS-IDX-IP, WS-IDX-SW)
                 TO WS-AUG-CELL(WS-IDX-K, WS-IDX-SW)
               MOVE WS-TMP-VAL TO WS-AUG-CELL(WS-IDX-IP, WS-IDX-SW)
           END-PERFORM
           .

       ELIM-OTHERS-AUG.
      *> Pivot row already normalized; copy it to WS-TMP-ROW first.
           PERFORM VARYING WS-IDX-GJ FROM 1 BY 1
               UNTIL WS-IDX-GJ > 20
               MOVE WS-AUG-CELL(WS-IDX-K, WS-IDX-GJ)
                 TO WS-TMP-CELL(WS-IDX-GJ)
           END-PERFORM
           PERFORM VARYING WS-IDX-GI FROM 1 BY 1
               UNTIL WS-IDX-GI > WS-A-ROWS
               IF WS-IDX-GI NOT = WS-IDX-K
                   MOVE WS-AUG-CELL(WS-IDX-GI, WS-IDX-K)
                     TO WS-FACTOR
                   IF WS-FACTOR NOT = 0
                       PERFORM VARYING WS-IDX-GJ FROM 1 BY 1
                           UNTIL WS-IDX-GJ > 20
                           COMPUTE WS-AUG-CELL(WS-IDX-GI, WS-IDX-GJ) =
                               WS-AUG-CELL(WS-IDX-GI, WS-IDX-GJ)
                               - WS-FACTOR * WS-TMP-CELL(WS-IDX-GJ)
                       END-PERFORM
                   END-IF
               END-IF
           END-PERFORM
           .

       FORMAT-NUMBER.
      *> Input WS-FMT-VAL, output WS-FMT-NUM (trimmed, '-' ASCII).
           IF WS-FMT-VAL = 0
               MOVE "0" TO WS-FMT-NUM
               EXIT PARAGRAPH
           END-IF
           MOVE WS-FMT-VAL TO WS-FMT-EDIT
           MOVE FUNCTION TRIM(WS-FMT-EDIT) TO WS-FMT-NUM
      *> Trim trailing zeros in the fraction, then a dangling point.
           MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-FMT-NUM))
             TO WS-FMT-LEN
           PERFORM UNTIL WS-FMT-LEN = 0
               OR WS-FMT-NUM(WS-FMT-LEN:1) NOT = "0"
               MOVE SPACE TO WS-FMT-NUM(WS-FMT-LEN:1)
               SUBTRACT 1 FROM WS-FMT-LEN
           END-PERFORM
           IF WS-FMT-LEN > 0
               IF WS-FMT-NUM(WS-FMT-LEN:1) = "."
                   MOVE SPACE TO WS-FMT-NUM(WS-FMT-LEN:1)
               END-IF
           END-IF
           .

       FORMAT-RESULT.
      *> Format WS-R into WS-FMT-OUT ("1,2;3,4").
           MOVE SPACES TO WS-FMT-OUT
           MOVE 1 TO WS-FMT-POS
           PERFORM VARYING WS-IDX-FI FROM 1 BY 1
               UNTIL WS-IDX-FI > WS-R-ROWS
               IF WS-IDX-FI > 1
                   MOVE ";" TO WS-FMT-OUT(WS-FMT-POS:1)
                   ADD 1 TO WS-FMT-POS
               END-IF
               PERFORM VARYING WS-IDX-FJ FROM 1 BY 1
                   UNTIL WS-IDX-FJ > WS-R-COLS
                   IF WS-IDX-FJ > 1
                       MOVE "," TO WS-FMT-OUT(WS-FMT-POS:1)
                       ADD 1 TO WS-FMT-POS
                   END-IF
                   MOVE WS-R-CELL(WS-IDX-FI, WS-IDX-FJ)
                     TO WS-FMT-VAL
                   PERFORM FORMAT-NUMBER
                   MOVE FUNCTION TRIM(WS-FMT-NUM) TO WS-FMT-TMP
                   PERFORM VARYING WS-IDX-FK FROM 1 BY 1
                       UNTIL WS-IDX-FK >
                           FUNCTION LENGTH(FUNCTION TRIM(WS-FMT-TMP))
                       MOVE WS-FMT-TMP(WS-IDX-FK:1)
                         TO WS-FMT-OUT(WS-FMT-POS:1)
                       ADD 1 TO WS-FMT-POS
                   END-PERFORM
               END-PERFORM
           END-PERFORM
           .
