#import <AppKit/AppKit.h>
@interface SHResultActions : NSObject
// action: open, reveal, openWith (application is the app to open with), trash, paste (a ⌘V key press in the app in front),
// or type (insert result[@"copy"] into the app whose process ID is result[@"pid"] via a transient ⌘V paste, restoring the clipboard).
// A result of type "url" or "web" opens its url in the default browser for any action.
+ (void)perform:(NSString *)action result:(NSDictionary *)result application:(NSURL *)application completion:(void (^)(NSString *error))completion;
// YES for a pasteboard changeCount produced by Superhound's transient emoji paste or its restore, so clipboard history skips it.
+ (BOOL)isSyntheticPasteboardChange:(NSInteger)changeCount;
@end
