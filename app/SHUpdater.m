#import "SHUpdater.h"
@implementation SHUpdater {NSURLSession *_session;NSTimer *_timer;SecRequirementRef _requirement;}
static void Tell(NSString *title,NSString *text){[NSApp activateIgnoringOtherApps:YES];NSAlert *alert=NSAlert.new;alert.messageText=title;alert.informativeText=text;[alert runModal];}
BOOL SHRelaunch(NSURL *url) {
 // A shell waits until this process ends, then opens the app at the same path.
 NSTask *task=NSTask.new;task.executableURL=[NSURL fileURLWithPath:@"/bin/sh"];task.arguments=@[@"-c",@"while /bin/kill -0 \"$0\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$1\"",[NSString stringWithFormat:@"%d",NSProcessInfo.processInfo.processIdentifier],url.path];
 if(![task launchAndReturnError:nil])return NO;[NSApp terminate:nil];return YES;
}
static NSString *Version(void){return NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"]?:@"";}
// The part of Markdown that release-notes.md uses: ## headings, - items, and bold text.
static NSAttributedString *Styled(NSString *markdown) {
 NSMutableAttributedString *all=NSMutableAttributedString.new;NSAttributedStringMarkdownParsingOptions *options=NSAttributedStringMarkdownParsingOptions.new;options.interpretedSyntax=NSAttributedStringMarkdownInterpretedSyntaxInlineOnlyPreservingWhitespace;
 for(NSString *line in [markdown componentsSeparatedByString:@"\n"]){
  if(!line.length)continue;BOOL heading=[line hasPrefix:@"## "],item=[line hasPrefix:@"- "];NSString *text=heading?[line substringFromIndex:3]:item?[@"•\t" stringByAppendingString:[line substringFromIndex:2]]:line;
  NSMutableAttributedString *part=[[NSMutableAttributedString alloc] initWithMarkdownString:text options:options baseURL:nil error:nil]?:[[NSMutableAttributedString alloc] initWithString:text];
  if(all.length)[all.mutableString appendString:@"\n"];NSRange range=NSMakeRange(0,part.length);
  NSMutableParagraphStyle *style=NSMutableParagraphStyle.new;style.paragraphSpacing=6;if(item){style.headIndent=14;style.tabStops=@[[[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentNatural location:14 options:@{}]];}
  [part addAttributes:@{NSFontAttributeName:heading?[NSFont boldSystemFontOfSize:13]:[NSFont systemFontOfSize:12],NSForegroundColorAttributeName:NSColor.labelColor,NSParagraphStyleAttributeName:style} range:range];
  [part enumerateAttribute:NSInlinePresentationIntentAttributeName inRange:range options:0 usingBlock:^(NSNumber *intent,NSRange r,BOOL *stop){(void)stop;if(intent.unsignedIntegerValue&NSInlinePresentationIntentStronglyEmphasized)[part addAttribute:NSFontAttributeName value:[NSFont boldSystemFontOfSize:12] range:r];}];
  [all appendAttributedString:part];
 }
 return all;
}
// As tall as the notes, up to 240 points; longer notes scroll.
static NSView *NotesView(NSString *markdown) {
 NSTextView *text=[[NSTextView alloc] initWithFrame:NSMakeRect(0,0,400,0)];text.editable=NO;text.drawsBackground=NO;text.textContainerInset=NSMakeSize(4,8);[text.textStorage setAttributedString:Styled(markdown)];
 [text.layoutManager ensureLayoutForTextContainer:text.textContainer];CGFloat height=ceil(NSHeight([text.layoutManager usedRectForTextContainer:text.textContainer]))+16;text.frame=NSMakeRect(0,0,400,height);
 NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,0,400,MIN(height,240))];scroll.documentView=text;scroll.hasVerticalScroller=height>240;scroll.drawsBackground=NO;scroll.accessibilityIdentifier=@"superhound.updated.notes";return scroll;
}
- (instancetype)init {
 if((self=[super init])){
  NSURLSessionConfiguration *configuration=NSURLSessionConfiguration.ephemeralSessionConfiguration;configuration.timeoutIntervalForRequest=30;configuration.timeoutIntervalForResource=600;_session=[NSURLSession sessionWithConfiguration:configuration];
  [NSUserDefaults.standardUserDefaults registerDefaults:@{@"updateCheckAutomatically":@YES}];
  // An update must meet this build's own designated requirement, which names the Superhound certificate. An ad-hoc requirement names one code hash, so it cannot match a new build.
  SecCodeRef running=NULL;SecStaticCodeRef code=NULL;CFDictionaryRef info=NULL;
  if(SecCodeCopySelf(kSecCSDefaultFlags,&running)==errSecSuccess && SecCodeCopyStaticCode(running,kSecCSDefaultFlags,&code)==errSecSuccess && SecCodeCopySigningInformation(code,kSecCSSigningInformation,&info)==errSecSuccess && [((__bridge NSDictionary *)info)[(id)kSecCodeInfoCertificates] count])SecCodeCopyDesignatedRequirement(code,kSecCSDefaultFlags,&_requirement);
  if(info)CFRelease(info);if(code)CFRelease(code);if(running)CFRelease(running);
 }
 return self;
}
- (void)dealloc {if(_requirement)CFRelease(_requirement);}
- (BOOL)supported {return _requirement!=NULL;}
- (BOOL)automatic {return [NSUserDefaults.standardUserDefaults boolForKey:@"updateCheckAutomatically"];}
- (void)setAutomatic:(BOOL)automatic {[NSUserDefaults.standardUserDefaults setBool:automatic forKey:@"updateCheckAutomatically"];}
// A check 60 s after launch, then each hour; each one asks the server only when the last answer is a day old.
- (void)start {
 if(!self.supported)return;__weak typeof(self) weak=self;
 _timer=[NSTimer scheduledTimerWithTimeInterval:3600 repeats:YES block:^(NSTimer *timer){(void)timer;[weak checkIfDue];}];_timer.tolerance=600;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,60*NSEC_PER_SEC),dispatch_get_main_queue(),^{[weak checkIfDue];});
}
- (void)checkIfDue {if(self.automatic && !_busy && SHUpdateDue([NSUserDefaults.standardUserDefaults objectForKey:@"updateCheckedAt"],NSDate.date))[self fetch:NO];}
- (void)check {
 if(!self.supported){Tell(NSLocalizedString(@"This copy cannot update itself",nil),NSLocalizedString(@"This copy of Superhound was built from source. To update it, pull the latest code, then run the build and install commands again.",nil));return;}
 if(!_busy)[self fetch:YES];
}
- (void)setBusy:(BOOL)busy {_busy=busy;if(self.changed)self.changed();}
- (void)fetch:(BOOL)manual {
 NSString *server=[NSUserDefaults.standardUserDefaults stringForKey:@"licenseServer"]?:@"https://superhound.app";NSURL *url=[NSURL URLWithString:[server stringByAppendingString:@"/api/latest"]];
 if(!url){if(manual)Tell(NSLocalizedString(@"Superhound could not check for updates",nil),[NSString stringWithFormat:NSLocalizedString(@"The server address %@ is not valid.",@"The argument is a web address"),server]);return;}
 self.busy=YES;
 [[_session dataTaskWithURL:url completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){
  NSInteger status=[response isKindOfClass:NSHTTPURLResponse.class]?((NSHTTPURLResponse *)response).statusCode:0;SHRelease *latest=status==200?[SHRelease releaseWithJSON:data]:nil;
  dispatch_async(dispatch_get_main_queue(),^{
   if(latest)[NSUserDefaults.standardUserDefaults setObject:NSDate.date forKey:@"updateCheckedAt"];
   if(latest)self->_latest=latest.build>[NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"] integerValue]?latest:nil;
   self.busy=NO;if(!manual)return;
   if(self->_latest)[self install];
   else if(!latest)Tell(NSLocalizedString(@"Superhound could not check for updates",nil),error?error.localizedDescription:NSLocalizedString(@"superhound.app sent an answer that Superhound cannot read. Try again later.",nil));
   else Tell(NSLocalizedString(@"Superhound is up to date",nil),[NSString stringWithFormat:NSLocalizedString(@"Version %@ is the latest version.",@"The argument is a version number such as 0.4.0"),Version()]);
  });
 }] resume];
}
- (void)install {
 SHRelease *release=_latest;if(!release || _busy)return;
 [NSApp activateIgnoringOtherApps:YES];NSAlert *alert=NSAlert.new;alert.messageText=[NSString stringWithFormat:NSLocalizedString(@"Superhound %@ is available",@"The argument is a version number such as 0.5.0"),release.version];
 alert.informativeText=[NSString stringWithFormat:NSLocalizedString(@"You have version %@. Superhound downloads the update, checks its signature, and opens again.",@"The argument is the installed version number"),Version()];
 [alert addButtonWithTitle:NSLocalizedString(@"Install and Relaunch",@"Alert button")];[alert addButtonWithTitle:NSLocalizedString(@"Later",@"Alert button: ask again later")];[alert addButtonWithTitle:NSLocalizedString(@"Release Notes",@"Alert button that opens the release notes web page")];
 NSModalResponse response=[alert runModal];if(response==NSAlertThirdButtonReturn)[NSWorkspace.sharedWorkspace openURL:release.notes];if(response!=NSAlertFirstButtonReturn)return;
 self.busy=YES;SecRequirementRef requirement=(SecRequirementRef)CFRetain(_requirement);NSURL *installed=NSBundle.mainBundle.bundleURL;
 [[_session downloadTaskWithURL:release.url completionHandler:^(NSURL *location,NSURLResponse *answer,NSError *error){
  // The downloaded file is deleted when this block returns, so the install runs here, off the main thread.
  NSInteger status=[answer isKindOfClass:NSHTTPURLResponse.class]?((NSHTTPURLResponse *)answer).statusCode:0;
  NSString *message=error?[NSString stringWithFormat:NSLocalizedString(@"The download failed. %@",@"The argument is the system network error text"),error.localizedDescription]:status!=200?[NSString stringWithFormat:NSLocalizedString(@"The download failed with error %ld.",@"The argument is an HTTP status code such as 404"),(long)status]:SHUpdateInstall(location,release,installed,requirement);
  CFRelease(requirement);
  dispatch_async(dispatch_get_main_queue(),^{
   self.busy=NO;if(message){Tell(NSLocalizedString(@"Superhound is not updated",nil),message);return;}
   if(!SHRelaunch(installed))Tell(NSLocalizedString(@"Superhound is updated",nil),NSLocalizedString(@"Quit Superhound and open it again to use the new version.",nil));
  });
 }] resume];
}
- (BOOL)finished {
 NSUserDefaults *d=NSUserDefaults.standardUserDefaults;NSInteger build=[NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"] integerValue];
 BOOL finished=SHUpdateFinished([d integerForKey:@"launchedBuild"],build,[d boolForKey:@"setupShown"]);[d setInteger:build forKey:@"launchedBuild"];return finished;
}
- (void)showFinished {
 NSString *notes=SHReleaseNotes([NSString stringWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"release-notes" withExtension:@"md"] encoding:NSUTF8StringEncoding error:nil],Version());
 [NSApp activateIgnoringOtherApps:YES];NSAlert *alert=NSAlert.new;alert.messageText=NSLocalizedString(@"Superhound is updated",nil);alert.informativeText=[NSString stringWithFormat:NSLocalizedString(@"You now have version %@.",@"Text of the message after an update; the argument is a version number such as 0.5.0"),Version()];
 if(notes)alert.accessoryView=NotesView(notes);[alert runModal];
}
@end
