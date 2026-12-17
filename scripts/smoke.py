#!/usr/bin/env python3
"""Exercise the browser's same-origin API using disposable course data."""
import argparse
import concurrent.futures
import json
import secrets
from urllib.error import HTTPError
from urllib.request import Request, urlopen


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default="http://127.0.0.1:8080")
    parser.add_argument("--replicas", type=int, default=1)
    args = parser.parse_args()
    base = args.url.rstrip("/")

    def request(path, status=200, payload=None, token=None):
        headers = {}
        if payload is not None:
            headers["Content-Type"] = "application/json"
        if token:
            headers["Authorization"] = f"Bearer {token}"
        req = Request(base + path, json.dumps(payload).encode() if payload is not None else None, headers)
        try:
            response = urlopen(req, timeout=20)
        except HTTPError as error:
            response = error
        with response:
            if response.status != status:
                raise RuntimeError(f"{req.get_method()} {path}: expected {status}, got {response.status}")
            content = response.read()
            kind = response.headers.get_content_type()
            return (json.loads(content) if content and kind == "application/json" else content), response.headers

    assert b"<html" in request("/")[0].lower()
    assert b"<html" in request("/profile")[0].lower()
    request("/api/metrics", 404)
    request("/api/health/live")
    backends = {request("/api/health/ready")[1]["X-Finance-Backend"] for _ in range(max(1, args.replicas * 16))}
    assert None not in backends and len(backends) >= args.replicas, f"Observed backend identities: {backends}"
    print(f"PASS browser routes, health, private metrics, backend identities: {sorted(backends)}")

    suffix = secrets.token_hex(8)
    email = f"course-{suffix}@example.com"
    credentials = {"email": email, "password": secrets.token_hex(14)}
    user = {**credentials, "name": "Course", "surname": "Test"}
    request("/api/user/register", 201, user)
    request("/api/user/register", 409, user)
    token = request("/api/user/login", payload=credentials)[0]["access_token"]
    request("/api/user/login", 403, {**credentials, "password": "intentionally-invalid"})
    request("/api/operation", 401)
    for _ in range(max(3, args.replicas * 5)):
        profile = request("/api/user/me", token=token)[0]
        assert profile["email"] == email and "password" not in profile

    category = request("/api/category", 201, {
        "name": f"course-category-{suffix}", "color": "#245cab", "category_type": "Доход",
    }, token)[0]
    assert any(item["id"] == category["id"] for item in request("/api/category", token=token)[0])
    operation = request("/api/operation", 201, {
        "name": f"course-operation-{suffix}", "date": "2026-01-15T12:00:00Z",
        "amount": 12.34, "categoryId": category["id"],
    }, token)[0]
    stored = request(f'/api/operation/{operation["id"]}', token=token)[0]
    assert (stored["category_id"], stored["amount"], stored["name"]) == (
        category["id"], 12.34, operation["name"],
    )

    race_user = {**user, "email": f"course-race-{suffix}@example.com"}

    def register():
        try:
            request("/api/user/register", 201, race_user)
        except RuntimeError as err:
            if not str(err).endswith("got 409"):
                raise
            return 409
        return 201

    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as executor:
        statuses = sorted(executor.map(lambda _: register(), range(4)))
    assert statuses == [201, 409, 409, 409], statuses
    print("PASS registration, login, access control, category, operation, DB read and concurrent uniqueness")


if __name__ == "__main__":
    main()
