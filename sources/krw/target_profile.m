#import "target_profile.h"

#import "krw.h"

// Exact-build profiles only. Every entry is generated offline by the
// OffsetFinder2 port from the exact firmware kernelcache and checked by the
// static audit. The app never guesses kernel addresses on an unknown target.
static const KRWTargetProfile kProfiles[] = {
#include "generated_profiles.inc"
    // Original upstream profile retained for compatibility.
    {
        .identifier = "iphone19,4-24C65",
        .machine = "iPhone19,4",
        .build = "24C65",
        .capabilities = KRWCapabilityPersistentLifecycle,
        .staticKernelBase = 0xfffffe000700c000ULL,
        .imageSize = 0x4a6c000ULL,
        .traceRingBase = 0xfffffe000ba32690ULL,
        .traceRingCounter = 0xfffffe000ba4a690ULL,
        .scratchBase = 0xfffffe000ba47690ULL,
        .scratchSize = 0x3000ULL,
        .textExecBase = 0xfffffe000abf4000ULL,
        .textExecProbeSize = 0x100000ULL,
        .hostVMInfo64ControlBase = 0xfffffe000b7cc130ULL,
        .hostVMInfo64DataBase = 0xfffffe000b8cd008ULL,
        .hostVMInfo64Size = 0x1a0,
        .readPostObjectLinkOffset = 0,
        .readSinkLowPlane = 235,
        .readSinkHighPlane = 236,
        .hwxCPUSubtype = 11,
        .readTemplate = "read_template",
        .readTemplateSize = 65536,
        .readTemplateSHA256 =
            "40105d616b233d7cc629b5ab58f213d419ae00c2840d3d5771ce337b08cb1e24",
        .writeTemplate = "write_max_template",
        .writeTemplateSize = 81920,
        .writeTemplateSHA256 =
            "e42142a4703dc6f575eda8ce3b3044a77a4b35b51b22a731455c3585d188e280",
        .writeLowPlane = 0,
        .writeHighPlane = 0,
        .exactBindVectorOffset = 0,
        .exactWriteTemplate = "write_exact6_template",
        .exactWriteTemplateSize = 81920,
        .exactWriteTemplateSHA256 =
            "8c176a4379c7c7ad30558ba5452c3f1f573f7b3bb430ddff48ae14a08cc8b636",
        .zeroTemplate = "zero_template",
        .zeroTemplateSize = 65536,
        .zeroTemplateSHA256 =
            "2b75edc7f48c90260ede274c2934d835d4e3f9b918fd11e82a9aca9c5af44d63",
        .zeroMapCount = 1,
    },
};

// Every A13 through A20 Pro device supported by the ANE parser bug across the
// affected iOS releases. A row advertises the device and its affected iOS
// range; KRW initialization still requires an exact-build KRWTargetProfile
// (see kProfiles above) and a matching kernelcache.
static const KRWSupportedDevice kSupportedDevices[] = {
    {"iPad12,1", "iPad (WiFi, 9th generation)", "A13", "27.0", "27.2.1"},
    {"iPad12,2", "iPad (Cellular, 9th generation)", "A13", "27.0", "27.2.1"},
    {"iPhone12,1", "iPhone 11", "A13", "27.0", "27.2.1"},
    {"iPhone12,3", "iPhone 11 Pro", "A13", "27.0", "27.2.1"},
    {"iPhone12,5", "iPhone 11 Pro Max", "A13", "27.0", "27.2.1"},
    {"iPhone12,8", "iPhone SE (2020)", "A13", "27.0", "27.2.1"},
    {"iPad13,1", "iPad Air 4 (WiFi)", "A14", "27.0", "27.2.1"},
    {"iPad13,2", "iPad Air 4 (Cellular)", "A14", "27.0", "27.2.1"},
    {"iPad13,18", "iPad (WiFi, 10th generation)", "A14", "27.0", "27.2.1"},
    {"iPad13,19", "iPad (Cellular, 10th generation)", "A14", "27.0", "27.2.1"},
    {"iPhone13,1", "iPhone 12 mini", "A14", "27.0", "27.2.1"},
    {"iPhone13,2", "iPhone 12", "A14", "27.0", "27.2.1"},
    {"iPhone13,3", "iPhone 12 Pro", "A14", "27.0", "27.2.1"},
    {"iPhone13,4", "iPhone 12 Pro Max", "A14", "27.0", "27.2.1"},
    {"iPad14,1", "iPad mini 6 (WiFi)", "A15", "27.0", "27.2.1"},
    {"iPad14,2", "iPad mini 6 (Cellular)", "A15", "27.0", "27.2.1"},
    {"iPhone14,2", "iPhone 13 Pro", "A15", "27.0", "27.2.1"},
    {"iPhone14,3", "iPhone 13 Pro Max", "A15", "27.0", "27.2.1"},
    {"iPhone14,4", "iPhone 13 mini", "A15", "27.0", "27.2.1"},
    {"iPhone14,5", "iPhone 13", "A15", "27.0", "27.2.1"},
    {"iPhone14,6", "iPhone SE (3rd generation)", "A15", "27.0", "27.2.1"},
    {"iPhone14,7", "iPhone 14", "A15", "27.0", "27.2.1"},
    {"iPhone14,8", "iPhone 14 Plus", "A15", "27.0", "27.2.1"},
    {"iPad15,7", "iPad (A16, WiFi)", "A16", "27.0", "27.2.1"},
    {"iPad15,8", "iPad (A16, Cellular)", "A16", "27.0", "27.2.1"},
    {"iPhone15,2", "iPhone 14 Pro", "A16", "27.0", "27.2.1"},
    {"iPhone15,3", "iPhone 14 Pro Max", "A16", "27.0", "27.2.1"},
    {"iPhone15,4", "iPhone 15", "A16", "27.0", "27.2.1"},
    {"iPhone15,5", "iPhone 15 Plus", "A16", "27.0", "27.2.1"},
    {"iPad16,1", "iPad mini (A17 Pro, WiFi)", "A17PRO", "27.0", "27.2.1"},
    {"iPad16,2", "iPad mini (A17 Pro, Cellular)", "A17PRO", "27.0", "27.2.1"},
    {"iPhone16,1", "iPhone 15 Pro", "A17PRO", "27.0", "27.2.1"},
    {"iPhone16,2", "iPhone 15 Pro Max", "A17PRO", "27.0", "27.2.1"},
    {"iPhone17,1", "iPhone 16 Pro", "A18PRO", "27.0", "27.2.1"},
    {"iPhone17,2", "iPhone 16 Pro Max", "A18PRO", "27.0", "27.2.1"},
    {"iPhone17,3", "iPhone 16", "A18", "27.0", "27.2.1"},
    {"iPhone17,4", "iPhone 16 Plus", "A18", "27.0", "27.2.1"},
    {"iPhone17,5", "iPhone 16e", "A18", "27.0", "27.2.1"},
    {"iPhone18,1", "iPhone 17 Pro", "A19PRO", "27.0", "27.2.1"},
    {"iPhone18,2", "iPhone 17 Pro Max", "A19PRO", "27.0", "27.2.1"},
    {"iPhone18,4", "iPhone Air", "A19PRO", "27.0", "27.2.1"},
    {"iPhone18,3", "iPhone 17", "A19", "27.0", "27.2.1"},
    {"iPhone18,5", "iPhone 17e", "A19", "27.0", "27.2.1"},
    {"iPad19,1", "iPad mini (A20 Pro, WiFi)", "A20PRO", "27.2", "27.2.1"},
    {"iPad19,2", "iPad mini (A20 Pro, Cellular)", "A20PRO", "27.2", "27.2.1"},
    {"iPhone19,2", "iPhone 18 Pro", "A20PRO", "27.0", "27.2.1"},
    {"iPhone19,3", "iPhone 18 Pro Max (US)", "A20PRO", "27.0", "27.2.1"},
    {"iPhone19,4", "iPhone Duo", "A20PRO", "27.1", "27.2.1"},
    {"iPhone19,7", "iPhone 18 Pro Max", "A20PRO", "27.0", "27.2.1"},
};

const KRWSupportedDevice *KRWSupportedDevices(size_t *count) {
    if (count) *count = sizeof(kSupportedDevices) / sizeof(kSupportedDevices[0]);
    return kSupportedDevices;
}

const KRWSupportedDevice *KRWSupportedDeviceFind(NSString *machine) {
    if (!machine.length) return NULL;
    for (size_t i = 0; i < sizeof(kSupportedDevices) / sizeof(kSupportedDevices[0]); ++i) {
        if ([machine isEqualToString:@(kSupportedDevices[i].machine)]) {
            return &kSupportedDevices[i];
        }
    }
    return NULL;
}

NSString *KRWSupportedDeviceVersionRange(const KRWSupportedDevice *device) {
    if (!device) return @"";
    return [NSString stringWithFormat:@"%s - %s",
        device->minimumOS, device->maximumOS];
}

const KRWTargetProfile *KRWTargetProfileFind(NSString *machine,
                                             NSString *build) {
    for (size_t i = 0; i < sizeof(kProfiles) / sizeof(kProfiles[0]); ++i) {
        const KRWTargetProfile *profile = &kProfiles[i];
        if ([machine isEqualToString:@(profile->machine)] &&
            [build isEqualToString:@(profile->build)]) {
            return profile;
        }
    }
    return NULL;
}

NSString *KRWTargetProfileName(const KRWTargetProfile *profile) {
    return profile ? @(profile->identifier) : @"unsupported";
}
