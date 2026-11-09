# Report outline (Member 5 assembles; each owner writes their section)

Ask each member for their section by end of Day 5. Aim for 1–2 pages each.

1. **Introduction** – problem, goal, scope (prototype, 1 week). *(you)*
2. **Architecture** – diagram of the chain: request → logging → detection → alert → block → dashboard; AWS layout. *(you + Member 1)*
3. **Cloud deployment** – EC2, Security Group rules, IAM role, Nginx/Gunicorn, CloudWatch/CloudTrail. *(Member 1)*
4. **Backend & event collection** – models, middleware, login. *(Member 2)*
5. **Detection rules & alerts** – the 3 rules, thresholds and why, dedup, alert fields. *(you)*
6. **Secure key exchange** – ECDH, HKDF, AES-GCM, tamper + replay demo. *(Member 4)*
7. **Prevention & dashboard** – blocking, expiry, manual unblock, allowlist, real-IP handling behind Nginx. *(you)*
8. **Testing & results** – TESTING.md table, screenshots. *(you)*
9. **Limitations & future work** – from TESTING.md; network IDS (Suricata/Zeek), distributed attacks, ML anomaly detection. *(you)*
10. **Conclusion** *(you)*
11. **Team contributions** – who did what. *(all)*
