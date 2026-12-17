"""Generate bounded in-cluster load against the existing login handler."""
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
import os
from time import monotonic
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

url = "http://backend.finance.svc.cluster.local:8000/user/login"
credentials = json.dumps({
    "email": os.environ["LOAD_EMAIL"],
    "password": "intentionally-invalid",
}).encode()
end = monotonic() + 210


def send_requests():
    counts = Counter()
    while monotonic() < end:
        try:
            request = Request(url, credentials, {"Content-Type": "application/json"})
            with urlopen(request, timeout=12) as response:
                counts[response.status] += 1
        except HTTPError as error:
            counts[error.code] += 1
            error.close()
        except (URLError, TimeoutError, OSError):
            counts["connection_error"] += 1
    return counts


with ThreadPoolExecutor(max_workers=6) as pool:
    totals = sum(pool.map(lambda _: send_requests(), range(6)), Counter())
print(json.dumps({str(key): count for key, count in totals.items()}))
if totals[403] < 100:
    raise SystemExit("Expected at least 100 bcrypt-verified HTTP 403 responses")
