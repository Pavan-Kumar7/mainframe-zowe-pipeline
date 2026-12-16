import json
import pipeline

SAMPLE_RUN_OUTPUT = """
1001 OK balance 0005500
1002 OK balance 0002900
1003 OPENED balance 0002000
TOTAL REJECTED:   1
ACCT     STATUS        BALANCE
1001     ACTIVE          5,500
1002     ACTIVE          2,900
1003     ACTIVE          2,000

ACCOUNTS LISTED               3
TOTAL DEPOSITS              500
TOTAL WITHDRAWALS           100
TOTAL BALANCE            10,400
"""


def test_parse_accounts():
    tx, accounts, totals = pipeline.parse_run_output(SAMPLE_RUN_OUTPUT)
    assert len(accounts) == 3
    assert accounts[0] == {"account": "1001", "status": "ACTIVE",
                           "balance": 5500}


def test_parse_totals():
    tx, accounts, totals = pipeline.parse_run_output(SAMPLE_RUN_OUTPUT)
    assert totals["total_balance"] == 10400
    assert totals["total_deposits"] == 500
    assert totals["total_withdrawals"] == 100
    assert totals["rejected"] == 1


def fake_env(monkeypatch, tmp_path, upload_ok=True, compile_rc="CC 0000",
             run_rc="CC 0000", spool=SAMPLE_RUN_OUTPUT):
    monkeypatch.setattr(pipeline, "OUT_DIR", str(tmp_path))
    monkeypatch.setattr(pipeline, "upload_all", lambda: upload_ok)

    def fake_submit(member):
        if member == "BANKCMP":
            return "JOB1", compile_rc
        return "JOB2", run_rc

    monkeypatch.setattr(pipeline, "submit_job", fake_submit)
    monkeypatch.setattr(pipeline, "save_spool", lambda jobid, name: spool)


def test_main_pass(monkeypatch, tmp_path):
    fake_env(monkeypatch, tmp_path)
    assert pipeline.main() == 0
    data = json.loads((tmp_path / "result.json").read_text())
    assert data["result"] == "PASS"
    assert data["totals"]["total_balance"] == 10400


def test_main_compile_fail(monkeypatch, tmp_path):
    fake_env(monkeypatch, tmp_path, compile_rc="CC 0012")
    assert pipeline.main() == 1
    data = json.loads((tmp_path / "result.json").read_text())
    assert data["result"] == "FAIL"
    assert data["run_rc"] is None


def test_main_upload_fail(monkeypatch, tmp_path):
    fake_env(monkeypatch, tmp_path, upload_ok=False)
    assert pipeline.main() == 1


def test_main_run_fail(monkeypatch, tmp_path):
    fake_env(monkeypatch, tmp_path, run_rc="CC 0008")
    assert pipeline.main() == 1