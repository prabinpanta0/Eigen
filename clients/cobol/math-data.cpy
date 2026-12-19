      *> math-data.cpy -- shared working-storage for the Eigen COBOL
      *> clients. COPY this in WORKING-STORAGE SECTION.
      *> Matrices are fixed 10x10 tables (the vectors use at most 3x3;
      *> larger CLI inputs are rejected as bad_arg -- banking-era
      *> charm, documented limitation).
           01  WS-MAX-DIM               PIC 9(4) COMP VALUE 10.
           01  WS-A-TABLE.
               05  WS-A-ROW OCCURS 10 TIMES.
                   10  WS-A-CELL OCCURS 10 TIMES
                       COMP-2.
           01  WS-B-TABLE.
               05  WS-B-ROW OCCURS 10 TIMES.
                   10  WS-B-CELL OCCURS 10 TIMES
                       COMP-2.
           01  WS-E-TABLE.
               05  WS-E-ROW OCCURS 10 TIMES.
                   10  WS-E-CELL OCCURS 10 TIMES
                       COMP-2.
           01  WS-R-TABLE.
               05  WS-R-ROW OCCURS 10 TIMES.
                   10  WS-R-CELL OCCURS 10 TIMES
                       COMP-2.
           01  WS-A-ROWS                 PIC 9(4) COMP.
           01  WS-A-COLS                 PIC 9(4) COMP.
           01  WS-B-ROWS                 PIC 9(4) COMP.
           01  WS-B-COLS                 PIC 9(4) COMP.
           01  WS-E-ROWS                 PIC 9(4) COMP.
           01  WS-E-COLS                 PIC 9(4) COMP.
           01  WS-AUG-TABLE.
               05  WS-AUG-ROW OCCURS 10 TIMES.
                   10  WS-AUG-CELL OCCURS 20 TIMES
                       COMP-2.
           01  WS-R-ROWS                 PIC 9(4) COMP.
           01  WS-R-COLS                 PIC 9(4) COMP.
           01  WS-STATUS                 PIC 9(4) COMP VALUE 0.
           01  WS-DETVAL                 COMP-2.
           01  WS-SCALAR                 COMP-2.
           01  WS-EPS                    COMP-2.
           01  WS-MAXABS                 COMP-2.
           01  WS-PARSE-STR              PIC X(512).
           01  WS-PARSE-LEN              PIC 9(4) COMP.
           01  WS-TARGET                 PIC 9(4) COMP.
      *> TARGET: 1 = WS-A, 2 = WS-B, 3 = WS-E
           01  WS-FMT-STR                PIC X(1024).
           01  WS-FMT-OUT                PIC X(2048).
           01  WS-FMT-NUM                PIC X(64).
           01  WS-FMT-EDIT               PIC ------------------------------9.999999999999999999.
           01  WS-IDX-I                  PIC 9(4) COMP.
           01  WS-IDX-J                  PIC 9(4) COMP.
           01  WS-IDX-K                  PIC 9(4) COMP.
           01  WS-IDX-IP                 PIC 9(4) COMP.
           01  WS-PIVVAL                 COMP-2.
           01  WS-BEST                   COMP-2.
           01  WS-FACTOR                 COMP-2.
           01  WS-TMP-VAL                COMP-2.
           01  WS-TMP-ROW.
               05  WS-TMP-CELL OCCURS 20 TIMES
                       COMP-2.
           01  WS-NUM-TOK                PIC X(64).
           01  WS-NUM-VAL                COMP-2.
           01  WS-NUM-EXP                PIC S9(9) COMP.
           01  WS-NUM-POS                PIC 9(4) COMP.
           01  WS-NUM-MANT               PIC X(32).
           01  WS-NUM-EXPS               PIC X(16).
           01  WS-P-ROW                  PIC 9(4) COMP.
           01  WS-P-COL                  PIC 9(4) COMP.
           01  WS-P-COLS0                PIC 9(4) COMP.
           01  WS-P-POS                  PIC 9(4) COMP.
           01  WS-CELL-BUF               PIC X(64).
           01  WS-CELL-LEN               PIC 9(4) COMP.
           01  WS-SING-FLAG              PIC 9(4) COMP.
           01  WS-FMT-VAL                COMP-2.
           01  WS-FMT-LEN                PIC 9(4) COMP.
           01  WS-FMT-POS                PIC 9(4) COMP.
           01  WS-FMT-TMP                PIC X(64).
           01  WS-IDX-N                  PIC 9(4) COMP.
           01  WS-IDX-FP                 PIC 9(4) COMP.
           01  WS-IDX-SW                 PIC 9(4) COMP.
           01  WS-IDX-EI                 PIC 9(4) COMP.
           01  WS-IDX-EJ                 PIC 9(4) COMP.
           01  WS-IDX-GI                 PIC 9(4) COMP.
           01  WS-IDX-GJ                 PIC 9(4) COMP.
           01  WS-IDX-FI                 PIC 9(4) COMP.
           01  WS-IDX-FJ                 PIC 9(4) COMP.
           01  WS-IDX-FK                 PIC 9(4) COMP.
