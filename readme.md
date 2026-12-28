# Terminus

Terminus is an Apple Neural Engine kernel read/write primitive supporting iOS
27.0 through 27.2.1. It uses exact machine/build profiles to resolve KASLR,
prepare the required ANE models and expose serialized kernel buffer I/O, and
has been tested on the device/build pairs listed below. iOS 26.x and iOS 18.x
are not susceptible to this bug.

The repository also includes a demo that uses Terminus to demonstrate
RemoteCall access to and interaction with SpringBoard.

## ANE parser bug

ANE models describe their inputs and outputs as numbered planes. As of iOS
27.2.1, the HWX parser trusted the plane ID supplied by each `PlanarMap`
through property `0x581`, even though only values 0 through 3 were valid. It
then used that number as an index into temporary stack and heap tables. A much
larger ID could therefore make the parser read or overwrite 32-bit values
outside those tables.

Terminus arranges otherwise valid HWX graphs so those misplaced writes become
useful zero and unsigned-max kernel stores. It combines them with a normal
kernel copyout path to provide the read/write primitive below.

Apple fixed the issue in iOS 27.3 beta 1 (`24C5037i`) by rejecting plane IDs
above 3 before they reach the vulnerable code.

## Primitive

Terminus uses ANE operations to redirect a `host_statistics64` cache for
kernel reads and to compose kernel writes. It restores the affected cache
state before returning to the caller. H12 targets can keep an acknowledged
bulk session open for repeated operations. The public API is in
[krw.h](sources/krw/krw.h).

On iPad mini (A17 Pro), `iPad16,1`, and iPhone SE (2nd generation),
`iPhone12,8`, with build `24B156`, `krw_init` uses ANE to set up one Unix
socket. The kernel manages its receive queue. Terminus then waits for ANE
work to finish. Later `krw_kreadbuf` and `krw_kwritebuf`
calls use the socket without loading an ANE model. Each socket call accesses
at most eight bytes within one 16 KiB kernel page. Writes check the copied
bytes. If a step fails, they try to restore the original bytes. One public
write is limited to 1 MiB. The caller must supply a mapped kernel address.

For these targets, build with `ARCHS=arm64e`. `RUN TESTS` or `--auto` checks
a kernel read and an eight-byte write and restore, then makes 128 more reads
after ANE stops. In the main Terminus app the verified carrier stays live after
PASS so `SPRINGBOARD DEMO` can reuse the same KRW session without re-running
initialization or tearing down ANE. On non-socket profiles the default
`RUN TESTS` probe reads the kernel base twice and does not write kernel memory;
the destructive write/restore regression is opt-in with `--krw-write-proof`.
Profiles without the verified transient-zero store carrier (for example the
single-map `s6` iPhone15 builds) never prepare scratch or a read context with
`write64_max`. Their `RUN TESTS` pass validates the exact target profile,
KASLR slide, and pinned carrier layout with no kernel I/O, while all kernel
write and generic-read paths fail closed. `SPRINGBOARD DEMO`, `STOP BOUNCE`,
and `UPLOAD ICON` stay hidden until PASS.
`krw_deinit` restores the socket queue,
closes the sockets, and unlocks and unmaps the page when a caller releases the
session. Five earlier physical-device runs passed 50,000 reads and 2,500
write-and-restore cycles in total, with no reported operation or cleanup
failure. These five runs do not measure long-term reliability. The iPhone SE
socket route uses addresses verified in its exact kernelcache.

### How the stable carrier works

During `krw_init`, ANE finds the app's socket and the kernel address that
maps the same physical memory as one locked 16 KiB app page. The app puts a
synthetic `mbuf` header, the metadata for a socket message, on that page.
One ANE write points the kernel-owned receive queue's tail at this header.
Terminus then stops ANE.

For each chunk, the app sets the header's data address to a mapped kernel
address supplied by the caller. `recv(MSG_PEEK)` copies up to eight bytes
from that address; `send` copies up to eight bytes to it. Writes are read
back, with a restore attempt on failure. `krw_deinit` restores the queue,
closes the sockets, and unlocks and unmaps the page.

## Demo

The main Terminus app includes the SpringBoard RemoteCall flow. After `RUN
TESTS` reaches PASS, `SPRINGBOARD DEMO` uses the already-loaded exploit to find
SpringBoard and install the bouncing overlay. `UPLOAD ICON` picks an image from
Photos, stores a bounded 200x200 representation, and sends the bytes into
SpringBoard for `UIImage imageWithData:`; without a custom image the bundled
`revealer_squircle.png` is used. `STOP BOUNCE` enters a fresh RemoteCall
session, finds the tagged overlay window, hides it, removes its animations, and
detaches the image view. The standalone `Demo` app exposes the same overlay
path. Reboot before retrying if `Documents/bulk_session.open` survives a run.

Local validation for this revision covers the WSL cross-build, Mach-O chained
fixups and ad-hoc signature checks, packaged IPA contents, and static source
audits. It does not substitute for an Xcode or physical-device run.

## KASLR slide recovery

Terminus now recovers the slide from freed kernel-stack pages. A truncated
LZFSE `bvxn` stream makes a sandboxed compressed-file read return pages that
the decompressor did not initialize. The resolver grooms freed kernel stacks,
recognizes frame chains, and votes their saved return addresses against the
exact kernelcache. It publishes a slide only when the leading vote has at
least 12 distinct return addresses and twice the runner-up's support.

This is the repository's sole KASLR resolver. On a cold run, Terminus uses the
vendored `libgrabkernel2` path to download the current machine/build
kernelcache from Apple's firmware CDN and caches it under the app's Caches
directory. A bundled `kernelcache.<profile>` or `kernelcache` resource can be
used for offline runs. In either case the resolver checks the kernel UUID (or
the running `kern.version` when UUID access is restricted) and then checks the
static kernel base against the exact Terminus target profile.

The LZFSE disclosure is fixed in iOS 27.3. Terminus's supported 27.0 through
27.2.1 builds remain in range; a fixed build fails closed after the trigger
stops returning pages.

## Device support

Support is tied to an exact device and OS build, not an iOS version alone.

### Supported devices and versions

Every A13 through A20 Pro device on every affected iOS release (27.0 through
27.2.1) has exact-build offsets generated offline from its own firmware
kernelcache with the OffsetFinder2 `terminus_profile.py` tool. The generated
profiles live in `sources/krw/generated_profiles.inc` and compile directly into
`kProfiles` in `sources/krw/target_profile.m`; the app never downloads an IPSW
or runs the offset tool at runtime. It selects the exact machine/build row,
fetches that build's kernelcache for KASLR as before, and runs KRW. The same
device list is also exposed through `KRWSupportedDevices()` /
`KRWSupportedDeviceFind()`.

**Offset-generation credit:** the 235 precomputed exact-build profiles in
`sources/krw/generated_profiles.inc` were produced with
[OffsetFinder2](https://github.com/c22dev/OffsetFinder2) by
[Constantin Clerc (c22dev)](https://github.com/c22dev), used under GPL-3.0.
Terminus thanks c22dev for the tool and its `terminus_profile.py` generator.

Every supported device/version/build combination (235 profiles):

| Device | Identifier | Chip | iOS version | Build |
| --- | --- | --- | --- | --- |
| iPad (WiFi, 9th generation) | `iPad12,1` | A13 | 27.0 | `24A437` |
| iPad (WiFi, 9th generation) | `iPad12,1` | A13 | 27.0.1 | `24A446` |
| iPad (WiFi, 9th generation) | `iPad12,1` | A13 | 27.0 beta | `24A5355q` |
| iPad (WiFi, 9th generation) | `iPad12,1` | A13 | 27.2 | `24B119` |
| iPad (WiFi, 9th generation) | `iPad12,1` | A13 | 27.2.1 | `24B156` |
| iPad (Cellular, 9th generation) | `iPad12,2` | A13 | 27.0 | `24A437` |
| iPad (Cellular, 9th generation) | `iPad12,2` | A13 | 27.0.1 | `24A446` |
| iPad (Cellular, 9th generation) | `iPad12,2` | A13 | 27.0 beta | `24A5355q` |
| iPad (Cellular, 9th generation) | `iPad12,2` | A13 | 27.2 | `24B119` |
| iPad (Cellular, 9th generation) | `iPad12,2` | A13 | 27.2.1 | `24B156` |
| iPad Air 4 (WiFi) | `iPad13,1` | A14 | 27.0 | `24A437` |
| iPad Air 4 (WiFi) | `iPad13,1` | A14 | 27.0.1 | `24A446` |
| iPad Air 4 (WiFi) | `iPad13,1` | A14 | 27.0 beta | `24A5355q` |
| iPad Air 4 (WiFi) | `iPad13,1` | A14 | 27.2 | `24B119` |
| iPad Air 4 (WiFi) | `iPad13,1` | A14 | 27.2.1 | `24B156` |
| iPad (WiFi, 10th generation) | `iPad13,18` | A14 | 27.0 | `24A437` |
| iPad (WiFi, 10th generation) | `iPad13,18` | A14 | 27.0.1 | `24A446` |
| iPad (WiFi, 10th generation) | `iPad13,18` | A14 | 27.0 beta | `24A5355q` |
| iPad (WiFi, 10th generation) | `iPad13,18` | A14 | 27.2 | `24B119` |
| iPad (WiFi, 10th generation) | `iPad13,18` | A14 | 27.2.1 | `24B156` |
| iPad (Cellular, 10th generation) | `iPad13,19` | A14 | 27.0 | `24A437` |
| iPad (Cellular, 10th generation) | `iPad13,19` | A14 | 27.0.1 | `24A446` |
| iPad (Cellular, 10th generation) | `iPad13,19` | A14 | 27.0 beta | `24A5355q` |
| iPad (Cellular, 10th generation) | `iPad13,19` | A14 | 27.2 | `24B119` |
| iPad (Cellular, 10th generation) | `iPad13,19` | A14 | 27.2.1 | `24B156` |
| iPad Air 4 (Cellular) | `iPad13,2` | A14 | 27.0 | `24A437` |
| iPad Air 4 (Cellular) | `iPad13,2` | A14 | 27.0.1 | `24A446` |
| iPad Air 4 (Cellular) | `iPad13,2` | A14 | 27.0 beta | `24A5355q` |
| iPad Air 4 (Cellular) | `iPad13,2` | A14 | 27.2 | `24B119` |
| iPad Air 4 (Cellular) | `iPad13,2` | A14 | 27.2.1 | `24B156` |
| iPad mini 6 (WiFi) | `iPad14,1` | A15 | 27.0 | `24A437` |
| iPad mini 6 (WiFi) | `iPad14,1` | A15 | 27.0.1 | `24A446` |
| iPad mini 6 (WiFi) | `iPad14,1` | A15 | 27.0 beta | `24A5355q` |
| iPad mini 6 (WiFi) | `iPad14,1` | A15 | 27.2 | `24B119` |
| iPad mini 6 (WiFi) | `iPad14,1` | A15 | 27.2.1 | `24B156` |
| iPad mini 6 (Cellular) | `iPad14,2` | A15 | 27.0 | `24A437` |
| iPad mini 6 (Cellular) | `iPad14,2` | A15 | 27.0.1 | `24A446` |
| iPad mini 6 (Cellular) | `iPad14,2` | A15 | 27.0 beta | `24A5355q` |
| iPad mini 6 (Cellular) | `iPad14,2` | A15 | 27.2 | `24B119` |
| iPad mini 6 (Cellular) | `iPad14,2` | A15 | 27.2.1 | `24B156` |
| iPad (A16, WiFi) | `iPad15,7` | A16 | 27.0 | `24A437` |
| iPad (A16, WiFi) | `iPad15,7` | A16 | 27.0.1 | `24A446` |
| iPad (A16, WiFi) | `iPad15,7` | A16 | 27.0 beta | `24A5355q` |
| iPad (A16, WiFi) | `iPad15,7` | A16 | 27.2 | `24B119` |
| iPad (A16, WiFi) | `iPad15,7` | A16 | 27.2.1 | `24B156` |
| iPad (A16, Cellular) | `iPad15,8` | A16 | 27.0 | `24A437` |
| iPad (A16, Cellular) | `iPad15,8` | A16 | 27.0.1 | `24A446` |
| iPad (A16, Cellular) | `iPad15,8` | A16 | 27.0 beta | `24A5355q` |
| iPad (A16, Cellular) | `iPad15,8` | A16 | 27.2 | `24B119` |
| iPad (A16, Cellular) | `iPad15,8` | A16 | 27.2.1 | `24B156` |
| iPad mini (A17 Pro, WiFi) | `iPad16,1` | A17PRO | 27.0 | `24A437` |
| iPad mini (A17 Pro, WiFi) | `iPad16,1` | A17PRO | 27.0.1 | `24A446` |
| iPad mini (A17 Pro, WiFi) | `iPad16,1` | A17PRO | 27.0 beta | `24A5355q` |
| iPad mini (A17 Pro, WiFi) | `iPad16,1` | A17PRO | 27.2 | `24B119` |
| iPad mini (A17 Pro, WiFi) | `iPad16,1` | A17PRO | 27.2.1 | `24B156` |
| iPad mini (A17 Pro, Cellular) | `iPad16,2` | A17PRO | 27.0 | `24A437` |
| iPad mini (A17 Pro, Cellular) | `iPad16,2` | A17PRO | 27.0.1 | `24A446` |
| iPad mini (A17 Pro, Cellular) | `iPad16,2` | A17PRO | 27.0 beta | `24A5355q` |
| iPad mini (A17 Pro, Cellular) | `iPad16,2` | A17PRO | 27.2 | `24B119` |
| iPad mini (A17 Pro, Cellular) | `iPad16,2` | A17PRO | 27.2.1 | `24B156` |
| iPad mini (A20 Pro, WiFi) | `iPad19,1` | A20PRO | 27.2 | `24B8120` |
| iPad mini (A20 Pro, WiFi) | `iPad19,1` | A20PRO | 27.2.1 | `24B8156` |
| iPad mini (A20 Pro, Cellular) | `iPad19,2` | A20PRO | 27.2 | `24B8120` |
| iPad mini (A20 Pro, Cellular) | `iPad19,2` | A20PRO | 27.2.1 | `24B8156` |
| iPhone 11 | `iPhone12,1` | A13 | 27.0 | `24A437` |
| iPhone 11 | `iPhone12,1` | A13 | 27.0.1 | `24A446` |
| iPhone 11 | `iPhone12,1` | A13 | 27.0 beta | `24A5355q` |
| iPhone 11 | `iPhone12,1` | A13 | 27.2 | `24B119` |
| iPhone 11 | `iPhone12,1` | A13 | 27.2 | `24B120` |
| iPhone 11 | `iPhone12,1` | A13 | 27.2.1 | `24B156` |
| iPhone 11 Pro | `iPhone12,3` | A13 | 27.0 | `24A437` |
| iPhone 11 Pro | `iPhone12,3` | A13 | 27.0.1 | `24A446` |
| iPhone 11 Pro | `iPhone12,3` | A13 | 27.0 beta | `24A5355q` |
| iPhone 11 Pro | `iPhone12,3` | A13 | 27.2 | `24B119` |
| iPhone 11 Pro | `iPhone12,3` | A13 | 27.2.1 | `24B156` |
| iPhone 11 Pro Max | `iPhone12,5` | A13 | 27.0 | `24A437` |
| iPhone 11 Pro Max | `iPhone12,5` | A13 | 27.0.1 | `24A446` |
| iPhone 11 Pro Max | `iPhone12,5` | A13 | 27.0 beta | `24A5355q` |
| iPhone 11 Pro Max | `iPhone12,5` | A13 | 27.2 | `24B119` |
| iPhone 11 Pro Max | `iPhone12,5` | A13 | 27.2.1 | `24B156` |
| iPhone SE (2020) | `iPhone12,8` | A13 | 27.0 | `24A437` |
| iPhone SE (2020) | `iPhone12,8` | A13 | 27.0.1 | `24A446` |
| iPhone SE (2020) | `iPhone12,8` | A13 | 27.0 beta | `24A5355q` |
| iPhone SE (2020) | `iPhone12,8` | A13 | 27.2 | `24B119` |
| iPhone SE (2020) | `iPhone12,8` | A13 | 27.2.1 | `24B156` |
| iPhone 12 mini | `iPhone13,1` | A14 | 27.0 | `24A437` |
| iPhone 12 mini | `iPhone13,1` | A14 | 27.0.1 | `24A446` |
| iPhone 12 mini | `iPhone13,1` | A14 | 27.0 beta | `24A5355q` |
| iPhone 12 mini | `iPhone13,1` | A14 | 27.2 | `24B119` |
| iPhone 12 mini | `iPhone13,1` | A14 | 27.2.1 | `24B156` |
| iPhone 12 | `iPhone13,2` | A14 | 27.0 | `24A437` |
| iPhone 12 | `iPhone13,2` | A14 | 27.0.1 | `24A446` |
| iPhone 12 | `iPhone13,2` | A14 | 27.0 beta | `24A5355q` |
| iPhone 12 | `iPhone13,2` | A14 | 27.2 | `24B119` |
| iPhone 12 | `iPhone13,2` | A14 | 27.2.1 | `24B156` |
| iPhone 12 Pro | `iPhone13,3` | A14 | 27.0 | `24A437` |
| iPhone 12 Pro | `iPhone13,3` | A14 | 27.0.1 | `24A446` |
| iPhone 12 Pro | `iPhone13,3` | A14 | 27.0 beta | `24A5355q` |
| iPhone 12 Pro | `iPhone13,3` | A14 | 27.2 | `24B119` |
| iPhone 12 Pro | `iPhone13,3` | A14 | 27.2.1 | `24B156` |
| iPhone 12 Pro Max | `iPhone13,4` | A14 | 27.0 | `24A437` |
| iPhone 12 Pro Max | `iPhone13,4` | A14 | 27.0.1 | `24A446` |
| iPhone 12 Pro Max | `iPhone13,4` | A14 | 27.0 beta | `24A5355q` |
| iPhone 12 Pro Max | `iPhone13,4` | A14 | 27.2 | `24B119` |
| iPhone 12 Pro Max | `iPhone13,4` | A14 | 27.2.1 | `24B156` |
| iPhone 13 Pro | `iPhone14,2` | A15 | 27.0 | `24A437` |
| iPhone 13 Pro | `iPhone14,2` | A15 | 27.0.1 | `24A446` |
| iPhone 13 Pro | `iPhone14,2` | A15 | 27.0 beta | `24A5355q` |
| iPhone 13 Pro | `iPhone14,2` | A15 | 27.2 | `24B119` |
| iPhone 13 Pro | `iPhone14,2` | A15 | 27.2.1 | `24B156` |
| iPhone 13 Pro Max | `iPhone14,3` | A15 | 27.0 | `24A437` |
| iPhone 13 Pro Max | `iPhone14,3` | A15 | 27.0.1 | `24A446` |
| iPhone 13 Pro Max | `iPhone14,3` | A15 | 27.0 beta | `24A5355q` |
| iPhone 13 Pro Max | `iPhone14,3` | A15 | 27.2 | `24B119` |
| iPhone 13 Pro Max | `iPhone14,3` | A15 | 27.2.1 | `24B156` |
| iPhone 13 mini | `iPhone14,4` | A15 | 27.0 | `24A437` |
| iPhone 13 mini | `iPhone14,4` | A15 | 27.0.1 | `24A446` |
| iPhone 13 mini | `iPhone14,4` | A15 | 27.0 beta | `24A5355q` |
| iPhone 13 mini | `iPhone14,4` | A15 | 27.2 | `24B119` |
| iPhone 13 mini | `iPhone14,4` | A15 | 27.2.1 | `24B156` |
| iPhone 13 | `iPhone14,5` | A15 | 27.0 | `24A437` |
| iPhone 13 | `iPhone14,5` | A15 | 27.0.1 | `24A446` |
| iPhone 13 | `iPhone14,5` | A15 | 27.0 beta | `24A5355q` |
| iPhone 13 | `iPhone14,5` | A15 | 27.2 | `24B119` |
| iPhone 13 | `iPhone14,5` | A15 | 27.2.1 | `24B156` |
| iPhone SE (3rd generation) | `iPhone14,6` | A15 | 27.0 | `24A437` |
| iPhone SE (3rd generation) | `iPhone14,6` | A15 | 27.0.1 | `24A446` |
| iPhone SE (3rd generation) | `iPhone14,6` | A15 | 27.0 beta | `24A5355q` |
| iPhone SE (3rd generation) | `iPhone14,6` | A15 | 27.2 | `24B119` |
| iPhone SE (3rd generation) | `iPhone14,6` | A15 | 27.2.1 | `24B156` |
| iPhone 14 | `iPhone14,7` | A15 | 27.0 | `24A437` |
| iPhone 14 | `iPhone14,7` | A15 | 27.0.1 | `24A446` |
| iPhone 14 | `iPhone14,7` | A15 | 27.0 beta | `24A5355q` |
| iPhone 14 | `iPhone14,7` | A15 | 27.2 | `24B119` |
| iPhone 14 | `iPhone14,7` | A15 | 27.2.1 | `24B156` |
| iPhone 14 Plus | `iPhone14,8` | A15 | 27.0 | `24A437` |
| iPhone 14 Plus | `iPhone14,8` | A15 | 27.0.1 | `24A446` |
| iPhone 14 Plus | `iPhone14,8` | A15 | 27.0 beta | `24A5355q` |
| iPhone 14 Plus | `iPhone14,8` | A15 | 27.2 | `24B119` |
| iPhone 14 Plus | `iPhone14,8` | A15 | 27.2.1 | `24B156` |
| iPhone 14 Pro | `iPhone15,2` | A16 | 27.0 | `24A437` |
| iPhone 14 Pro | `iPhone15,2` | A16 | 27.0.1 | `24A446` |
| iPhone 14 Pro | `iPhone15,2` | A16 | 27.0 beta | `24A5355q` |
| iPhone 14 Pro | `iPhone15,2` | A16 | 27.2 | `24B119` |
| iPhone 14 Pro | `iPhone15,2` | A16 | 27.2.1 | `24B156` |
| iPhone 14 Pro Max | `iPhone15,3` | A16 | 27.0 | `24A437` |
| iPhone 14 Pro Max | `iPhone15,3` | A16 | 27.0.1 | `24A446` |
| iPhone 14 Pro Max | `iPhone15,3` | A16 | 27.0 beta | `24A5355q` |
| iPhone 14 Pro Max | `iPhone15,3` | A16 | 27.2 | `24B119` |
| iPhone 14 Pro Max | `iPhone15,3` | A16 | 27.2.1 | `24B156` |
| iPhone 15 | `iPhone15,4` | A16 | 27.0 | `24A437` |
| iPhone 15 | `iPhone15,4` | A16 | 27.0.1 | `24A446` |
| iPhone 15 | `iPhone15,4` | A16 | 27.0 beta | `24A5355q` |
| iPhone 15 | `iPhone15,4` | A16 | 27.2 | `24B119` |
| iPhone 15 | `iPhone15,4` | A16 | 27.2.1 | `24B156` |
| iPhone 15 Plus | `iPhone15,5` | A16 | 27.0 | `24A437` |
| iPhone 15 Plus | `iPhone15,5` | A16 | 27.0.1 | `24A446` |
| iPhone 15 Plus | `iPhone15,5` | A16 | 27.0 beta | `24A5355q` |
| iPhone 15 Plus | `iPhone15,5` | A16 | 27.2 | `24B119` |
| iPhone 15 Plus | `iPhone15,5` | A16 | 27.2.1 | `24B156` |
| iPhone 15 Pro | `iPhone16,1` | A17PRO | 27.0 | `24A437` |
| iPhone 15 Pro | `iPhone16,1` | A17PRO | 27.0.1 | `24A446` |
| iPhone 15 Pro | `iPhone16,1` | A17PRO | 27.0 beta | `24A5355q` |
| iPhone 15 Pro | `iPhone16,1` | A17PRO | 27.2 | `24B119` |
| iPhone 15 Pro | `iPhone16,1` | A17PRO | 27.2.1 | `24B156` |
| iPhone 15 Pro Max | `iPhone16,2` | A17PRO | 27.0 | `24A437` |
| iPhone 15 Pro Max | `iPhone16,2` | A17PRO | 27.0.1 | `24A446` |
| iPhone 15 Pro Max | `iPhone16,2` | A17PRO | 27.0 beta | `24A5355q` |
| iPhone 15 Pro Max | `iPhone16,2` | A17PRO | 27.2 | `24B119` |
| iPhone 15 Pro Max | `iPhone16,2` | A17PRO | 27.2.1 | `24B156` |
| iPhone 16 Pro | `iPhone17,1` | A18PRO | 27.0 | `24A437` |
| iPhone 16 Pro | `iPhone17,1` | A18PRO | 27.0.1 | `24A446` |
| iPhone 16 Pro | `iPhone17,1` | A18PRO | 27.0 beta | `24A5355q` |
| iPhone 16 Pro | `iPhone17,1` | A18PRO | 27.2 | `24B119` |
| iPhone 16 Pro | `iPhone17,1` | A18PRO | 27.2.1 | `24B156` |
| iPhone 16 Pro Max | `iPhone17,2` | A18PRO | 27.0 | `24A437` |
| iPhone 16 Pro Max | `iPhone17,2` | A18PRO | 27.0.1 | `24A446` |
| iPhone 16 Pro Max | `iPhone17,2` | A18PRO | 27.0 beta | `24A5355q` |
| iPhone 16 Pro Max | `iPhone17,2` | A18PRO | 27.2 | `24B119` |
| iPhone 16 Pro Max | `iPhone17,2` | A18PRO | 27.2.1 | `24B156` |
| iPhone 16 | `iPhone17,3` | A18 | 27.0 | `24A437` |
| iPhone 16 | `iPhone17,3` | A18 | 27.0.1 | `24A446` |
| iPhone 16 | `iPhone17,3` | A18 | 27.0 beta | `24A5355q` |
| iPhone 16 | `iPhone17,3` | A18 | 27.2 | `24B119` |
| iPhone 16 | `iPhone17,3` | A18 | 27.2.1 | `24B156` |
| iPhone 16 Plus | `iPhone17,4` | A18 | 27.0 | `24A437` |
| iPhone 16 Plus | `iPhone17,4` | A18 | 27.0.1 | `24A446` |
| iPhone 16 Plus | `iPhone17,4` | A18 | 27.0 beta | `24A5355q` |
| iPhone 16 Plus | `iPhone17,4` | A18 | 27.2 | `24B119` |
| iPhone 16 Plus | `iPhone17,4` | A18 | 27.2.1 | `24B156` |
| iPhone 16e | `iPhone17,5` | A18 | 27.0 | `24A437` |
| iPhone 16e | `iPhone17,5` | A18 | 27.0.1 | `24A446` |
| iPhone 16e | `iPhone17,5` | A18 | 27.0 beta | `24A5355q` |
| iPhone 16e | `iPhone17,5` | A18 | 27.2 | `24B119` |
| iPhone 16e | `iPhone17,5` | A18 | 27.2.1 | `24B156` |
| iPhone 17 Pro | `iPhone18,1` | A19PRO | 27.0 | `24A437` |
| iPhone 17 Pro | `iPhone18,1` | A19PRO | 27.0.1 | `24A446` |
| iPhone 17 Pro | `iPhone18,1` | A19PRO | 27.0 beta | `24A5355q` |
| iPhone 17 Pro | `iPhone18,1` | A19PRO | 27.2 | `24B119` |
| iPhone 17 Pro | `iPhone18,1` | A19PRO | 27.2.1 | `24B156` |
| iPhone 17 Pro Max | `iPhone18,2` | A19PRO | 27.0 | `24A437` |
| iPhone 17 Pro Max | `iPhone18,2` | A19PRO | 27.0.1 | `24A446` |
| iPhone 17 Pro Max | `iPhone18,2` | A19PRO | 27.0 beta | `24A5355q` |
| iPhone 17 Pro Max | `iPhone18,2` | A19PRO | 27.2 | `24B119` |
| iPhone 17 Pro Max | `iPhone18,2` | A19PRO | 27.2.1 | `24B156` |
| iPhone 17 | `iPhone18,3` | A19 | 27.0 | `24A437` |
| iPhone 17 | `iPhone18,3` | A19 | 27.0.1 | `24A446` |
| iPhone 17 | `iPhone18,3` | A19 | 27.0 beta | `24A5355q` |
| iPhone 17 | `iPhone18,3` | A19 | 27.2 | `24B119` |
| iPhone 17 | `iPhone18,3` | A19 | 27.2.1 | `24B156` |
| iPhone Air | `iPhone18,4` | A19PRO | 27.0 | `24A437` |
| iPhone Air | `iPhone18,4` | A19PRO | 27.0.1 | `24A446` |
| iPhone Air | `iPhone18,4` | A19PRO | 27.0 beta | `24A5355q` |
| iPhone Air | `iPhone18,4` | A19PRO | 27.2 | `24B119` |
| iPhone Air | `iPhone18,4` | A19PRO | 27.2.1 | `24B156` |
| iPhone 17e | `iPhone18,5` | A19 | 27.0 | `24A437` |
| iPhone 17e | `iPhone18,5` | A19 | 27.0.1 | `24A446` |
| iPhone 17e | `iPhone18,5` | A19 | 27.0 beta | `24A5355q` |
| iPhone 17e | `iPhone18,5` | A19 | 27.2 | `24B119` |
| iPhone 17e | `iPhone18,5` | A19 | 27.2.1 | `24B156` |
| iPhone 18 Pro | `iPhone19,2` | A20PRO | 27.0 | `24A437` |
| iPhone 18 Pro | `iPhone19,2` | A20PRO | 27.0.1 | `24A446` |
| iPhone 18 Pro | `iPhone19,2` | A20PRO | 27.2 | `24B119` |
| iPhone 18 Pro | `iPhone19,2` | A20PRO | 27.2.1 | `24B156` |
| iPhone 18 Pro Max (US) | `iPhone19,3` | A20PRO | 27.0 | `24A437` |
| iPhone 18 Pro Max (US) | `iPhone19,3` | A20PRO | 27.0.1 | `24A446` |
| iPhone 18 Pro Max (US) | `iPhone19,3` | A20PRO | 27.2 | `24B119` |
| iPhone 18 Pro Max (US) | `iPhone19,3` | A20PRO | 27.2.1 | `24B156` |
| iPhone Duo | `iPhone19,4` | A20PRO | 27.1 | `24A94425` |
| iPhone Duo | `iPhone19,4` | A20PRO | 27.2 | `24B91020` |
| iPhone Duo | `iPhone19,4` | A20PRO | 27.2.1 | `24B91034` |
| iPhone 18 Pro Max | `iPhone19,7` | A20PRO | 27.0 | `24A437` |
| iPhone 18 Pro Max | `iPhone19,7` | A20PRO | 27.0.1 | `24A446` |
| iPhone 18 Pro Max | `iPhone19,7` | A20PRO | 27.2 | `24B119` |
| iPhone 18 Pro Max | `iPhone19,7` | A20PRO | 27.2.1 | `24B156` |

The table also includes the 27.0 beta seed build `24A5355q` (every A13 through A20 Pro device) and the alternate 27.2 iPhone 11 build `24B120`.

Bringing up a target means deriving its kernel addresses, scratch and copyout
layout, ANE subtype and plane geometry, then adapting native HWX carriers and
validating their reads, writes and cleanup on hardware. Derivation records are
kept in [device_profiles](device_profiles/), with the supporting profile and
model-building helpers in [tools](tools/).

Those details can differ between devices on the same release and between
builds for the same device. Model admission varies as well: some targets load
precompiled carriers directly, while others require a compiler-created clone.
Profiles and models are never assumed portable, and unknown combinations fail
before ANE initialization.

The `iPhone19,2` / `24A446` profile is runtime-validated on iPhone 18 Pro. Its
`arm64e.x1` kernel layout, H18 carrier planes, scratch window, standard kernel
I/O proof and acknowledged bulk session were all verified on the exact build.

## Credits

- [0xjohnny](https://x.com/0xjohnny) for developing the ANE kernel exploit.
- [@ecc521](https://x.com/ecc521) for the freed-page KASLR slide resolver.
- [forcequit](https://x.com/forcequitOS) for the RemoteCall work.
- [htrowii](https://x.com/htrowii) for ANE research that helped exploit the
  bug.
- [weezerOSINT](https://x.com/weezerOSINT) for facilitating the team effort
  and creating [Zword](https://github.com/sai2fast/zword), used for high-speed
  reverse engineering.
- DeepSeek V4.1 Flash 1214 for the offline offset-profile generation pipeline,
  the precomputed device/version matrix, demo static-profile routing, and
  static audits.
- \*sea_dev why did u use ai??? BECAUSE I AINT ADDING BY HAND I COULD IF I HAD TIME

### Additional credits

- [libgrabkernel2](https://github.com/alfiecg24/libgrabkernel2) by
  [Alfie CG](https://github.com/alfiecg24) for exact-build kernelcache
  downloading.
- [XPF](https://github.com/opa334/XPF) by opa334.
- [darksword-kexploit-fun](https://github.com/wh1te4ever/darksword-kexploit-fun)
  by wh1te4ever.
- [Dopamine](https://github.com/opa334/Dopamine) by opa334.
- [libkrw](https://github.com/Siguza/libkrw) by Siguza.
- [OffsetFinder2](https://github.com/c22dev/OffsetFinder2) by Constantin Clerc
  ([c22dev](https://github.com/c22dev)), GPL-3.0, for the offline target-offset
  generator (`terminus_profile.py`) used to produce all 191 precomputed
  profiles in `sources/krw/generated_profiles.inc`. OffsetFinder2 credits
  Revealer-team, 0xjohnny, and freedomtan/coreml_to_ane_hwx.

## License

Terminus is licensed under the GNU General Public License 3.0, with exceptions to [Dopamine](https://github.com/opa334/Dopamine) and any **open-source, MIT licensed** forks derived from Dopamine.
