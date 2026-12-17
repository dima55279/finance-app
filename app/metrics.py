"""Prometheus text exposition for a single ASGI process."""
from collections import Counter
from time import perf_counter

from starlette.types import ASGIApp, Message, Receive, Scope, Send

BUCKETS = (0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10)


class HttpMetrics:
    def __init__(self):
        self.requests: Counter[int] = Counter()
        self.buckets: Counter[float] = Counter()
        self.duration = 0.0

    def observe(self, status: int, duration: float):
        self.requests[status] += 1
        self.duration += duration
        for bound in BUCKETS:
            if duration <= bound:
                self.buckets[bound] += 1

    def render(self) -> str:
        count = sum(self.requests.values())
        histogram = "finance_http_request_duration_seconds"
        lines = [
            "# HELP finance_http_requests_total API requests by HTTP status code.",
            "# TYPE finance_http_requests_total counter",
            *(f'finance_http_requests_total{{status="{status}"}} {total}'
              for status, total in sorted(self.requests.items())),
            f"# HELP {histogram} API response time in seconds.",
            f"# TYPE {histogram} histogram",
            *(f'{histogram}_bucket{{le="{bound}"}} {self.buckets[bound]}' for bound in BUCKETS),
            f'{histogram}_bucket{{le="+Inf"}} {count}',
            f"{histogram}_sum {self.duration}",
            f"{histogram}_count {count}",
        ]
        return "\n".join(lines) + "\n"

    class Middleware:
        def __init__(self, app: ASGIApp, metrics: "HttpMetrics"):
            self.app = app
            self.metrics = metrics

        async def __call__(self, scope: Scope, receive: Receive, send: Send):
            if scope["type"] != "http" or scope["path"] in {
                "/metrics", "/health/live", "/health/ready",
            }:
                await self.app(scope, receive, send)
                return

            start = perf_counter()
            status = 500

            async def capture(message: Message):
                nonlocal status
                if message["type"] == "http.response.start":
                    status = message["status"]
                await send(message)

            try:
                await self.app(scope, receive, capture)
            finally:
                self.metrics.observe(status, perf_counter() - start)
