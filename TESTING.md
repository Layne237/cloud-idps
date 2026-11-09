# Test plan & evidence (Member 5)

Fill the "Result" column on Day 6. Save a screenshot for each row in `evidence/`.

| # | Test | How | Expected | Result |
|---|---|---|---|---|
| T1 | Normal use not blocked | Browse the site, 1–2 wrong passwords | 200/401, no alert | |
| T2 | Brute force detected | `simulate_attacks.py <url> bruteforce` | Attempts 1–8: 401, then 403. HIGH alert `failed_login` | |
| T3 | Path probing detected | `... probe` | 5th probe → block, MEDIUM alert `path_probing` | |
| T4 | Flood detected | `... flood` | ~121 OK then 403, MEDIUM alert `request_flood` | |
| T5 | Other users unaffected | From another device during T2–T4 | 200 | |
| T6 | Block expires | Wait for expiry (or set BLOCK_MINUTES to 1) | Attacker gets 200 again | |
| T7 | Manual unblock | Dashboard → Unblock | Attacker gets 200 immediately; "unblocked by" shown | |
| T8 | Manual block | Dashboard → Block manually | That IP gets 403 | |
| T9 | Dashboard protected | Open `/idps/` logged out | Redirect to login | |
| T10 | No secrets in logs | Check Event metadata in admin | Username only, no password | |
| T11 | Alert dedup | Run brute force twice quickly | One alert, hit count increases | |
| T12 | Unit tests | `python manage.py test` | 20 tests OK | |

## Measured during development (local, Django dev server)
- Brute force: blocked on attempt 9 (after 8 failures).
- Probing: blocked after 5 sensitive-path requests (6th returned 403).
- Flood: 121 requests served, then 403 for the rest.
- Normal client during attacks: 200.

## Known limitations (put in report)
- Application-level only: sees HTTP reaching Django, not raw network packets (Suricata/Zeek = future work).
- Rules are per-IP: a distributed attack from many IPs, each under threshold, is not caught.
- Shared IPs (NAT, campus Wi-Fi) can mean one attacker blocks many real users.
- Fixed thresholds: lower = faster detection but more false alarms.
- Detection runs on every request (DB queries); fine for a prototype, would need caching (e.g. Redis) at scale.
