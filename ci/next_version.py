"""Compute release versions for the trunk + promote flow (docs/release.md).

Every merge to master produces a release candidate ``X.Y.Z-rc.N``. The
base ``X.Y.Z`` is the latest stable tag bumped by the Conventional
Commits found since that tag; ``N`` continues from the existing
``vX.Y.Z-rc.*`` tags. Promotion turns ``X.Y.Z-rc.N`` into ``X.Y.Z``.

Stdlib only, so CI can run it with the runner's ``python3``.

Usage:
    python3 ci/next_version.py rc               # next RC for HEAD
    python3 ci/next_version.py stable 1.3.0-rc.2  # -> 1.3.0
    python3 ci/next_version.py latest-stable    # latest stable, or empty
"""
from __future__ import annotations

import re
import subprocess
import sys
from typing import NamedTuple

_VERSION_RE = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)(?:-rc\.(\d+))?$")
_BREAKING_HEADER_RE = re.compile(r"^\w+(\([^)]*\))?!:")
_BREAKING_FOOTER_RE = re.compile(r"^BREAKING[ -]CHANGE:", re.MULTILINE)
_FEAT_HEADER_RE = re.compile(r"^feat(\([^)]*\))?:")


class Version(NamedTuple):
    major: int
    minor: int
    patch: int
    rc: int | None = None

    @property
    def is_rc(self) -> bool:
        return self.rc is not None

    def base(self) -> "Version":
        return Version(self.major, self.minor, self.patch)

    def __str__(self) -> str:
        core = f"{self.major}.{self.minor}.{self.patch}"
        return core if self.rc is None else f"{core}-rc.{self.rc}"


def parse_version(text: str) -> Version | None:
    """Parse ``1.2.3``, ``v1.2.3`` or ``1.2.3-rc.4``; None if not a version."""
    match = _VERSION_RE.match(text.strip())
    if not match:
        return None
    major, minor, patch, rc = match.groups()
    return Version(int(major), int(minor), int(patch), int(rc) if rc else None)


def bump_level(messages: list[str]) -> str:
    """Return the highest bump required by the commit messages.

    ``type!:`` or a ``BREAKING CHANGE:`` footer -> major, ``feat:`` ->
    minor, anything else -> patch. A merge to master always ships an RC,
    so there is no "no release" outcome.
    """
    level = "patch"
    for message in messages:
        header = message.strip().splitlines()[0] if message.strip() else ""
        if _BREAKING_HEADER_RE.match(header) or _BREAKING_FOOTER_RE.search(message):
            return "major"
        if _FEAT_HEADER_RE.match(header):
            level = "minor"
    return level


def bump(version: Version, level: str) -> Version:
    if level == "major":
        return Version(version.major + 1, 0, 0)
    if level == "minor":
        return Version(version.major, version.minor + 1, 0)
    return Version(version.major, version.minor, version.patch + 1)


def latest_stable(tags: list[str]) -> Version | None:
    stable = [v for v in map(parse_version, tags) if v is not None and not v.is_rc]
    return max(stable, default=None)


def next_rc(tags: list[str], messages: list[str]) -> Version:
    """Next RC given all tags and the commit messages since the latest stable tag."""
    base = bump(latest_stable(tags) or Version(0, 0, 0), bump_level(messages))
    rc_numbers = [
        v.rc
        for v in map(parse_version, tags)
        if v is not None and v.is_rc and v.base() == base
    ]
    return Version(base.major, base.minor, base.patch, max(rc_numbers, default=0) + 1)


def stable_from_rc(text: str) -> Version:
    version = parse_version(text)
    if version is None or not version.is_rc:
        raise ValueError(f"not a release candidate version: {text!r}")
    return version.base()


def _git(*args: str) -> str:
    return subprocess.run(
        ["git", *args], check=True, capture_output=True, text=True
    ).stdout


def _git_tags() -> list[str]:
    return _git("tag", "--list", "v*").split()


def _messages_since(tag: str | None) -> list[str]:
    revision = f"{tag}..HEAD" if tag else "HEAD"
    raw = _git("log", revision, "--format=%B%x00")
    return [m for m in raw.split("\x00") if m.strip()]


def main(argv: list[str]) -> int:
    command = argv[1] if len(argv) > 1 else ""
    if command == "rc":
        tags = _git_tags()
        stable = latest_stable(tags)
        print(next_rc(tags, _messages_since(f"v{stable}" if stable else None)))
        return 0
    if command == "stable" and len(argv) == 3:
        try:
            print(stable_from_rc(argv[2]))
        except ValueError as exc:
            print(exc, file=sys.stderr)
            return 1
        return 0
    if command == "latest-stable":
        stable = latest_stable(_git_tags())
        print(stable or "")
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
