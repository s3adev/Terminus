#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Runs the RemoteCall overlay demo against SpringBoard.
/// stage 0 = finding SpringBoard, 1 = session established (calls starting).
/// Returns 0 on success.
int rc_run(void (^ _Nullable progress)(NSInteger stage));

/// Same as rc_run, but sends the supplied image bytes into SpringBoard instead
/// of loading an image path from the target's sandbox. nil keeps the SF Symbol.
int rc_run_with_icon(NSData * _Nullable iconData,
                     void (^ _Nullable progress)(NSInteger stage));

/// Hides the tagged overlay previously installed by rc_run and removes its
/// bounce animations. Returns 0 on success.
int rc_stop(void (^ _Nullable progress)(NSInteger stage));
BOOL rc_session_unsafe(void);

NS_ASSUME_NONNULL_END
