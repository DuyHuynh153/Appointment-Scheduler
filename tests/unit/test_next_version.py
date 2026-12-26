"""Unit tests for the release version calculator (ci/next_version.py)."""
import pytest

from ci.next_version import (
    Version,
    bump_level,
    latest_stable,
    next_rc,
    parse_version,
    stable_from_rc,
)


class TestParseVersion:
    def test_stable_with_and_without_prefix(self):
        assert parse_version("v1.2.3") == Version(1, 2, 3)
        assert parse_version("1.2.3") == Version(1, 2, 3)

    def test_release_candidate(self):
        assert parse_version("v1.2.3-rc.4") == Version(1, 2, 3, 4)

    @pytest.mark.parametrize("text", ["1.2", "v1.2.3-beta.1", "latest", "v1.2.3-rc"])
    def test_rejects_other_formats(self, text):
        assert parse_version(text) is None

    def test_str_round_trip(self):
        assert str(Version(1, 3, 0, 2)) == "1.3.0-rc.2"
        assert str(Version(1, 3, 0)) == "1.3.0"


class TestBumpLevel:
    def test_fix_and_chore_are_patch(self):
        assert bump_level(["fix: x", "chore: y", "update infra"]) == "patch"

    def test_feat_is_minor(self):
        assert bump_level(["fix: x", "feat(api): y"]) == "minor"

    def test_bang_is_major(self):
        assert bump_level(["feat: x", "refactor(db)!: drop column"]) == "major"

    def test_breaking_footer_is_major(self):
        assert bump_level(["fix: x\n\nBREAKING CHANGE: new payload"]) == "major"

    def test_feat_in_body_does_not_count(self):
        # Squash-merge bodies list the PR's commits; only the header decides.
        assert bump_level(["fix: x\n\n* feat: something"]) == "patch"

    def test_empty_list_is_patch(self):
        assert bump_level([]) == "patch"


class TestNextRc:
    def test_first_release_starts_from_zero(self):
        assert str(next_rc([], ["feat: first"])) == "0.1.0-rc.1"

    def test_bumps_latest_stable(self):
        tags = ["v1.2.0", "v1.1.0", "v1.2.0-rc.3"]
        assert str(next_rc(tags, ["fix: x"])) == "1.2.1-rc.1"

    def test_continues_rc_counter_for_same_base(self):
        tags = ["v1.2.0", "v1.3.0-rc.1", "v1.3.0-rc.2"]
        assert str(next_rc(tags, ["feat: x", "fix: y"])) == "1.3.0-rc.3"

    def test_higher_bump_starts_new_counter(self):
        tags = ["v1.2.0", "v1.2.1-rc.1", "v1.2.1-rc.2"]
        assert str(next_rc(tags, ["fix: x", "feat: y"])) == "1.3.0-rc.1"

    def test_latest_stable_ignores_rc_and_junk(self):
        assert latest_stable(["v2.0.0-rc.1", "v1.10.0", "v1.9.0", "foo"]) == Version(1, 10, 0)


class TestStableFromRc:
    def test_strips_rc_suffix(self):
        assert str(stable_from_rc("1.3.0-rc.2")) == "1.3.0"

    @pytest.mark.parametrize("text", ["1.3.0", "nope"])
    def test_rejects_non_rc(self, text):
        with pytest.raises(ValueError):
            stable_from_rc(text)
