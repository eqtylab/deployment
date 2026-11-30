"""Skill Scanner section generator."""

from typing import Any

from guardctl.core.artifacts import runtime_image_values

from guardctl.core.models import PlatformConfig


def generate_eqty_skill_scanner_section(config: PlatformConfig) -> dict[str, Any]:
    """Generate the eqty-skill-scanner section of values.yaml."""
    # Governance's skill scan worker only runs against this service; keep both enabled together
    return {
        "enabled": True,
        "replicaCount": 2,
        **runtime_image_values(config),
    }
