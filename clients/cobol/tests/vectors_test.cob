      *> vectors_test.cob -- runs the shared vectors in
      *> tests/vectors.txt in-process.
      *>   cobc -x -free -I clients/cobol tests/vectors_test.cob -o vec-test
      *>   ./vec-test tests/vectors.txt
      *> Prints ok/FAIL per case + SUMMARY; exits 1 on any failure.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. VECTORS-TEST.
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT VEC-FILE ASSIGN TO WS-PATH
               ORGANIZATION IS LINE SEQUENTIAL.
       DATA DIVISION.
       FILE SECTION.
       FD  VEC-FILE.
       01  VEC-REC                     PIC X(1024).
       WORKING-STORAGE SECTION.
       COPY "math-data.cpy".
       01  WS-PATH                     PIC X(256).
       01  WS-CMDLINE                  PIC X(512).
       01  WS-LINE                     PIC X(1024).
       01  WS-TOKENS.
           05  WS-TOK OCCURS 4096 TIMES PIC X(64).
       01  WS-NTOK                     PIC 9(4) COMP VALUE 0.
       01  WS-POS                      PIC 9(4) COMP VALUE 1.
       01  WS-CUR-WORD                 PIC X(64).
       01  WS-CUR-LEN                  PIC 9(4) COMP.
       01  WS-TOTAL                    PIC 9(4) COMP VALUE 0.
       01  WS-FAILS                    PIC 9(4) COMP VALUE 0.
       01  WS-CASE-NAME                PIC X(64).
       01  WS-CASE-OP                  PIC X(32).
       01  WS-CASE-STATUS              PIC X(32).
       01  WS-TOL                      COMP-2.
       01  WS-SCALAR-V                 COMP-2.
       01  WS-EXPECTED-ERR             PIC 9(4) COMP.
       01  WS-OK-FLAG                  PIC 9(4) COMP.
       01  WS-MAXDIFF                  COMP-2.
       01  WS-DIFF                     COMP-2.
       01  WS-EOF-FLAG                 PIC 9(4) COMP VALUE 0.
       01  WS-TRIMMED-LEN              PIC 9(4) COMP.
       01  WS-OUT-LINE                 PIC X(256).
       01  WS-SUMMARY-STR              PIC X(128).
       01  WS-SUM-TOTAL                PIC ZZ9.
       01  WS-SUM-PASS                 PIC ZZ9.
       01  WS-SUM-FAIL                 PIC ZZ9.
       PROCEDURE DIVISION.
       MAIN-PARA.
           ACCEPT WS-CMDLINE FROM COMMAND-LINE
           MOVE FUNCTION TRIM(WS-CMDLINE) TO WS-PATH
           IF WS-PATH = SPACES
               MOVE "tests/vectors.txt" TO WS-PATH
           END-IF
           OPEN INPUT VEC-FILE
           PERFORM UNTIL WS-EOF-FLAG = 1
               READ VEC-FILE INTO WS-LINE
                   AT END MOVE 1 TO WS-EOF-FLAG
                   NOT AT END PERFORM TOKENIZE-LINE
               END-READ
           END-PERFORM
           CLOSE VEC-FILE
           MOVE 1 TO WS-POS
           PERFORM UNTIL WS-POS > WS-NTOK
               PERFORM RUN-ONE-CASE
           END-PERFORM
           MOVE WS-TOTAL TO WS-SUM-TOTAL
           COMPUTE WS-SUM-PASS = WS-TOTAL - WS-FAILS
           MOVE WS-FAILS TO WS-SUM-FAIL
           STRING "SUMMARY total=" DELIMITED BY SIZE
               FUNCTION TRIM(WS-SUM-TOTAL) DELIMITED BY SIZE
               " pass=" DELIMITED BY SIZE
               FUNCTION TRIM(WS-SUM-PASS) DELIMITED BY SIZE
               " fail=" DELIMITED BY SIZE
               FUNCTION TRIM(WS-SUM-FAIL) DELIMITED BY SIZE
               INTO WS-SUMMARY-STR
           END-STRING
           DISPLAY FUNCTION TRIM(WS-SUMMARY-STR)
           IF WS-FAILS > 0
               STOP RUN RETURNING 1
           END-IF
           STOP RUN RETURNING 0.

       TOKENIZE-LINE.
      *> Skip empty lines and #-comment lines; split the rest on
      *> spaces/tabs into WS-TOKENS.
           IF FUNCTION TRIM(WS-LINE) = ""
               EXIT PARAGRAPH
           END-IF
           IF WS-LINE(1:1) = "#"
               EXIT PARAGRAPH
           END-IF
           MOVE SPACES TO WS-CUR-WORD
           MOVE 1 TO WS-CUR-LEN
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > 1024
                   OR WS-IDX-I > FUNCTION LENGTH(WS-LINE)
               EVALUATE WS-LINE(WS-IDX-I:1)
                   WHEN SPACE
                       PERFORM FLUSH-TOKEN
                   WHEN X"09"
                       PERFORM FLUSH-TOKEN
                   WHEN OTHER
                       IF WS-CUR-LEN <= 64
                           MOVE WS-LINE(WS-IDX-I:1)
                             TO WS-CUR-WORD(WS-CUR-LEN:1)
                           ADD 1 TO WS-CUR-LEN
                       END-IF
               END-EVALUATE
           END-PERFORM
           PERFORM FLUSH-TOKEN
           .

       FLUSH-TOKEN.
           IF WS-CUR-LEN > 1
               IF WS-NTOK < 4096
                   ADD 1 TO WS-NTOK
                   MOVE FUNCTION TRIM(WS-CUR-WORD)
                     TO WS-TOK(WS-NTOK)
               END-IF
           END-IF
           MOVE SPACES TO WS-CUR-WORD
           MOVE 1 TO WS-CUR-LEN
           .

       NEXT-TOK.
      *> WS-CUR-WORD <= WS-TOK(WS-POS); advance WS-POS.
           MOVE WS-TOK(WS-POS) TO WS-CUR-WORD
           ADD 1 TO WS-POS
           .

       PEEK-HAS-EQ.
      *> WS-OK-FLAG = 1 iff peeked token contains "=".
           MOVE 0 TO WS-OK-FLAG
           MOVE SPACES TO WS-CUR-WORD
           MOVE WS-TOK(WS-POS) TO WS-CUR-WORD
           PERFORM VARYING WS-IDX-J FROM 1 BY 1
               UNTIL WS-IDX-J > 64
               IF WS-CUR-WORD(WS-IDX-J:1) = "="
                   MOVE 1 TO WS-OK-FLAG
               END-IF
           END-PERFORM
           .

       READ-MAT-TOK.
      *> Read rows/cols hten values from tokens into WS-TARGET table.
           PERFORM NEXT-TOK
           MOVE FUNCTION TRIM(WS-CUR-WORD) TO WS-NUM-TOK
           PERFORM PARSE-NUMBER
           COMPUTE WS-P-ROW = WS-NUM-VAL
           PERFORM NEXT-TOK
           MOVE FUNCTION TRIM(WS-CUR-WORD) TO WS-NUM-TOK
           PERFORM PARSE-NUMBER
           COMPUTE WS-P-COLS0 = WS-NUM-VAL
           PERFORM ASSIGN-DIMS-HEAD
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-P-ROW
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-P-COLS0
                   PERFORM NEXT-TOK
                   MOVE FUNCTION TRIM(WS-CUR-WORD) TO WS-NUM-TOK
                   PERFORM PARSE-NUMBER
                   EVALUATE WS-TARGET
                       WHEN 1
                           MOVE WS-NUM-VAL
                             TO WS-A-CELL(WS-IDX-I, WS-IDX-J)
                       WHEN 2
                           MOVE WS-NUM-VAL
                             TO WS-B-CELL(WS-IDX-I, WS-IDX-J)
                       WHEN OTHER
                           MOVE WS-NUM-VAL
                             TO WS-E-CELL(WS-IDX-I, WS-IDX-J)
                   END-EVALUATE
               END-PERFORM
           END-PERFORM
           .

       ASSIGN-DIMS-HEAD.
           EVALUATE WS-TARGET
               WHEN 1
                   MOVE WS-P-ROW TO WS-A-ROWS
                   MOVE WS-P-COLS0 TO WS-A-COLS
               WHEN 2
                   MOVE WS-P-ROW TO WS-B-ROWS
                   MOVE WS-P-COLS0 TO WS-B-COLS
               WHEN OTHER
                   MOVE WS-P-ROW TO WS-E-ROWS
                   MOVE WS-P-COLS0 TO WS-E-COLS
           END-EVALUATE
           .

       RUN-ONE-CASE.
           PERFORM NEXT-TOK
           PERFORM NEXT-TOK
           MOVE WS-CUR-WORD TO WS-CASE-NAME
           PERFORM NEXT-TOK
           MOVE WS-CUR-WORD TO WS-CASE-OP
           PERFORM NEXT-TOK
           MOVE WS-CUR-WORD TO WS-CASE-STATUS
           MOVE 1.0E-9 TO WS-TOL
           MOVE 0.0 TO WS-SCALAR-V
           PERFORM PEEK-HAS-EQ
           PERFORM UNTIL WS-OK-FLAG = 0
               PERFORM NEXT-TOK
               PERFORM PARSE-OPT-TOK
               PERFORM PEEK-HAS-EQ
           END-PERFORM
           PERFORM NEXT-TOK
           MOVE 1 TO WS-TARGET
           PERFORM READ-MAT-TOK
           IF FUNCTION TRIM(WS-CASE-OP) = "add"
               OR FUNCTION TRIM(WS-CASE-OP) = "sub"
               OR FUNCTION TRIM(WS-CASE-OP) = "mul"
               PERFORM NEXT-TOK
               MOVE 2 TO WS-TARGET
               PERFORM READ-MAT-TOK
           END-IF
           IF FUNCTION TRIM(WS-CASE-STATUS) = "ok"
               PERFORM NEXT-TOK
               MOVE 3 TO WS-TARGET
               PERFORM READ-MAT-TOK
           END-IF
           PERFORM NEXT-TOK
           ADD 1 TO WS-TOTAL
           MOVE WS-SCALAR-V TO WS-SCALAR
           EVALUATE FUNCTION TRIM(WS-CASE-OP)
               WHEN "add" PERFORM OP-ADD
               WHEN "sub" PERFORM OP-SUB
               WHEN "mul" PERFORM OP-MUL
               WHEN "scale" PERFORM OP-SCALE
               WHEN "transpose" PERFORM OP-TRANSPOSE
               WHEN "det" PERFORM OP-DET
               WHEN "inverse" PERFORM OP-INVERSE
               WHEN OTHER MOVE 2 TO WS-STATUS
           END-EVALUATE
           MOVE 0 TO WS-OK-FLAG
           IF FUNCTION TRIM(WS-CASE-STATUS) = "error"
               IF WS-STATUS NOT = 0
                   MOVE 1 TO WS-OK-FLAG
               END-IF
           ELSE
               IF WS-STATUS = 0
                   PERFORM COMPARE-RESULT
               END-IF
           END-IF
           IF WS-OK-FLAG = 1
               MOVE SPACES TO WS-OUT-LINE
               STRING "ok " DELIMITED BY SIZE
                   FUNCTION TRIM(WS-CASE-NAME) DELIMITED BY SIZE
                   INTO WS-OUT-LINE
               END-STRING
           ELSE
               MOVE SPACES TO WS-OUT-LINE
               STRING "FAIL " DELIMITED BY SIZE
                   FUNCTION TRIM(WS-CASE-NAME) DELIMITED BY SIZE
                   INTO WS-OUT-LINE
               END-STRING
               ADD 1 TO WS-FAILS
           END-IF
           DISPLAY FUNCTION TRIM(WS-OUT-LINE)
           .

       PARSE-OPT-TOK.
      *> WS-CUR-WORD is like "tol=1e-9" or "scalar=2.5".
           MOVE 0 TO WS-P-COLS0
           PERFORM VARYING WS-IDX-J FROM 1 BY 1
               UNTIL WS-IDX-J > 64
               IF WS-CUR-WORD(WS-IDX-J:1) = "="
                   MOVE WS-IDX-J TO WS-P-COLS0
               END-IF
           END-PERFORM
           IF WS-P-COLS0 > 1
               MOVE WS-CUR-WORD(WS-P-COLS0 + 1:)
                 TO WS-NUM-TOK
               PERFORM PARSE-NUMBER
               IF WS-CUR-WORD(1:WS-P-COLS0 - 1) = "tol"
                   MOVE WS-NUM-VAL TO WS-TOL
               END-IF
               IF WS-CUR-WORD(1:WS-P-COLS0 - 1) = "scalar"
                   MOVE WS-NUM-VAL TO WS-SCALAR-V
               END-IF
           END-IF
           .

       COMPARE-RESULT.
           MOVE 0 TO WS-OK-FLAG
           IF FUNCTION TRIM(WS-CASE-OP) = "det"
               COMPUTE WS-DIFF = FUNCTION ABS(WS-DETVAL
                   - WS-E-CELL(1, 1))
               IF WS-DIFF = WS-DIFF AND WS-DIFF <= WS-TOL
                   MOVE 1 TO WS-OK-FLAG
               END-IF
               EXIT PARAGRAPH
           END-IF
           IF WS-R-ROWS NOT = WS-E-ROWS
               OR WS-R-COLS NOT = WS-E-COLS
               EXIT PARAGRAPH
           END-IF
           MOVE 0.0 TO WS-MAXDIFF
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > WS-R-ROWS
               PERFORM VARYING WS-IDX-J FROM 1 BY 1
                   UNTIL WS-IDX-J > WS-R-COLS
                   COMPUTE WS-DIFF =
                       FUNCTION ABS(WS-R-CELL(WS-IDX-I, WS-IDX-J)
                       - WS-E-CELL(WS-IDX-I, WS-IDX-J))
                   IF WS-DIFF NOT = WS-DIFF
                       MOVE 999.0 TO WS-MAXDIFF
                   ELSE
                       IF WS-DIFF > WS-MAXDIFF
                           MOVE WS-DIFF TO WS-MAXDIFF
                       END-IF
                   END-IF
               END-PERFORM
           END-PERFORM
           IF WS-MAXDIFF <= WS-TOL
               MOVE 1 TO WS-OK-FLAG
           END-IF
           .

       COPY "math-proc.cpy".
