"""Attack simulator for testing and the demo. Run ONLY against your own server.

    python simulate_attacks.py http://localhost:8000 probe
    python simulate_attacks.py http://localhost:8000 bruteforce --as 10.0.0.66
    python simulate_attacks.py http://<ec2-address> all

--as IP  pretends to come from another IP via the X-Real-IP header. The server only
honours it when the request's real peer (REMOTE_ADDR) is in IDPS_TRUSTED_PROXIES.
Locally that is 127.0.0.1 by default, so `--as` works out of the box; on EC2 the
attacker has a real peer IP, so drop `--as`.
"""
import argparse
import requests

p = argparse.ArgumentParser()
p.add_argument("base", nargs="?", default="http://localhost:8000")
p.add_argument("mode", nargs="?", default="all", choices=["bruteforce", "flood", "probe", "all"])
p.add_argument("--as", dest="fake_ip")
args = p.parse_args()
BASE = args.base.rstrip("/")
S = requests.Session()
if args.fake_ip:
    S.headers["X-Real-IP"] = args.fake_ip  # trusted only behind IDPS_TRUSTED_PROXIES


def bruteforce(n=10):
    for i in range(n):
        r = S.post(f"{BASE}/login/", data={"username": "admin", "password": f"wrong{i}"})
        print(f"login attempt {i + 1:>2} -> {r.status_code}")


def flood(n=150):
    codes = {}
    for _ in range(n):
        c = S.get(f"{BASE}/").status_code
        codes[c] = codes.get(c, 0) + 1
    print(f"flood: {n} requests -> status counts {codes}")


def probe():
    for path in ["/.env", "/wp-login.php", "/admin/", "/.git/config", "/phpmyadmin", "/backup.zip"]:
        print(f"probe {path:<15} -> {S.get(BASE + path).status_code}")


if __name__ == "__main__":
    plans = {"bruteforce": [bruteforce], "flood": [flood], "probe": [probe],
             "all": [probe, bruteforce, flood]}
    for attack in plans[args.mode]:
        attack()
    print("final check GET / ->", S.get(BASE + "/").status_code, "(403 = blocked)")
