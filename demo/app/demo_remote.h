#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Runs the RemoteCall overlay against SpringBoard using the KRW session that
/// is already active in this process. Stage values match rc_run(): 0 finding
/// SpringBoard, 1 session established, 2/3 overlay phases.
FOUNDATION_EXPORT BOOL DemoRemoteCallUsingExistingSession(
    NSData * _Nullable iconData,
    void (^ _Nullable progress)(NSInteger stage),
    NSString * _Nullable * _Nullable errorMessage);

/// Hides the overlay installed by DemoRemoteCallUsingExistingSession and stops
/// its bounce animations, still using the live KRW session.
FOUNDATION_EXPORT BOOL DemoRemoteStopUsingExistingSession(
    void (^ _Nullable progress)(NSInteger stage),
    NSString * _Nullable * _Nullable errorMessage);

NS_ASSUME_NONNULL_END
