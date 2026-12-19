"""Report 0034, section 6.3: PT-85 (tools/web/pt85.js) opens each page with
"times" in the address, so that the build of main shows the line of the times
(plan 0031, D11). The query of the URL that PT-85 gets is not used."""
import json
import pathlib
import subprocess
from urllib.parse import parse_qs, urlsplit

MODULE = pathlib.Path(__file__).resolve().parents[1] / "pt85.js"


def pages(url):
    script = (f"const p = require({json.dumps(str(MODULE))});"
              f" console.log(JSON.stringify(p.pages({json.dumps(url)})));")
    out = subprocess.run(["node", "-e", script], check=True, capture_output=True, text=True).stdout
    return json.loads(out)


def test_each_page_has_times_in_its_address():
    result = pages("https://vung-tau.fifo.workers.dev")
    assert [p["label"] for p in result] == ["bai_truoc_ride", "hem", "ba_cu_traffic", "ba_cu_no_traffic"]
    for page in result:
        query = parse_qs(urlsplit(page["address"]).query, keep_blank_values=True)
        assert "times" in query, page["address"]


def test_the_address_is_the_base_and_the_query_of_the_page():
    result = pages("https://vung-tau.fifo.workers.dev/?start=hem#top")
    assert result[0]["address"] == "https://vung-tau.fifo.workers.dev/?start=bai_truoc&ride&times"
    assert result[0]["query"] == "?start=bai_truoc&ride"
    assert result[3]["address"] == ("https://vung-tau.fifo.workers.dev/?start=ba_cu&ride&look=data&time=17:00"
                                    "&traffic=off&times")
