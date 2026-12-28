#import <Foundation/Foundation.h>

#import "krw.h"
#import "duo_worker_io.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT BOOL krw_duo_remotecall_milestone_is_supported(void);

// A failed worker request must not fall back to controller-local kernel I/O.
FOUNDATION_EXPORT BOOL krw_duo_attach_worker_io(
    RCDuoWorkerIO *io, NSError **error);
FOUNDATION_EXPORT void krw_duo_detach_worker_io(void);
FOUNDATION_EXPORT BOOL krw_duo_worker_io_quarantined(void);

FOUNDATION_EXPORT BOOL krw_duo_remote_call(
    void (^ _Nullable progress)(NSInteger stage),
    krw_log_block_t _Nullable logger,
    NSError **error);

/// Same overlay, but sends the supplied icon image bytes into SpringBoard.
FOUNDATION_EXPORT BOOL krw_duo_remote_call_with_icon(
    NSData * _Nullable iconData,
    void (^ _Nullable progress)(NSInteger stage),
    krw_log_block_t _Nullable logger,
    NSError **error);

/// Hides the tagged overlay window and removes its bounce animations.
FOUNDATION_EXPORT BOOL krw_duo_remote_stop(
    void (^ _Nullable progress)(NSInteger stage),
    krw_log_block_t _Nullable logger,
    NSError **error);

// Runs only the cross-process getpid call and restores the target. It does
// not create the visual overlay. `remotePID` receives SpringBoard's PID.
FOUNDATION_EXPORT BOOL krw_duo_getpid(
    pid_t *remotePID,
    krw_log_block_t _Nullable logger,
    NSError **error);

NS_ASSUME_NONNULL_END
