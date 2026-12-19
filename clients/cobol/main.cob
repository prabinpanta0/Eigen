      *> main.cob -- Eigen COBOL CLI.
      *>   cobc -x -free -I clients/cobol main.cob -o eigen
      *>   ./eigen det "1,2;3,4"
      *>   ./eigen mul "1,2;3,4" "5,6;7,8"
      *>   ./eigen scale 2.5 "1,-2;0,4"
      *> Errors to stderr exit 1; usage exit 2.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. EIGEN-CLI.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       COPY "math-data.cpy".
       01  WS-CMDLINE                  PIC X(1024).
       01  WS-OP                       PIC X(32).
       01  WS-ARG1                     PIC X(512).
       01  WS-ARG2                     PIC X(512).
       01  WS-REST                     PIC X(1024).
       01  WS-HAS-ARG2                 PIC 9(4) COMP.
       01  WS-REST2                    PIC X(1024).
       01  WS-SPLIT-POS                PIC 9(4) COMP.
       01  WS-DONE-FLAG                PIC 9(4) COMP.
       01  WS-CUR-WORD                 PIC X(512).
       01  WS-CUR-LEN                  PIC 9(4) COMP.
       01  WS-ECHO-STR                 PIC X(2048).
       PROCEDURE DIVISION.
       MAIN-PARA.
           ACCEPT WS-CMDLINE FROM COMMAND-LINE
           PERFORM SPLIT-CMDLINE
           EVALUATE FUNCTION TRIM(WS-OP)
               WHEN "scale"
                   IF WS-ARG1 = SPACES OR WS-ARG2 = SPACES
                       PERFORM SHOW-USAGE
                       STOP RUN RETURNING 2
                   END-IF
                   MOVE FUNCTION TRIM(WS-ARG1) TO WS-NUM-TOK
                   PERFORM PARSE-NUMBER
                   IF WS-STATUS NOT = 0
                       DISPLAY "error: bad scalar"
                           UPON SYSERR
                       STOP RUN RETURNING 2
                   END-IF
                   MOVE WS-NUM-VAL TO WS-SCALAR
                   MOVE FUNCTION TRIM(WS-ARG2) TO WS-PARSE-STR
                   MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-PARSE-STR))
                     TO WS-PARSE-LEN
                   MOVE 1 TO WS-TARGET
                   PERFORM PARSE-LITERAL
                   PERFORM OP-SCALE
                   PERFORM FINISH-OR-FAIL
               WHEN "det"
                   PERFORM REQUIRE-ONE-ARG
                   MOVE FUNCTION TRIM(WS-ARG1) TO WS-PARSE-STR
                   MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-PARSE-STR))
                     TO WS-PARSE-LEN
                   MOVE 1 TO WS-TARGET
                   PERFORM PARSE-LITERAL
                   PERFORM OP-DET
                   IF WS-STATUS NOT = 0
                       PERFORM SHOW-ERROR
                       STOP RUN RETURNING 1
                   END-IF
                   MOVE WS-DETVAL TO WS-FMT-VAL
                   PERFORM FORMAT-NUMBER
                   DISPLAY FUNCTION TRIM(WS-FMT-NUM)
               WHEN "transpose"
                   PERFORM REQUIRE-ONE-ARG
                   MOVE FUNCTION TRIM(WS-ARG1) TO WS-PARSE-STR
                   MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-PARSE-STR))
                     TO WS-PARSE-LEN
                   MOVE 1 TO WS-TARGET
                   PERFORM PARSE-LITERAL
                   PERFORM OP-TRANSPOSE
                   PERFORM FINISH-OR-FAIL
               WHEN "inverse"
                   PERFORM REQUIRE-ONE-ARG
                   MOVE FUNCTION TRIM(WS-ARG1) TO WS-PARSE-STR
                   MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-PARSE-STR))
                     TO WS-PARSE-LEN
                   MOVE 1 TO WS-TARGET
                   PERFORM PARSE-LITERAL
                   PERFORM OP-INVERSE
                   PERFORM FINISH-OR-FAIL
               WHEN "add"
                   PERFORM PARSE-TWO
                   PERFORM OP-ADD
                   PERFORM FINISH-OR-FAIL
               WHEN "sub"
                   PERFORM PARSE-TWO
                   PERFORM OP-SUB
                   PERFORM FINISH-OR-FAIL
               WHEN "mul"
                   PERFORM PARSE-TWO
                   PERFORM OP-MUL
                   PERFORM FINISH-OR-FAIL
               WHEN OTHER
                   DISPLAY "error: unknown op" UPON SYSERR
                   PERFORM SHOW-USAGE
                   STOP RUN RETURNING 2
           END-EVALUATE
           STOP RUN RETURNING 0.

       SPLIT-CMDLINE.
      *> Manual space scan: WS-CMDLINE is trimmed into WS-REST,
      *> op = up to first space, then WS-ARG1 / WS-ARG2 likewise.
           MOVE SPACES TO WS-OP WS-ARG1 WS-ARG2 WS-REST
           MOVE 0 TO WS-HAS-ARG2
           MOVE FUNCTION TRIM(WS-CMDLINE) TO WS-REST
           PERFORM TAKE-TOKEN
           MOVE WS-CUR-WORD TO WS-OP
           PERFORM ADVANCE-REST
           PERFORM TAKE-TOKEN
           MOVE WS-CUR-WORD TO WS-ARG1
           PERFORM ADVANCE-REST
           PERFORM TAKE-TOKEN
           MOVE WS-CUR-WORD TO WS-ARG2
           IF FUNCTION TRIM(WS-ARG2) NOT = SPACES
               MOVE 1 TO WS-HAS-ARG2
           END-IF
           .

       ADVANCE-REST.
           MOVE SPACES TO WS-REST2
           IF WS-SPLIT-POS <= 1024
               MOVE WS-REST(WS-SPLIT-POS:) TO WS-REST2
           END-IF
           MOVE WS-REST2 TO WS-REST
           .

       TAKE-TOKEN.
      *> WS-CUR-WORD = first space-delimited token of WS-REST;
      *> WS-SPLIT-POS = index just past the following space
      *> (1025 when the token ran to the end of the buffer).
           MOVE SPACES TO WS-CUR-WORD
           MOVE 1 TO WS-CUR-LEN
           MOVE 1 TO WS-SPLIT-POS
           MOVE 0 TO WS-DONE-FLAG
           PERFORM VARYING WS-IDX-I FROM 1 BY 1
               UNTIL WS-IDX-I > 1024 OR WS-DONE-FLAG = 1
               IF WS-REST(WS-IDX-I:1) = SPACE
                   MOVE 1 TO WS-DONE-FLAG
                   COMPUTE WS-SPLIT-POS = WS-IDX-I + 1
               ELSE
                   IF WS-CUR-LEN <= 512
                       MOVE WS-REST(WS-IDX-I:1)
                         TO WS-CUR-WORD(WS-CUR-LEN:1)
                       ADD 1 TO WS-CUR-LEN
                   END-IF
               END-IF
           END-PERFORM
           IF WS-DONE-FLAG = 0
               MOVE 1025 TO WS-SPLIT-POS
           END-IF
           .

       REQUIRE-ONE-ARG.
           IF FUNCTION TRIM(WS-ARG1) = SPACES OR WS-HAS-ARG2 = 1
               PERFORM SHOW-USAGE
               STOP RUN RETURNING 2
           END-IF
           .

       PARSE-TWO.
           IF FUNCTION TRIM(WS-ARG1) = SPACES
               OR FUNCTION TRIM(WS-ARG2) = SPACES
               PERFORM SHOW-USAGE
               STOP RUN RETURNING 2
           END-IF
           MOVE FUNCTION TRIM(WS-ARG1) TO WS-PARSE-STR
           MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-PARSE-STR))
             TO WS-PARSE-LEN
           MOVE 1 TO WS-TARGET
           PERFORM PARSE-LITERAL
           IF WS-STATUS NOT = 0
               PERFORM SHOW-ERROR
               STOP RUN RETURNING 1
           END-IF
           MOVE FUNCTION TRIM(WS-ARG2) TO WS-PARSE-STR
           MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-PARSE-STR))
             TO WS-PARSE-LEN
           MOVE 2 TO WS-TARGET
           PERFORM PARSE-LITERAL
           IF WS-STATUS NOT = 0
               PERFORM SHOW-ERROR
               STOP RUN RETURNING 1
           END-IF
           .

       FINISH-OR-FAIL.
           IF WS-STATUS NOT = 0
               PERFORM SHOW-ERROR
               STOP RUN RETURNING 1
           END-IF
           PERFORM FORMAT-RESULT
           DISPLAY FUNCTION TRIM(WS-FMT-OUT)
           .

       SHOW-ERROR.
           EVALUATE WS-STATUS
               WHEN 1
                   DISPLAY "error: dimension mismatch"
                       UPON SYSERR
               WHEN 3
                   DISPLAY "error: SINGULAR MATRIX. PLEASE CONTACT"
                       " YOUR MAINFRAME ADMINISTRATOR" UPON SYSERR
               WHEN OTHER
                   DISPLAY "error: invalid argument" UPON SYSERR
           END-EVALUATE
           .

       SHOW-USAGE.
           DISPLAY "usage: eigen <add|sub|mul|transpose|det|inverse> <a> [b]"
               UPON SYSERR
           DISPLAY "       eigen scale <scalar> <a>" UPON SYSERR
           DISPLAY "matrices look like 1,2;3,4" UPON SYSERR
           .

       COPY "math-proc.cpy".
