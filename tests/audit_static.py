#!/usr/bin/env python3

import hashlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src"
KRW = ROOT / "sources" / "krw"
RESOURCES = ROOT / "resources"

TEMPLATES = {
    "read_template.hwx": "40105d616b233d7cc629b5ab58f213d419ae00c2840d3d5771ce337b08cb1e24",
    "read_h12_template.hwx": "d877368e572f5f2fb95f4a4597ad199b2cae84e4f7d574418e3272fc045bd20b",
    "write_max_template.hwx": "e42142a4703dc6f575eda8ce3b3044a77a4b35b51b22a731455c3585d188e280",
    "write_exact6_template.hwx": "8c176a4379c7c7ad30558ba5452c3f1f573f7b3bb430ddff48ae14a08cc8b636",
    "zero_template.hwx": "2b75edc7f48c90260ede274c2934d835d4e3f9b918fd11e82a9aca9c5af44d63",
    "zero_h12_template.hwx": "f2bd0dbb4838a10763c8ba381cbedc551528b7c7dc40f285e0e1fd6e2fad16dc",
    "zero_h18_template.hwx": "c12e9328a4a7a0c16a402ad9a9706ba77c3a480853ebaab8f4db116c8747b83d",
}


def read(path: Path) -> str:
    return path.read_text(errors="strict")


def main() -> None:
    for name, digest in TEMPLATES.items():
        assert hashlib.sha256((RESOURCES / name).read_bytes()).hexdigest() == digest

    profiles = read(KRW / "target_profile.m") + read(KRW / "generated_profiles.inc")
    for machine, build in (
        ("iPad16,1", "24B156"),
        ("iPhone12,1", "24B156"),
        ("iPhone12,3", "24B156"),
        ("iPhone12,8", "24B156"),
        ("iPhone12,8", "24A446"),
        ("iPhone19,2", "24A446"),
        ("iPhone19,4", "24A94425"),
        ("iPhone19,4", "24C65"),
    ):
        assert f'"{machine}"' in profiles
        assert f'"{build}"' in profiles

    public = read(KRW / "krw.h")
    private = read(KRW / "krw_internal.h")
    app = read(SRC / "main.m")
    api = read(KRW / "krw_api.m")
    assert "@interface KRWContext" not in public
    assert "@interface KRWContext" in private
    assert 'makeButtonWithTitle:@"RUN TESTS"' in app
    assert 'makeButtonWithTitle:@"SPRINGBOARD DEMO"' in app
    assert 'makeButtonWithTitle:@"STOP BOUNCE"' in app
    assert 'makeButtonWithTitle:@"UPLOAD ICON"' in app
    assert "status = krw_run_probe();" in app
    assert "DemoRemoteCallUsingExistingSession" in app
    assert "DemoRemoteStopUsingExistingSession" in app
    assert "krw_deinit" not in app
    assert "self.iconButton.hidden = !self.testsPassed;" in app
    assert "self.iconButton.enabled = !self.running && self.testsPassed;" in app
    assert "self.actionRow.hidden = !self.testsPassed;" in app
    assert "if (self.running || !self.testsPassed || !krw_is_ready()) return;" in app
    assert "RunReadOnlyProofLocked" in api
    assert "without modifying kernel memory" in app
    plist = read(SRC / "info.plist")
    assert "NSPhotoLibraryUsageDescription" in plist
    demo_remote = read(ROOT / "demo" / "app" / "demo_remote.h")
    assert "DemoRemoteCallUsingExistingSession" in demo_remote
    assert "DemoRemoteStopUsingExistingSession" in demo_remote
    demo_run = read(ROOT / "demo" / "app" / "demo_run.m")
    assert "krw_duo_remote_call_with_icon" in demo_run
    assert "krw_duo_remote_stop" in demo_run
    assert "rc_run_with_icon" in demo_run
    assert "rc_stop" in demo_run
    legacy = read(ROOT / "demo" / "app" / "remotecall.m")
    duo = read(ROOT / "demo" / "app" / "remotecall" / "duo_milestone.m")
    for source in (legacy, duo):
        assert "RC_OVERLAY_TAG" in source or "RCDuoOverlayTag" in source
        assert "removeAllAnimations" in source
        assert "imageWithData:" in source
    assert "hasQuiescedStableSocketCarrier" in read(KRW / "krw_internal.h")
    assert "static int RunProofLocked(void)" in api
    proof_api = api[
        api.index("static int RunProofLocked(void)") : api.index("int krw_init(")
    ]
    assert "BOOL proofPassed = bulkProof ?" in proof_api
    assert "[gContext runBulkProbeWithError:&proofError]" in proof_api
    assert "[gContext runProofWithError:&proofError]" in proof_api
    assert "containsObject:@\"--krw-write-proof\"" in proof_api
    assert "beginBulkReadSessionWithError" not in proof_api
    assert "endBulkReadSessionWithError" not in proof_api

    project = read(ROOT / "Terminus.xcodeproj" / "project.pbxproj")
    assert "PRODUCT_BUNDLE_IDENTIFIER = com.0xjohnny.Terminus;" in project
    assert "name = Terminus;" in project
    assert "/Users/" not in project
    assert "DEVELOPMENT_TEAM" not in project
    assert "preflight.m in Sources" not in project
    for template_name in (
        "read_s4_template.hwx", "read_s5_template.hwx", "read_s6_template.hwx",
        "read_s9_template.hwx", "read_s10_template.hwx",
        "zero_s4_template.hwx", "zero_s5_template.hwx", "zero_s6_template.hwx",
        "zero_s9_template.hwx", "zero_s10_template.hwx",
    ):
        assert f"{template_name} in Resources" in project
    assert "kaslr_slide.c in Sources" in project
    assert "leak.c in Sources" in project
    assert "grabkernel.m in Sources" in project

    engine = read(KRW / "krw.m")
    readme = read(ROOT / "readme.md")
    assert "- (BOOL)prefersBulkProof" in engine
    assert "return UsesH12NativeReadCarrier(_profile);" in engine
    assert "static BOOL KernelWriteCarrierVerified(const KRWTargetProfile *profile)" in engine
    assert "EXACT_SCRATCH SKIP route=unverified-write-carrier" in engine
    assert "write64_max is unavailable: this profile has no verified kernel write carrier" in engine
    assert "zero64 is unavailable: this profile has no verified kernel write carrier" in engine
    assert "read setup is unavailable: this profile has no verified kernel write carrier" in engine
    assert "ValidateInitializedTargetLocked" in api
    assert "KRW_API READONLY_PROBE PASS mode=structural-no-kernel-io" in api
    assert "write proof blocked: this profile has no verified kernel write carrier" in proof_api
    assert "target and carrier validation" in app
    assert "pinned carrier layout without modifying kernel memory" in app
    assert '#import "kaslr_slide.h"' in engine
    assert "kslide_resolve(" in engine
    assert "https://x.com/ecc521" in readme
    assert "ecdsa521" not in readme
    assert "https://github.com/alfiecg24/libgrabkernel2" in readme
    assert "Alfie CG" in readme
    assert "for developing the ANE kernel exploit" in readme
    assert "research that helped exploit the" in readme
    assert "helped me exploit" not in readme
    assert readme.index("[Alfie CG]") > readme.index("### Additional credits")

    profiles = read(KRW / "target_profile.m")
    header = read(KRW / "target_profile.h")
    generated = read(KRW / "generated_profiles.inc")
    assert '#include "generated_profiles.inc"' in profiles
    assert "iphone19,4-24C65" not in profiles
    assert "KRWSupportedDevice" in header
    assert "KRWSupportedDevices(" in header
    assert "KRWSupportedDeviceFind(" in header
    assert "KRWSupportedDeviceVersionRange(" in header
    assert "kSupportedDevices[]" in profiles
    assert profiles.count('    {"') >= 49
    assert generated.count('.identifier = "') == 236
    assert generated.count('.machine = "') == 236
    assert generated.count('.build = "') == 236
    assert generated.count('.staticKernelBase =') == 236
    assert generated.count('.readTemplate =') == 236
    for token in (
        'ipad12,1-24A437', 'iphone12,1-24A437', 'iphone12,8-24B156',
        'iphone14,2-24A446', 'iphone15,4-24B156', 'iphone15,4-24A437',
        'ipad16,1-24B156', 'iphone17,5-24B119', 'iphone18,1-24A446',
        'iphone19,2-24B156', 'iphone19,4-24B91034', 'ipad19,2-24B8156',
        'ipad12,1-24A5355q', 'iphone12,1-24B120', 'iphone17,1-24A5355q',
        'iphone18,5-24A5355q', 'ipad16,2-24A5355q', 'iphone19,4-24C65',
    ):
        assert f'.identifier = "{token}"' in generated
    assert 'read_s4_template' in generated and 'zero_s4_template' in generated
    assert 'read_s5_template' in generated and 'zero_s5_template' in generated
    assert 'read_s6_template' in generated and 'zero_s6_template' in generated
    assert 'read_s9_template' in generated and 'zero_s9_template' in generated
    assert 'read_s10_template' in generated and 'zero_s10_template' in generated
    assert "OffsetFinder2" in generated and "GPL-3.0" in generated
    assert "Supported devices and versions" in readme
    assert "c22dev/OffsetFinder2" in readme
    assert "235" in readme
    assert "24A5355q" in readme and "24B120" in readme
    assert readme.count("| `iPhone") + readme.count("| `iPad") >= 235
    for value in ("27.0", "27.0.1", "27.1", "27.2", "27.2.1", "24A437", "24B91034"):
        assert value in readme
    for prefix in ("read", "zero"):
        for subtype in ("s4", "s5", "s6", "s9", "s10"):
            assert (RESOURCES / f"{prefix}_{subtype}_template.hwx").is_file()

    print("PASS")


if __name__ == "__main__":
    main()
