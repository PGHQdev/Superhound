#import "SHAppDelegate.h"
#import "SHLibrary.h"
#import "SHHotKey.h"
#import "SHSettingsController.h"
#import "SHWelcomeController.h"
#import "SHSearchPanelController.h"
#import "SHResultActions.h"
#import "SHMetrics.h"
#import "SHClipboard.h"
#import "SHActivation.h"
#import "SHUpdater.h"
#import "SHSpotlight.h"
#import <Carbon/Carbon.h>
#import <ServiceManagement/ServiceManagement.h>
@implementation SHAppDelegate {
 NSStatusItem *_statusItem;SHLibrary *_library;SHHotKey *_hotKey,*_historyKey;SHSettingsController *_settings;SHWelcomeController *_welcome;SHSearchPanelController *_panel;SHClipboard *_clipboard;NSInteger _pasteboardCount;NSTimer *_pasteboardTimer;SHLicense *_license;SHActivation *_activation;SHUpdater *_updater;BOOL _uninstalled;
}
// The public half of the key that superhound.app signs activations with.
static NSString *const LicensePublicKey=@"BB1mBfflJqWXPJerDDR+MLSwGOCcP/HFGM8f+HPNMfzveASmPB5nxJDLeVq75oJGlcI+vaNjTXAJLArVLjLUFi4=";
// The license exists before launch ends, because a superhound://activate link can launch the app.
- (void)applicationWillFinishLaunching:(NSNotification *)notification {
 (void)notification;NSURL *base=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
 _license=[[SHLicense alloc] initWithURL:[base URLByAppendingPathComponent:@"Superhound/license.plist"] publicKey:[[NSData alloc] initWithBase64EncodedString:LicensePublicKey options:0] device:SHLicenseDevice(SHHardwareUUID())];_activation=[[SHActivation alloc] initWithLicense:_license];
 [NSAppleEventManager.sharedAppleEventManager setEventHandler:self andSelector:@selector(openURLEvent:reply:) forEventClass:kInternetEventClass andEventID:kAEGetURL];
}
- (void)openURLEvent:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
 (void)reply;NSString *text=[event paramDescriptorForKeyword:keyDirectObject].stringValue;NSURL *url=text?[NSURL URLWithString:text]:nil;
 if(url)dispatch_async(dispatch_get_main_queue(),^{[self->_activation openURL:url];});
}
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
 (void)notification;double launched=SHTime();
 NSURL *base=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
 NSURL *state=[base URLByAppendingPathComponent:@"Superhound" isDirectory:YES];
 _library=[[SHLibrary alloc] initWithStateURL:state];
 _hotKey=[[SHHotKey alloc] initWithName:@"shortcut" identifier:1 code:kVK_Space modifiers:cmdKey label:@"⌘Space" menu:NSLocalizedString(@"Search",@"Menu bar menu item that opens the search panel; keep it short")];[_hotKey registerSaved];
 // The last quit gave ⌘Space back to Spotlight, so this launch takes it again.
 if([NSUserDefaults.standardUserDefaults boolForKey:@"spotlightReturned"]){[NSUserDefaults.standardUserDefaults removeObjectForKey:@"spotlightReturned"];if(_hotKey.spotlightConflict)[SHHotKey setSpotlightEnabled:NO];}
 _historyKey=[[SHHotKey alloc] initWithName:@"historyShortcut" identifier:2 code:kVK_ANSI_V modifiers:cmdKey|optionKey label:@"⌥⌘V" menu:NSLocalizedString(@"Clipboard History",@"Menu bar menu item that opens the clipboard history; keep it short")];[_historyKey registerSaved];
 _panel=[[SHSearchPanelController alloc] initWithQueries:SHQueryController.new];_panel.emoji=[[SHEmoji alloc] initWithURL:[NSBundle.mainBundle URLForResource:@"emoji" withExtension:@"tsv"]];_panel.usage=[[SHUsage alloc] initWithURL:[state URLByAppendingPathComponent:@"usage.plist"]];_settings=[[SHSettingsController alloc] initWithLibrary:_library hotKey:_hotKey historyKey:_historyKey];_welcome=[[SHWelcomeController alloc] initWithLibrary:_library hotKey:_hotKey historyKey:_historyKey];
 _panel.licensed=_license.licensed;
 _clipboard=[[SHClipboard alloc] initWithURL:[state URLByAppendingPathComponent:@"clipboard.plist"]];_panel.clipboard=_clipboard;_pasteboardCount=NSPasteboard.generalPasteboard.changeCount;
 __weak typeof(self) weak=self;
 _activation.changed=^{SHAppDelegate *self=weak;if(self)self->_panel.licensed=self->_license.licensed;};_panel.enterLicense=^{SHAppDelegate *self=weak;[self->_activation enterKey:nil];};
 _updater=SHUpdater.new;_updater.changed=^{SHAppDelegate *self=weak;if(self)self->_panel.update=self->_updater.busy?nil:self->_updater.latest.version;};_panel.installUpdate=^{SHAppDelegate *self=weak;[self->_updater install];};
 _welcome.openSearch=^{[weak search:nil];};_hotKey.invoked=^{[weak search:nil];};_historyKey.invoked=^{[weak history:nil];};_hotKey.other=_historyKey;_historyKey.other=_hotKey;
 // macOS sends no notice when the pasteboard changes, so its change count is read twice a second.
 _pasteboardTimer=[NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer){(void)timer;[weak readPasteboard];}];_pasteboardTimer.tolerance=0.25;
 _panel.openResult=^(NSDictionary *result,NSString *action,NSURL *application){[SHResultActions perform:action result:result application:application completion:^(NSString *error){SHAppDelegate *self=weak;if(error){[self->_panel showError:error];if(![@[@"command",@"clipboard",@"emoji",@"url",@"web"] containsObject:result[@"type"]])[self->_library refresh];}else if(![@[@"paste",@"trash",@"type"] containsObject:action])[self->_welcome resultOpened];}];};
 _library.updated=^(SHSearchSnapshot *snapshot,NSArray<NSDictionary *> *roots,NSString *message){
  SHAppDelegate *self=weak;if(!self)return;
  // The item count is shown in Settings; the panel shows only indexing and coverage notes.
  NSUInteger indexing=0,unavailable=0;for(NSDictionary *r in roots){if([r[@"state"] isEqual:@"Indexing"])indexing++;else if(![r[@"state"] isEqual:@"Ready"] && ![r[@"state"] hasPrefix:@"Covered by"])unavailable++;}
  [self->_settings updateRoots:roots message:[NSString stringWithFormat:NSLocalizedString(@"%@ searchable items. %@",@"Status line in Settings; the first argument is a number of items, the second is a status sentence"),[NSNumberFormatter localizedStringFromNumber:@(snapshot.count) numberStyle:NSNumberFormatterDecimalStyle],message]];
  NSString *status=indexing?(indexing==1?NSLocalizedString(@"Indexing 1 location",@"Note at the right of the search panel; keep it short"):[NSString stringWithFormat:NSLocalizedString(@"Indexing %@ locations",@"Note at the right of the search panel; the argument is a number above 1; keep it short"),[NSNumberFormatter localizedStringFromNumber:@(indexing) numberStyle:NSNumberFormatterDecimalStyle]]):unavailable?NSLocalizedString(@"Check Settings for coverage",@"Note at the right of the search panel when a search location is unavailable; keep it short"):@"";
  [self->_welcome updateRoots:roots count:snapshot.count indexing:indexing>0];self->_panel.indexing=indexing>0;[self->_panel updateSnapshot:snapshot status:status];
 };
 NSMenu *menu=NSMenu.new;[menu addItemWithTitle:NSLocalizedString(@"Update",@"Menu bar menu item; shown only when an update is ready") action:@selector(installUpdate:) keyEquivalent:@""];[menu addItemWithTitle:NSLocalizedString(@"Search",@"Menu bar menu item that opens the search panel; keep it short") action:@selector(search:) keyEquivalent:@""];[menu addItemWithTitle:NSLocalizedString(@"Clipboard History",@"Menu bar menu item that opens the clipboard history; keep it short") action:@selector(history:) keyEquivalent:@""];[menu addItemWithTitle:NSLocalizedString(@"Welcome…",@"Menu bar menu item that opens the Welcome window; keep it short") action:@selector(welcome:) keyEquivalent:@""];[menu addItemWithTitle:NSLocalizedString(@"Settings…",@"Menu bar menu item; keep it short") action:@selector(settings:) keyEquivalent:@","];[menu addItemWithTitle:NSLocalizedString(@"Refresh Catalog",@"Menu item and Settings button: scan the search locations again") action:@selector(refresh:) keyEquivalent:@""];[menu addItemWithTitle:NSLocalizedString(@"Clear Clipboard History",@"Menu bar menu item; keep it short") action:@selector(clearHistory:) keyEquivalent:@""];[menu addItemWithTitle:NSLocalizedString(@"Open at Login",@"Menu bar menu item with a check mark: start Superhound when the user logs in") action:@selector(loginItem:) keyEquivalent:@""];[menu addItemWithTitle:NSLocalizedString(@"Enter License…",@"Menu bar menu item; keep it short") action:@selector(license:) keyEquivalent:@""];[menu addItem:NSMenuItem.separatorItem];[menu addItemWithTitle:NSLocalizedString(@"About Superhound",@"Menu bar menu item; keep it short") action:@selector(about:) keyEquivalent:@""];[menu addItemWithTitle:NSLocalizedString(@"Check for Updates…",@"Menu bar menu item; keep it short") action:@selector(checkUpdates:) keyEquivalent:@""];[menu addItemWithTitle:NSLocalizedString(@"Check for Updates Automatically",@"Menu bar menu item with a check mark") action:@selector(automaticUpdates:) keyEquivalent:@""];[menu addItem:NSMenuItem.separatorItem];[menu addItemWithTitle:NSLocalizedString(@"Uninstall Superhound…",@"Menu bar menu item; keep it short") action:@selector(uninstall:) keyEquivalent:@""];[menu addItemWithTitle:NSLocalizedString(@"Quit Superhound",@"Menu bar menu item; keep it short") action:@selector(terminate:) keyEquivalent:@"q"];
 NSMenu *feedback=NSMenu.new;[feedback addItemWithTitle:NSLocalizedString(@"Write a Review…",@"Feedback menu item; it opens a form on superhound.app") action:@selector(feedback:) keyEquivalent:@""].representedObject=@"review";[feedback addItemWithTitle:NSLocalizedString(@"Request a Feature…",@"Feedback menu item; it opens a form on superhound.app") action:@selector(feedback:) keyEquivalent:@""].representedObject=@"feature";[feedback addItemWithTitle:NSLocalizedString(@"Report a Problem…",@"Feedback menu item; it opens a form on superhound.app") action:@selector(feedback:) keyEquivalent:@""].representedObject=@"problem";
 for(NSMenuItem *item in feedback.itemArray)item.target=self;[menu insertItemWithTitle:NSLocalizedString(@"Feedback",@"Link in the panel footer and menu bar menu item with a submenu; keep it short") action:nil keyEquivalent:@"" atIndex:[menu indexOfItemWithTarget:nil andAction:@selector(about:)]].submenu=feedback;_panel.feedbackMenu=feedback;
 for(NSMenuItem *item in menu.itemArray)if(item.action && item.action!=@selector(terminate:))item.target=self;_panel.appMenu=menu;
 _statusItem=[NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
 // The hound template takes the menu bar's color in light and dark mode.
 NSImage *hound=[NSBundle.mainBundle imageForResource:@"LogoTemplate"];hound.size=NSMakeSize(18,18);hound.template=YES;hound.accessibilityDescription=@"Superhound";_statusItem.button.image=hound?:[NSImage imageWithSystemSymbolName:@"magnifyingglass.circle.fill" accessibilityDescription:@"Superhound"];
 _statusItem.button.accessibilityIdentifier=@"superhound.menu";_statusItem.button.toolTip=NSLocalizedString(@"Superhound — Search apps and files",@"Tooltip of the menu bar icon");_statusItem.menu=menu;
 NSMenu *main=NSMenu.new;NSMenuItem *app=NSMenuItem.new;app.submenu=[menu copy];[main addItem:app];
 NSMenuItem *edit=NSMenuItem.new;edit.title=NSLocalizedString(@"Edit",@"Standard Edit menu title");NSMenu *editMenu=[[NSMenu alloc] initWithTitle:edit.title];[editMenu addItemWithTitle:NSLocalizedString(@"Undo",@"Standard Edit menu item") action:@selector(undo:) keyEquivalent:@"z"];[editMenu addItemWithTitle:NSLocalizedString(@"Redo",@"Standard Edit menu item") action:@selector(redo:) keyEquivalent:@"Z"];[editMenu addItem:NSMenuItem.separatorItem];[editMenu addItemWithTitle:NSLocalizedString(@"Cut",@"Standard Edit menu item") action:@selector(cut:) keyEquivalent:@"x"];[editMenu addItemWithTitle:NSLocalizedString(@"Copy",@"Menu item verb: copy to the clipboard") action:@selector(copy:) keyEquivalent:@"c"];[editMenu addItemWithTitle:NSLocalizedString(@"Paste",@"Menu item and footer hint verb: paste the text") action:@selector(paste:) keyEquivalent:@"v"];[editMenu addItemWithTitle:NSLocalizedString(@"Select All",@"Standard Edit menu item") action:@selector(selectAll:) keyEquivalent:@"a"];edit.submenu=editMenu;[main addItem:edit];NSApp.mainMenu=main;
 [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(wake:) name:NSWorkspaceDidWakeNotification object:nil];
 [_library start];[_updater start];
 // Both alerts run from the run loop, one after the other: launch ends first, and catalog updates continue under them.
 if([_updater finished])[self performSelector:@selector(showUpdated) withObject:nil afterDelay:0];
 // The key keeps its old name, so users of a version that opened Settings once do not see the Welcome window after an update.
 if(![NSUserDefaults.standardUserDefaults boolForKey:@"setupShown"]){[_welcome show];[NSUserDefaults.standardUserDefaults setBool:YES forKey:@"setupShown"];}
 // The first launch has the Spotlight switch in the Welcome window.
 else if(_hotKey.spotlightConflict && ![NSUserDefaults.standardUserDefaults boolForKey:@"spotlightOffered"])[self performSelector:@selector(offerSpotlight) withObject:nil afterDelay:0];
 // Registered once; later launches respect the choice made in the menu or System Settings.
 if(![NSUserDefaults.standardUserDefaults boolForKey:@"loginItemOffered"]){[SMAppService.mainAppService registerAndReturnError:nil];[NSUserDefaults.standardUserDefaults setBool:YES forKey:@"loginItemOffered"];}
 SHMeasure(@"launch_delegate_to_ready",launched);
}
// The search shortcut stops while the message is open, so ⌘Space does not open the panel under it.
- (void)showUpdated {[_hotKey pause];[_updater showFinished];[_hotKey registerSaved];}
// Asked once. The search shortcut stops while the alert is open, so ⌘Space does not open the panel under it.
- (void)offerSpotlight {
 [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"spotlightOffered"];[NSApp activateIgnoringOtherApps:YES];NSAlert *alert=NSAlert.new;alert.messageText=NSLocalizedString(@"Spotlight also uses ⌘Space",@"Title of the alert at launch when Spotlight and Superhound have the same shortcut");
 alert.informativeText=NSLocalizedString(@"A press of ⌘Space can open Spotlight in place of Superhound. Superhound can turn off Spotlight’s ⌘Space shortcut. You can change this later in Settings.",@"Text of the alert at launch when Spotlight and Superhound have the same shortcut");
 [alert addButtonWithTitle:NSLocalizedString(@"Use ⌘Space in place of Spotlight",@"Settings check box")];[alert addButtonWithTitle:NSLocalizedString(@"Not Now",@"Alert button")].keyEquivalent=@"\e";
 [_hotKey pause];BOOL replace=[alert runModal]==NSAlertFirstButtonReturn,saved=!replace || [_hotKey replaceSpotlight:YES];if(!_hotKey.registered)[_hotKey registerSaved];
 if(!saved)[_settings show];
}
- (void)search:(id)sender {(void)sender;[_panel toggle];}
- (void)history:(id)sender {(void)sender;[_panel toggleHistory];}
- (void)clearHistory:(id)sender {
 (void)sender;[NSApp activateIgnoringOtherApps:YES];NSAlert *alert=NSAlert.new;alert.messageText=NSLocalizedString(@"Clear the clipboard history?",nil);alert.informativeText=[NSString stringWithFormat:NSLocalizedString(@"All %@ copied items are deleted from this Mac. You cannot undo this.",@"The argument is the number of items"),[NSNumberFormatter localizedStringFromNumber:@(_clipboard.count) numberStyle:NSNumberFormatterDecimalStyle]];[alert addButtonWithTitle:NSLocalizedString(@"Clear History",@"Alert button")];[alert addButtonWithTitle:NSLocalizedString(@"Cancel",@"Alert button")];
 if([alert runModal]==NSAlertFirstButtonReturn)[_clipboard clear];
}
- (void)readPasteboard {
 NSPasteboard *board=NSPasteboard.generalPasteboard;NSInteger count=board.changeCount;if(count==_pasteboardCount)return;_pasteboardCount=count;
 if([SHResultActions isSyntheticPasteboardChange:count])return;
 // The app in front when the change is read is named as the source; Superhound marks its own copies.
 NSArray<NSString *> *types=board.types;NSRunningApplication *front=NSWorkspace.sharedWorkspace.frontmostApplication;BOOL own=[types containsObject:SHOwnCopyType];
 [_clipboard addText:[board stringForType:NSPasteboardTypeString] types:types application:own?nil:front.bundleIdentifier source:own?@"Superhound":front.localizedName];
}
- (void)license:(id)sender {(void)sender;if(_license.licensed)[_activation deactivate];else [_activation enterKey:nil];}
- (void)installUpdate:(id)sender {(void)sender;[_updater install];}
- (void)checkUpdates:(id)sender {(void)sender;[_updater check];}
- (void)automaticUpdates:(id)sender {(void)sender;_updater.automatic=!_updater.automatic;}
- (void)about:(id)sender {
 (void)sender;[NSApp activateIgnoringOtherApps:YES];
 NSString *credits=_license.licensed?NSLocalizedString(@"Supporter License for this Mac.",@"About window credits"):NSLocalizedString(@"Free, with every feature. A Supporter License, $10 once for 3 Macs at superhound.app, supports development.",@"About window credits");
 [NSApp orderFrontStandardAboutPanelWithOptions:@{NSAboutPanelOptionCredits:[[NSAttributedString alloc] initWithString:credits attributes:@{NSFontAttributeName:[NSFont systemFontOfSize:11],NSForegroundColorAttributeName:NSColor.secondaryLabelColor}]}];
}
// The form is a page in the browser, in the app's language; the app itself sends nothing.
- (void)feedback:(NSMenuItem *)sender {
 NSString *language=NSBundle.mainBundle.preferredLocalizations.firstObject?:@"en",*prefix=[language isEqual:@"en"]?@"":[@"/" stringByAppendingString:language.lowercaseString];
 [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:[NSString stringWithFormat:@"https://superhound.app%@/feedback?kind=%@&v=%@",prefix,sender.representedObject,[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]]]];
}
- (void)welcome:(id)sender {(void)sender;[_welcome show];}
- (void)settings:(id)sender {(void)sender;[_settings show];}
- (void)refresh:(id)sender {(void)sender;[_library refresh];}
- (void)loginItem:(id)sender {
 (void)sender;SMAppService *service=SMAppService.mainAppService;NSError *error=nil;
 if(!(service.status==SMAppServiceStatusEnabled?[service unregisterAndReturnError:&error]:[service registerAndReturnError:&error]))[_panel showError:[NSString stringWithFormat:NSLocalizedString(@"Open at Login could not be changed. %@",@"Error in the search panel; the argument is the system error text"),error.localizedDescription]];
}
- (BOOL)validateMenuItem:(NSMenuItem *)item {
 if(item.action==@selector(installUpdate:)){item.hidden=!_updater.latest;item.title=_updater.latest?[NSString stringWithFormat:NSLocalizedString(@"Update to %@…",@"Menu bar menu item; the argument is a version number such as 0.5.0"),_updater.latest.version]:NSLocalizedString(@"Update",@"Menu bar menu item; shown only when an update is ready");return !_updater.busy;}
 if(item.action==@selector(checkUpdates:))return !_updater.busy;if(item.action==@selector(automaticUpdates:)){item.hidden=!_updater.supported;item.state=_updater.automatic?NSControlStateValueOn:NSControlStateValueOff;}
 if(item.action==@selector(license:))item.title=_license.licensed?NSLocalizedString(@"Deactivate License…",@"Menu bar menu item; keep it short"):NSLocalizedString(@"Enter License…",@"Menu bar menu item; keep it short");if(item.action==@selector(clearHistory:))return _clipboard.count>0;if(item.action==@selector(loginItem:))item.state=SMAppService.mainAppService.status==SMAppServiceStatusEnabled?NSControlStateValueOn:NSControlStateValueOff;return YES;}
// Takes back what Superhound added to this Mac: the license activation, Spotlight's ⌘Space change, the login item, its data and settings, and the app with its kept previous versions.
- (void)uninstall:(id)sender {
 (void)sender;[NSApp activateIgnoringOtherApps:YES];NSAlert *alert=NSAlert.new;alert.messageText=NSLocalizedString(@"Uninstall Superhound?",nil);
 alert.informativeText=_license.licensed?NSLocalizedString(@"This Mac’s license activation is freed. Superhound gives ⌘Space back to Spotlight if it took it, deletes its settings, catalog, learned ranking, and clipboard history, and moves itself to the Trash. Your files stay as they are.",@"Uninstall alert text when this Mac has a license"):NSLocalizedString(@"Superhound gives ⌘Space back to Spotlight if it took it, deletes its settings, catalog, learned ranking, and clipboard history, and moves itself to the Trash. Your files stay as they are.",@"Uninstall alert text when this Mac has no license");
 [alert addButtonWithTitle:NSLocalizedString(@"Uninstall",@"Alert button")];[alert addButtonWithTitle:NSLocalizedString(@"Cancel",@"Alert button")];if([alert runModal]!=NSAlertFirstButtonReturn)return;
 [_activation releaseThen:^(NSString *error){
  if(error){NSAlert *note=NSAlert.new;note.messageText=NSLocalizedString(@"The license activation is still in use",nil);note.informativeText=[NSString stringWithFormat:NSLocalizedString(@"%@ Write to support@superhound.app to free it.",@"The argument is an error sentence from the license server or the network"),error];[note runModal];}
  NSUserDefaults *d=NSUserDefaults.standardUserDefaults;NSFileManager *files=NSFileManager.defaultManager;
  if(SHSpotlightTakenOver(SHHotKey.spotlightHotKeys,[d integerForKey:@"shortcutCode"],[d integerForKey:@"shortcutModifiers"]))[SHHotKey setSpotlightEnabled:YES];
  [self->_pasteboardTimer invalidate];[SMAppService.mainAppService unregisterAndReturnError:nil];
  [files removeItemAtURL:[[files URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"Superhound" isDirectory:YES] error:nil];
  [d removePersistentDomainForName:NSBundle.mainBundle.bundleIdentifier];
  NSURL *app=NSBundle.mainBundle.bundleURL,*folder=app.URLByDeletingLastPathComponent;
  for(NSURL *item in [files contentsOfDirectoryAtURL:folder includingPropertiesForKeys:nil options:0 error:nil])if([item.lastPathComponent hasPrefix:@".superhound-backup."])[files trashItemAtURL:item resultingItemURL:nil error:nil];
  [files trashItemAtURL:app resultingItemURL:nil error:nil];self->_uninstalled=YES;[NSApp terminate:nil];
 }];
}
// While Superhound is closed, or does not open at login, ⌘Space opens Spotlight. An uninstall already did this under the saved keys, which it then removed.
- (void)applicationWillTerminate:(NSNotification *)notification {
 (void)notification;if(_uninstalled)return;NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
 if(SHSpotlightTakenOver(SHHotKey.spotlightHotKeys,[d integerForKey:@"shortcutCode"],[d integerForKey:@"shortcutModifiers"]) && [SHHotKey setSpotlightEnabled:YES])[d setBool:YES forKey:@"spotlightReturned"];
}
- (void)wake:(NSNotification *)notification {(void)notification;[_library refresh];}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {(void)sender;(void)flag;[_panel toggle];return NO;}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {(void)sender;return NO;}
@end
