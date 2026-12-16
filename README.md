\# Mainframe CI Pipeline (Zowe + Python)



Automates the build and test cycle for a COBOL batch banking program on IBM z/OS.



\## What it does

1\. Uploads COBOL source and copybooks to z/OS datasets (Zowe CLI)

2\. Submits the compile job and checks the return code

3\. Submits the run job only if the compile passes

4\. Saves the spool output and parses account balances and totals

5\. Writes accounts.csv, result.json and an HTML dashboard (PASS/FAIL)



\## Tech

COBOL (Enterprise COBOL 6.5), VSAM KSDS, JCL, DFSORT, Python, Zowe CLI, z/OSMF, pytest, GitHub Actions



\## Run it

&#x20;   pip install -r requirements.txt

&#x20;   python pipeline.py

&#x20;   python pipeline.py src/BAD\_example.cbl

&#x20;   python -m pytest -v



Requires a Zowe CLI profile connected to a z/OSMF system.



\## Results

\- Good source: compile CC 0000, run CC 0000, 3 accounts, total balance 10,400

\- Broken source: compile CC 0012, pipeline stops and reports FAIL



\## Notes

GitHub Actions runs only the offline pytest suite. The mainframe run needs

credentials and network access to z/OSMF, so it is done locally.

