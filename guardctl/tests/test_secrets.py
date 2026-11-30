"""Generated secrets have the requested length and the right gateway DSN."""

from pathlib import Path
import sys
import unittest

import yaml

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from guardctl.core.models import (
    PlatformConfig,
    CloudProvider,
    AuthProvider,
    DatabaseMode,
)
from guardctl.generators.secrets import (
    _generate_secret,
    _generate_skill_scanner_token,
    generate_secrets,
)


class GatewayDsnTests(unittest.TestCase):
    def gateway_dsn(self, database_mode):
        config = PlatformConfig(
            cloud_provider=CloudProvider.GCP,
            auth_provider=AuthProvider.KEYCLOAK,
            domain="customer.example.com",
            environment="production",
            database_mode=database_mode,
        )
        secrets = yaml.safe_load(generate_secrets(config))
        return secrets["global"]["secrets"]["database"]["values"]["gatewayDsn"]

    def test_external_database_gateway_dsn_requires_tls(self):
        dsn = self.gateway_dsn(DatabaseMode.EXTERNAL)
        self.assertTrue(dsn.endswith("/guardian_gateway?sslmode=require"), dsn)

    def test_bundled_database_gateway_dsn_disables_tls(self):
        dsn = self.gateway_dsn(DatabaseMode.BUNDLED)
        self.assertTrue(dsn.endswith("/guardian_gateway?sslmode=disable"), dsn)

    def test_registration_token_secret_is_generated(self):
        config = PlatformConfig(
            cloud_provider=CloudProvider.GCP,
            auth_provider=AuthProvider.KEYCLOAK,
            domain="customer.example.com",
            environment="production",
        )
        secrets = yaml.safe_load(generate_secrets(config))["global"]["secrets"]
        control_plane = secrets["controlPlane"]
        self.assertEqual(control_plane["secretName"], "platform-control-plane")
        self.assertEqual(len(control_plane["values"]["registrationTokenSecret"]), 44)

    def test_credential_signer_seed_is_a_32_byte_hex_seed(self):
        config = PlatformConfig(
            cloud_provider=CloudProvider.GCP,
            auth_provider=AuthProvider.KEYCLOAK,
            domain="customer.example.com",
            environment="production",
        )
        secrets = yaml.safe_load(generate_secrets(config))["global"]["secrets"]
        llm_gateway = secrets["llmGateway"]
        self.assertEqual(llm_gateway["secretName"], "platform-llm-gateway")
        self.assertEqual(
            len(bytes.fromhex(llm_gateway["values"]["credentialSignerSeed"])), 32
        )

    def test_bundled_database_gateway_dsn_targets_the_guardian_platform_postgresql(
        self,
    ):
        dsn = self.gateway_dsn(DatabaseMode.BUNDLED)
        self.assertIn("@guardian-platform-postgresql:5432/", dsn)


class SkillScannerTokenTests(unittest.TestCase):
    def secrets(self):
        config = PlatformConfig(
            cloud_provider=CloudProvider.GCP,
            auth_provider=AuthProvider.KEYCLOAK,
            domain="customer.example.com",
            environment="production",
        )
        return yaml.safe_load(generate_secrets(config))["global"]["secrets"]

    def test_token_is_generated_in_the_shared_secret(self):
        skill_scanner = self.secrets()["skillScanner"]
        self.assertEqual(skill_scanner["secretName"], "platform-skill-scanner")
        self.assertRegex(skill_scanner["values"]["token"], r"^[0-9a-f]{64}$")

    def test_token_meets_the_scanner_minimum_length(self):
        # The scanner refuses to start with a token under 16 characters
        for _ in range(20):
            self.assertGreaterEqual(len(_generate_skill_scanner_token()), 16)

    def test_each_install_gets_its_own_token(self):
        tokens = {self.secrets()["skillScanner"]["values"]["token"] for _ in range(5)}
        self.assertEqual(len(tokens), 5)


class GenerateSecretTests(unittest.TestCase):
    def test_length_is_a_character_count(self):
        for length in (1, 16, 32, 43, 44, 64):
            with self.subTest(length=length):
                self.assertEqual(len(_generate_secret(length)), length)

    def test_default_secret_is_44_base64_characters(self):
        secret = _generate_secret()
        self.assertEqual(len(secret), 44)
        self.assertRegex(secret, r"^[A-Za-z0-9+/]+$")


if __name__ == "__main__":
    unittest.main()
