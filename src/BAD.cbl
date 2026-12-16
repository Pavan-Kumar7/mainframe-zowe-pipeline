       IDENTIFICATION DIVISION.
       PROGRAM-ID. BANK5.
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT MASTER-FILE ASSIGN TO MASTER
               ORGANIZATION IS INDEXED
               ACCESS MODE IS DYNAMIC
               RECORD KEY IS ACC-NO.
           SELECT RAW-FILE ASSIGN TO RAWIN
               ORGANIZATION IS SEQUENTIAL.
           SELECT SORT-FILE ASSIGN TO SORTWK01.
           SELECT TRAN-FILE ASSIGN TO TRANIN
               ORGANIZATION IS SEQUENTIAL.
           SELECT REJECT-FILE ASSIGN TO REJECT
               ORGANIZATION IS SEQUENTIAL.
           SELECT STMT-FILE ASSIGN TO STMT
               ORGANIZATION IS SEQUENTIAL.
       DATA DIVISION.
       FILE SECTION.
       FD  MASTER-FILE.
           COPY ACCTREC.
       FD  RAW-FILE.
       01  RAW-REC          PIC X(12).
       SD  SORT-FILE.
       01  SORT-REC.
           05  SORT-ACC     PIC 9(4).
           05  FILLER       PIC X(8).
       FD  TRAN-FILE.
           COPY TRANREC.
       FD  REJECT-FILE.
       01  REJECT-LINE      PIC X(60).
       FD  STMT-FILE.
       01  STMT-LINE        PIC X(60).
       WORKING-STORAGE SECTION.
       01  WS-EOF           PIC X VALUE "N".
       01  WS-REASON        PIC X(30).
       01  WS-COUNT         PIC 9(3) VALUE 0.
       01  WS-COUNT-ED      PIC ZZ9.
       01  WS-DEP-TOTAL     PIC 9(9) VALUE 0.
       01  WS-WD-TOTAL      PIC 9(9) VALUE 0.
       01  WS-TOT-BAL       PIC 9(9) VALUE 0.
       01  WS-ACC-COUNT     PIC 9(3) VALUE 0.
       01  HDR-LINE         PIC X(30)
               VALUE "ACCT     STATUS        BALANCE".
       01  DET-LINE.
           05  DET-ACC      PIC 9(4).
           05  FILLER       PIC X(5) VALUE SPACES.
           05  DET-STATUS   PIC X(8).
           05  FILLER       PIC X(2) VALUE SPACES.
           05  DET-BAL      PIC ZZZ,ZZZ,ZZ9.
       01  SUM-LINE.
           05  SUM-LABEL    PIC X(20).
           05  SUM-VALUE    PIC ZZZ,ZZZ,ZZ9.
       PROCEDURE DIVISION.
       MAIN-PARA.
           SORT SORT-FILE
               ON ASCENDING KEY SORT-ACC
               WITH DUPLICATES IN ORDER
               USING RAW-FILE
               GIVING TRAN-FILE
           OPEN OUTPUT MASTER-FILE
           MOVE 1001 TO ACC-NO
           MOVE 5000 TO ACC-BAL
           MOVE "A" TO ACC-STATUS
           WRITE MASTER-REC
           MOVE 1002 TO ACC-NO
           MOVE 3000 TO ACC-BAL
           MOVE "A" TO ACC-STATUS
           WRITE MASTER-REC
           CLOSE MASTER-FILE
           OPEN I-O MASTER-FILE
           OPEN INPUT TRAN-FILE
           OPEN OUTPUT REJECT-FILE
           PERFORM UNTIL WS-EOF = "Y"
               READ TRAN-FILE
                   AT END MOVE "Y" TO WS-EOF
                   NOT AT END
                       IF TRAN-REC NOT = SPACES
                           PERFORM PROCESS-PARA
                       END-IF
               END-READ
           END-PERFORM
           MOVE WS-COUNT TO WS-COUNT-ED
           MOVE SPACES TO REJECT-LINE
           STRING "TOTAL REJECTED: " WS-COUNT-ED
               DELIMITED BY SIZE INTO REJECT-LINE
           WRITE REJECT-LINE
           CLOSE TRAN-FILE REJECT-FILE
           CLOSE MASTER-FILE
           PERFORM REPORT-PARA
           STOP RUNN FOO BAR.
       PROCESS-PARA.
           MOVE TRAN-ACC TO ACC-NO
           READ MASTER-FILE
               INVALID KEY
                   IF TRAN-TYPE = "O" AND TRAN-AMT NUMERIC
                       PERFORM OPEN-PARA
                   ELSE
                       MOVE "ACCOUNT NOT FOUND" TO WS-REASON
                       PERFORM REJECT-PARA
                   END-IF
               NOT INVALID KEY PERFORM UPDATE-PARA
           END-READ.
       OPEN-PARA.
           MOVE TRAN-ACC TO ACC-NO
           MOVE TRAN-AMT TO ACC-BAL
           MOVE "A" TO ACC-STATUS
           WRITE MASTER-REC
           DISPLAY TRAN-ACC " OPENED balance " ACC-BAL.
       UPDATE-PARA.
           EVALUATE TRUE
               WHEN TRAN-AMT NOT NUMERIC
                   MOVE "BAD AMOUNT" TO WS-REASON
                   PERFORM REJECT-PARA
               WHEN TRAN-TYPE = "O"
                   MOVE "ACCOUNT ALREADY EXISTS" TO WS-REASON
                   PERFORM REJECT-PARA
               WHEN ACC-STATUS = "C"
                   MOVE "ACCOUNT CLOSED" TO WS-REASON
                   PERFORM REJECT-PARA
               WHEN TRAN-TYPE = "D"
                   ADD TRAN-AMT TO ACC-BAL
                   ADD TRAN-AMT TO WS-DEP-TOTAL
                   REWRITE MASTER-REC
                   DISPLAY TRAN-ACC " OK balance " ACC-BAL
               WHEN TRAN-TYPE = "W" AND TRAN-AMT <= ACC-BAL
                   SUBTRACT TRAN-AMT FROM ACC-BAL
                   ADD TRAN-AMT TO WS-WD-TOTAL
                   REWRITE MASTER-REC
                   DISPLAY TRAN-ACC " OK balance " ACC-BAL
               WHEN TRAN-TYPE = "W"
                   MOVE "INSUFFICIENT BALANCE" TO WS-REASON
                   PERFORM REJECT-PARA
               WHEN TRAN-TYPE = "C" AND ACC-BAL = 0
                   MOVE "C" TO ACC-STATUS
                   REWRITE MASTER-REC
                   DISPLAY TRAN-ACC " CLOSED"
               WHEN TRAN-TYPE = "C"
                   MOVE "BALANCE NOT ZERO" TO WS-REASON
                   PERFORM REJECT-PARA
               WHEN OTHER
                   MOVE "INVALID TYPE" TO WS-REASON
                   PERFORM REJECT-PARA
           END-EVALUATE.
       REJECT-PARA.
           ADD 1 TO WS-COUNT
           MOVE SPACES TO REJECT-LINE
           STRING TRAN-REC " " WS-REASON
               DELIMITED BY SIZE INTO REJECT-LINE
           WRITE REJECT-LINE.
       REPORT-PARA.
           OPEN INPUT MASTER-FILE
           OPEN OUTPUT STMT-FILE
           WRITE STMT-LINE FROM HDR-LINE
           MOVE "N" TO WS-EOF
           PERFORM UNTIL WS-EOF = "Y"
               READ MASTER-FILE NEXT RECORD
                   AT END MOVE "Y" TO WS-EOF
                   NOT AT END PERFORM DETAIL-PARA
               END-READ
           END-PERFORM
           PERFORM SUMMARY-PARA
           CLOSE MASTER-FILE STMT-FILE.
       DETAIL-PARA.
           MOVE ACC-NO TO DET-ACC
           IF ACC-STATUS = "C"
               MOVE "CLOSED" TO DET-STATUS
           ELSE
               MOVE "ACTIVE" TO DET-STATUS
           END-IF
           MOVE ACC-BAL TO DET-BAL
           WRITE STMT-LINE FROM DET-LINE
           ADD 1 TO WS-ACC-COUNT
           ADD ACC-BAL TO WS-TOT-BAL.
       SUMMARY-PARA.
           MOVE SPACES TO STMT-LINE
           WRITE STMT-LINE
           MOVE "ACCOUNTS LISTED" TO SUM-LABEL
           MOVE WS-ACC-COUNT TO SUM-VALUE
           WRITE STMT-LINE FROM SUM-LINE
           MOVE "TOTAL DEPOSITS" TO SUM-LABEL
           MOVE WS-DEP-TOTAL TO SUM-VALUE
           WRITE STMT-LINE FROM SUM-LINE
           MOVE "TOTAL WITHDRAWALS" TO SUM-LABEL
           MOVE WS-WD-TOTAL TO SUM-VALUE
           WRITE STMT-LINE FROM SUM-LINE
           MOVE "TOTAL BALANCE" TO SUM-LABEL
           MOVE WS-TOT-BAL TO SUM-VALUE
           WRITE STMT-LINE FROM SUM-LINE.
