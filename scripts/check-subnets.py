#!/usr/bin/env python3
"""Check planned IPv4 subnets against Docker networks and host/VPN routes."""
import argparse
import ipaddress
import json
import re
import subprocess
from pathlib import Path


def command(*args):
    return subprocess.check_output(args, text=True)


def network(cidr):
    return ipaddress.IPv4Network(cidr, strict=False)


def kind_subnet(field):
    value = re.search(
        rf'^  {field}:\s*"([^"]+)"\s*$',
        Path("k8s/kind.yaml").read_text(),
        re.MULTILINE,
    )
    if not value:
        raise SystemExit(f"Missing kind network setting: {field}")
    return network(value[1])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--docker-cidr", default="172.30.254.0/24")
    parser.add_argument("--additional-cidrs", nargs="*", default=[])
    options = parser.parse_args()
    planned = {
        "Docker kind": network(options.docker_cidr),
        "Pods": kind_subnet("podSubnet"),
        "Services": kind_subnet("serviceSubnet"),
    }
    names = command("docker", "network", "ls", "-q").split()
    networks = json.loads(command("docker", "network", "inspect", *names))
    existing = []
    for item in networks:
        for entry in item["IPAM"]["Config"] or []:
            cidr = entry.get("Subnet", "")
            if not cidr or ":" in cidr:
                continue
            current = network(cidr)
            if item["Name"] == "kind" and current == planned["Docker kind"]:
                continue
            if item["Name"] == "kind":
                raise SystemExit(f"Existing kind bridge uses {current}. Set FINANCE_DOCKER_CIDR accordingly.")
            existing.append((f"Docker {item['Name']}", current))
    kind_bridges = {"br-" + item["Id"][:12] for item in networks if item["Name"] == "kind"}
    routes = json.loads(command("ip", "-j", "-4", "route", "show", "table", "all"))
    for route in routes:
        cidr = route.get("dst", "default")
        if cidr == "default":
            continue
        current = network(cidr)
        if route.get("dev") in kind_bridges and current.subnet_of(planned["Docker kind"]):
            continue
        existing.append((f"route via {route.get('dev', '?')}", current))
    existing.extend(("additional host/VPN route", network(cidr)) for cidr in options.additional_cidrs)
    conflicts = []
    for label, proposed in planned.items():
        overlaps = [(name, cidr) for name, cidr in existing if proposed.overlaps(cidr)]
        conflicts.extend(f"{label} {proposed} overlaps {name} {cidr}" for name, cidr in overlaps)
        existing.append((label, proposed))
    if conflicts:
        raise SystemExit("\n".join(conflicts))
    print("Subnets:", ", ".join(f"{label} {cidr}" for label, cidr in planned.items()))


if __name__ == "__main__":
    main()
