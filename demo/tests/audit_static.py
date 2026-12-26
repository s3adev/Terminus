#!/usr/bin/env python3

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "app"
KRW = ROOT.parent / "sources" / "krw"


def read(path: Path) -> str:
    return path.read_text(errors="strict")


def main() -> None:
    project = read(ROOT / "Demo.xcodeproj" / "project.pbxproj")
    assert "PRODUCT_BUNDLE_IDENTIFIER = com.forcequit.demo;" in project
    assert "name = Demo;" in project
    assert "DEVELOPMENT_TEAM" not in project
    assert "/Users/" not in project
    assert "../sources/krw" in project
    assert "../sources/kaslr" in project
    assert "kaslr_slide.c in Sources" in project
    assert "grabkernel.m in Sources" in project
    assert (KRW / "krw.m").is_file()

    runner = read(APP / "demo_run.m")
    targets = read(APP / "demo_target.m")
    lease = read(APP / "bulk_session_lease.m")
    for value in (
        "iPhone12,8",
        "24B156",
        "iPhone19,2",
        "24A446",
        "iPhone19,4",
        "24A94425",
    ):
        assert value in targets
    assert "RCDemoTargetUnsupported" in runner
    assert "krw_duo_remote_call" in runner
    assert "bulk_session.open" in lease

    duo = read(APP / "remotecall" / "duo_milestone.m")
    offsets = read(APP / "remotecall" / "offsets_24a94425.h")
    for invariant in (
        "RCPrepareCrossProcessExceptionReply",
        "RCThreadInMachException",
        "no-ptrauth",
        "replaceable_same_boot=1",
        "krw_duo_remote_call",
        "restore=outer-run-loop",
        "24A446 final nested run loop is disabled",
    ):
        assert invariant in duo
    for value in ("0xfffffe000b7c8840", "0xfffffe000b87f948"):
        assert value in offsets

    assert "RCDemoTargetGenericGenerated" in targets
    assert "RCDemoTargetGenericGenerated" in runner
    assert "KRWTargetProfileFind(machine, build)" in targets
    assert "krw_run_probe()" in runner
    assert "generated_profiles.inc" in project
    for template_name in (
        "read_s4_template.hwx", "read_s5_template.hwx", "read_s6_template.hwx",
        "read_s9_template.hwx", "read_s10_template.hwx",
        "zero_s4_template.hwx", "zero_s5_template.hwx", "zero_s6_template.hwx",
        "zero_s9_template.hwx", "zero_s10_template.hwx",
    ):
        assert f"{template_name} in Resources" in project
    for absent in ("koffset_gen", "offsetgen", "KOffsetGenerate"):
        assert absent not in runner and absent not in targets and absent not in project
    readme = read(ROOT.parent / "readme.md")
    assert readme.count("| `iPhone") + readme.count("| `iPad") >= 191
    assert "https://github.com/c22dev/OffsetFinder2" in readme
    assert "GPL-3.0" in readme
    assert "ghp_" not in readme and "github_pat_" not in readme

    print("PASS")


if __name__ == "__main__":
    main()
