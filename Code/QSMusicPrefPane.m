#import "QSMusicPrefPane.h"

@implementation QSMusicPrefPane
- (id)init
{
	self = [super initWithBundle:[NSBundle bundleForClass:[QSMusicPrefPane class]]];
	return self;
}

- (NSImage *) icon
{
	return [QSResourceManager imageNamed:@"com.apple.Music"];
}

- (NSString *) mainNibName
{
	return @"QSMusicPrefPane";
}

- (BOOL)groupCompilations
{
	return [[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicGroupCompilations"];
}

- (void)setGroupCompilations:(BOOL)flag
{
	[[NSUserDefaults standardUserDefaults] setBool:flag forKey:@"QSMusicGroupCompilations"];
	[NSApp requestRelaunch:nil];
}

- (BOOL)monitorTracks
{
	return [[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicMonitorTracks"];
}

- (void)setMonitorTracks:(BOOL)flag
{
	[[NSUserDefaults standardUserDefaults] setBool:flag forKey:@"QSMusicMonitorTracks"];
	[NSApp requestRelaunch:nil];	
}

@end
