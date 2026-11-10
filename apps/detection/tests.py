from django.test import TestCase, override_settings

from apps.events.models import Event
from apps.detection.engine import evaluate_ip, alert_raised
from apps.detection.models import Alert

IP, OTHER = "10.0.0.66", "10.0.0.7"


def make(ip, n, event_type=Event.Type.REQUEST, path="/", **meta):
    Event.objects.bulk_create([
        Event(source_ip=ip, event_type=event_type, path=path, method="POST" if "login" in path else "GET",
              status_code=200, metadata=meta) for _ in range(n)
    ])


class FailedLoginRule(TestCase):
    def test_below_threshold_no_alert(self):
        make(IP, 7, Event.Type.LOGIN_FAILED, "/login/", username="admin")
        self.assertEqual(evaluate_ip(IP), [])

    def test_at_threshold_raises_high_alert(self):
        make(IP, 8, Event.Type.LOGIN_FAILED, "/login/", username="admin")
        [alert] = evaluate_ip(IP)
        self.assertEqual((alert.rule, alert.severity), ("failed_login", "high"))
        self.assertEqual(alert.evidence["count"], 8)
        self.assertEqual(alert.evidence["usernames"], ["admin"])

    def test_other_ip_not_affected(self):
        make(IP, 10, Event.Type.LOGIN_FAILED, "/login/")
        self.assertEqual(evaluate_ip(OTHER), [])

    def test_old_events_ignored(self):
        make(IP, 10, Event.Type.LOGIN_FAILED, "/login/")
        from django.utils import timezone
        from datetime import timedelta
        Event.objects.update(timestamp=timezone.now() - timedelta(minutes=5))
        self.assertEqual(evaluate_ip(IP), [])


class FloodRule(TestCase):
    def test_120_is_ok_121_alerts(self):
        make(IP, 120)
        self.assertEqual(evaluate_ip(IP), [])
        make(IP, 1)
        [alert] = evaluate_ip(IP)
        self.assertEqual(alert.rule, "request_flood")


class ProbeRule(TestCase):
    def test_probing_detected(self):
        for p in ["/.env", "/wp-login.php", "/admin/", "/.git/config", "/phpmyadmin"]:
            make(IP, 1, path=p)
        [alert] = evaluate_ip(IP)
        self.assertEqual(alert.rule, "path_probing")
        self.assertIn("/.env", alert.evidence["paths"])

    def test_normal_paths_ignored(self):
        make(IP, 20, path="/dashboard/")
        self.assertEqual(evaluate_ip(IP), [])


class Dedup(TestCase):
    def test_refire_updates_same_alert_and_signals_once(self):
        received = []
        handler = lambda sender, alert, **kw: received.append(alert)
        alert_raised.connect(handler)
        try:
            make(IP, 8, Event.Type.LOGIN_FAILED, "/login/")
            evaluate_ip(IP)
            make(IP, 2, Event.Type.LOGIN_FAILED, "/login/")
            evaluate_ip(IP)
        finally:
            alert_raised.disconnect(handler)
        self.assertEqual(Alert.objects.count(), 1)
        self.assertEqual(Alert.objects.get().hit_count, 2)
        self.assertEqual(Alert.objects.get().evidence["count"], 10)
        self.assertEqual(len(received), 1)

    @override_settings(IDPS_DETECTION={"FAILED_LOGIN_THRESHOLD": 3})
    def test_threshold_from_settings(self):
        make(IP, 3, Event.Type.LOGIN_FAILED, "/login/")
        self.assertEqual(len(evaluate_ip(IP)), 1)
