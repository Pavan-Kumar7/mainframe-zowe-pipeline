import subprocess
import json
import sys
import re
import csv
import os
from datetime import datetime

HLQ = "Z70403"
SRC_PDS = HLQ + ".BANK.CBL"
CPY_PDS = HLQ + ".BANK.COPYLIB"
OUT_DIR = "out"

SOURCE = sys.argv[1] if len(sys.argv) > 1 else "src/BANK5.cbl"

UPLOADS = [
    (SOURCE, SRC_PDS + "(BANK5)"),
    ("src/ACCTREC.cpy", CPY_PDS + "(ACCTREC)"),
    ("src/TRANREC.cpy", CPY_PDS + "(TRANREC)"),
]


def zowe_json(args):
    """Run zowe with JSON output. Returns (ok, parsed_json)."""
    r = subprocess.run(["zowe"] + args + ["--rfj"],
                       capture_output=True, text=True, shell=True)
    try:
        out = json.loads(r.stdout)
    except Exception:
        return False, {"error": r.stdout + r.stderr}
    return out.get("success", False), out


def zowe_text(args):
    """Run zowe and return plain text output."""
    r = subprocess.run(["zowe"] + args,
                       capture_output=True, text=True, shell=True)
    return r.stdout


def upload_all():
    for local, target in UPLOADS:
        ok, _ = zowe_json(["files", "upload", "file-to-data-set",
                           local, target])
        print(("OK   " if ok else "FAIL ") + local + " -> " + target)
        if not ok:
            return False
    return True


def submit_job(member):
    """Submit a JCL member and wait. Returns (jobid, retcode)."""
    ok, out = zowe_json(["jobs", "submit", "data-set",
                         HLQ + ".JCL(" + member + ")", "--wfo"])
    if not ok:
        return None, "SUBMIT-ERROR"
    data = out.get("data", {})
    return data.get("jobid"), data.get("retcode")


def save_spool(jobid, name):
    text = zowe_text(["jobs", "view", "all-spool-content", jobid])
    path = os.path.join(OUT_DIR, name)
    with open(path, "w", encoding="utf-8", errors="replace") as f:
        f.write(text)
    return text


def parse_run_output(text):
    """Pull transactions, statement rows and totals from the run spool."""
    tx = []
    for m in re.finditer(r"^\s*(\d{4}) (OK|OPENED|CLOSED)\b.*?(\d{7})?\s*$",
                         text, re.M):
        tx.append({"account": m.group(1), "event": m.group(2),
                   "balance": m.group(3) or ""})
    accounts = []
    for m in re.finditer(r"^(\d{4})\s+(ACTIVE|CLOSED)\s+([\d,]+)\s*$",
                         text, re.M):
        accounts.append({"account": m.group(1), "status": m.group(2),
                         "balance": int(m.group(3).replace(",", ""))})
    totals = {}
    for label, key in [("ACCOUNTS LISTED", "accounts_listed"),
                       ("TOTAL DEPOSITS", "total_deposits"),
                       ("TOTAL WITHDRAWALS", "total_withdrawals"),
                       ("TOTAL BALANCE", "total_balance")]:
        m = re.search(label + r"\s+([\d,]+)", text)
        if m:
            totals[key] = int(m.group(1).replace(",", ""))
    m = re.search(r"TOTAL REJECTED:\s+(\d+)", text)
    totals["rejected"] = int(m.group(1)) if m else None
    return tx, accounts, totals


def write_reports(result):
    with open(os.path.join(OUT_DIR, "accounts.csv"), "w",
              newline="") as f:
        w = csv.DictWriter(f, fieldnames=["account", "status", "balance"])
        w.writeheader()
        w.writerows(result["accounts"])
    with open(os.path.join(OUT_DIR, "result.json"), "w") as f:
        json.dump(result, f, indent=2)

    rows = "".join(
        "<tr><td>{account}</td><td>{status}</td><td>{balance:,}</td></tr>"
        .format(**a) for a in result["accounts"])
    color = "green" if result["result"] == "PASS" else "red"
    html = (
        "<html><body style='font-family:Arial'>"
        "<h2>Mainframe pipeline: <span style='color:" + color + "'>"
        + result["result"] + "</span></h2>"
        "<p>Run time: " + result["time"] + "</p>"
        "<p>Compile: " + str(result["compile_rc"]) + " | Run: "
        + str(result["run_rc"]) + " | Rejected: "
        + str(result["totals"].get("rejected")) + "</p>"
        "<table border='1' cellpadding='6'><tr><th>Account</th>"
        "<th>Status</th><th>Balance</th></tr>" + rows + "</table>"
        "<p>Total balance: "
        + str(result["totals"].get("total_balance")) + "</p>"
        "</body></html>")
    with open(os.path.join(OUT_DIR, "dashboard.html"), "w") as f:
        f.write(html)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    result = {"result": "FAIL", "time": datetime.now().isoformat(
        timespec="seconds"), "source": SOURCE, "compile_rc": None,
        "run_rc": None, "transactions": [], "accounts": [], "totals": {}}

    if not upload_all():
        result["reason"] = "upload failed"
        write_reports(result)
        print("RESULT: FAIL (upload)")
        return 1

    jobid, rc = submit_job("BANKCMP")
    result["compile_rc"] = rc
    print("COMPILE", jobid, rc)
    if jobid:
        save_spool(jobid, "compile_" + jobid + ".txt")
    if rc not in ("CC 0000", "CC 0004"):
        result["reason"] = "compile failed"
        write_reports(result)
        print("RESULT: FAIL (compile " + str(rc) + ")")
        return 1

    jobid, rc = submit_job("BANKRUN")
    result["run_rc"] = rc
    print("RUN    ", jobid, rc)
    if not jobid:
        result["reason"] = "run submit failed"
        write_reports(result)
        print("RESULT: FAIL (run submit)")
        return 1
    text = save_spool(jobid, "run_" + jobid + ".txt")
    tx, accounts, totals = parse_run_output(text)
    result["transactions"] = tx
    result["accounts"] = accounts
    result["totals"] = totals

    if rc != "CC 0000" or not accounts:
        result["reason"] = "run failed or no statement found"
        write_reports(result)
        print("RESULT: FAIL (run " + str(rc) + ")")
        return 1

    result["result"] = "PASS"
    write_reports(result)
    print("ACCOUNTS:", len(accounts), "TOTALS:", totals)
    print("RESULT: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())