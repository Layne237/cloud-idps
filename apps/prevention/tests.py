from datetime import timedelta

from django.contrib.auth.models import User
from django.test import TestCase, override_settings
from django.utils import timezone

from apps.detection.models import Alert
from apps.events.models import Event
from apps.prevention.models import BlockedIP
from apps.prevention.services import active_block, block_ip, unblock_ip

ATTACKER = "10.0.0.66"


def get(client, path, ip=ATTACKER):
    return client.get(path, REMOTE_ADDR=ip)


class BlockingService(TestCase):
    def test_block_and_expire(self):
        block_ip(ATTACKER, 15, "test")
        self.assertIsNotNone(active_block(ATTACKER))
        BlockedIP.objects.update(expires_at=timezone.now() - timedelta(seconds=1))
        self.assertIsNone(active_block(ATTACKER))          # expired on its own

    def test_reblock_extends_not_duplicates(self):
        b1 = block_ip(ATTACKER, 5, "first")
        b2 = block_ip(ATTACKER, 30, "second")
        self.assertEqual(b1.pk, b2.pk)
        self.assertEqual(BlockedIP.objects.count(), 1)
        self.assertGreater(b2.expires_at, timezone.now() + timedelta(minutes=29))

    def test_manual_unblock(self):
        block_ip(ATTACKER, 15, "test")
        self.assertEqual(unblock_ip(ATTACKER), 1)
        self.assertIsNone(active_block(ATTACKER))

    def test_allowlist_never_blocked(self):
        self.assertIsNone(block_ip("127.0.0.1", 15, "test"))


class EndToEnd(TestCase):
    """Attack -> events -> alert -> block -> 403. Uses the demo login + event logger."""

    def test_bruteforce_gets_blocked(self):
        for i in range(8):
            r = self.client.post("/login/", {"username": "admin", "password": f"x{i}"}, REMOTE_ADDR=ATTACKER)
            self.assertEqual(r.status_code, 401)
        self.assertEqual(Event.objects.filter(event_type="login_failed").count(), 8)
        alert = Alert.objects.get()
        self.assertEqual(alert.rule, "failed_login")
        block = BlockedIP.objects.get()
        self.assertEqual((block.ip, block.alert_id), (ATTACKER, alert.pk))
        self.assertEqual(get(self.client, "/").status_code, 403)       # attacker is out
        self.assertEqual(get(self.client, "/", "10.0.0.7").status_code, 200)  # others fine

    def test_probe_gets_blocked(self):
        for p in ["/.env", "/wp-login.php", "/admin/x", "/.git/config", "/phpmyadmin"]:
            get(self.client, p)
        self.assertEqual(get(self.client, "/").status_code, 403)

    def test_password_never_stored(self):
        self.client.post("/login/", {"username": "bob", "password": "SuperSecret1"}, REMOTE_ADDR=ATTACKER)
        self.assertNotIn("SuperSecret1", str(list(Event.objects.values())))

    @override_settings(IDPS_PREVENTION={"TRUST_X_FORWARDED_FOR": True})
    def test_real_ip_behind_nginx(self):
        block_ip(ATTACKER, 15, "test")
        r = self.client.get("/", REMOTE_ADDR="127.0.0.1", HTTP_X_FORWARDED_FOR=f"{ATTACKER}, 10.1.1.1")
        self.assertEqual(r.status_code, 403)


class Dashboard(TestCase):
    def setUp(self):
        self.admin = User.objects.create_superuser("admin", "", "pass12345")

    def test_requires_staff(self):
        r = self.client.get("/idps/", REMOTE_ADDR="10.0.0.9")
        self.assertEqual(r.status_code, 302)

    def test_shows_data_and_unblocks(self):
        block_ip(ATTACKER, 15, "brute force")
        self.client.force_login(self.admin)
        r = self.client.get("/idps/", REMOTE_ADDR="10.0.0.9")
        self.assertContains(r, ATTACKER)
        self.client.post("/idps/unblock/", {"ip": ATTACKER}, REMOTE_ADDR="10.0.0.9")
        self.assertIsNone(active_block(ATTACKER))
        self.assertEqual(BlockedIP.objects.get().unblocked_by, self.admin)

    def test_manual_block_and_bad_ip(self):
        self.client.force_login(self.admin)
        self.client.post("/idps/block/", {"ip": "10.0.0.50", "minutes": 5}, REMOTE_ADDR="10.0.0.9")
        self.assertIsNotNone(active_block("10.0.0.50"))
        r = self.client.post("/idps/block/", {"ip": "not-an-ip"}, REMOTE_ADDR="10.0.0.9", follow=True)
        self.assertContains(r, "not a valid IP")
