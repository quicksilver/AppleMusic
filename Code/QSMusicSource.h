#import "QSMusicDefines.h"

@interface QSMusicObjectSource : QSObjectSource <SBApplicationDelegate>

@property NSMutableArray *recentTracks;
@property MusicApplication *Music;

- (NSAttributedString *)starsForRating:(NSUInteger)rating;
- (NSImage *)imageForTrack:(NSDictionary *)trackDict;
- (NSArray *)childrenForObject:(QSObject *)object;
- (NSArray *)childrenForBrowseCriteria:(NSDictionary *)browseDict;

- (NSString *)currentTrackID;
- (id)currentTrackInfo;
- (NSDictionary *)trackInfoForID:(id)trackID;
- (void)showNotificationForTrack:(id)trackID info:(NSDictionary *)trackInfo;
- (QSObject *)browserObjectForTrack:(NSDictionary *)trackDict andCriteria:(NSString *)rootType;
- (NSArray *)browseMasters;
@end

@interface QSMusicControlSource : QSObjectSource
- (void)checkForRelaunch:(NSNotification *)note;
@end

@interface QSMusicEQPresets : QSObjectSource

@end

@interface QSMusicAirPlayDevices : QSObjectSource

@end

@interface QSCommand (Music)
- (NSDictionary *)commandDict;
@end
