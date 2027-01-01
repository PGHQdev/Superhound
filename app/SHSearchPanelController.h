#import <AppKit/AppKit.h>
#import "SHQueryController.h"
#import "SHUsage.h"
#import "SHEmoji.h"
#import "SHClipboard.h"
// A pasteboard type on each copy Superhound makes, so the clipboard history can name Superhound as the source.
extern NSString *const SHOwnCopyType;
@interface SHSearchPanelController : NSWindowController
// action: open, reveal, openWith, trash, or type; see SHResultActions.
@property(nonatomic,copy) void (^openResult)(NSDictionary *result,NSString *action,NSURL *application);
@property(nonatomic,strong) SHUsage *usage;
@property(nonatomic,strong) SHEmoji *emoji;
@property(nonatomic,strong) SHClipboard *clipboard;
// NO shows the Become a Supporter link and the weekly reminder; enterLicense runs when the user clicks the link.
@property(nonatomic) BOOL licensed;
@property(nonatomic,copy) void (^enterLicense)(void);
// A newer version shows an UPDATE TO link in the footer; installUpdate runs when the user clicks it.
@property(nonatomic,copy) NSString *update;
@property(nonatomic,copy) void (^installUpdate)(void);
// The menu bar menu; the logo and name in the footer open it.
@property(nonatomic,strong) NSMenu *appMenu;
// The Feedback submenu of that menu; the Feedback link in the footer opens it.
@property(nonatomic,strong) NSMenu *feedbackMenu;
- (instancetype)initWithQueries:(SHQueryController *)queries;
- (void)toggle;
// Shows the panel with the clipboard history only; Return pastes into the app that was in front.
- (void)toggleHistory;
// YES while a search location is still indexing, so a query without matches says that more can come.
@property(nonatomic) BOOL indexing;
- (void)updateSnapshot:(SHSearchSnapshot *)snapshot status:(NSString *)status;
- (void)showError:(NSString *)error;
@end
