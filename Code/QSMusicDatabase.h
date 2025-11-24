//
//  QSMusicDatabase.h
//  MusicPlugIn
//
//  Created by Nicholas Jitkoff on 1/22/05.
//  Copyright 2005 __MyCompanyName__. All rights reserved.
//

@interface QSMusicDatabase : NSObject

@property NSDictionary *MusicLibrary;
@property NSDictionary *tagDictionaries;
@property NSMutableDictionary *extraTracks;

+ (instancetype)sharedInstance;
-(NSDictionary *)trackInfoForID:(NSString *)theID;
-(NSArray *)trackInfoForIDs:(NSArray *)theIDs;
- (NSDictionary *)MusicLibrary;
- (void)setITunesMusicLibrary:(NSDictionary *)newITunesMusicLibrary;

- (NSArray *)tracksMatchingCriteria:(NSDictionary *)criteria;
- (NSString *)libraryID;
- (BOOL)loadMusicLibrary;
- (NSArray *)playlists;
-(NSDictionary *)playlistInfoForID:(NSNumber *)theID;
-(NSDictionary *)playlistInfoForName:(NSString *)theName;
- (void)registerAdditionalTrack:(NSDictionary *)info forID:(id)num;
- (NSArray *)objectsForKey:(NSString *)key inArray:(NSArray *)array;


-(BOOL)isLoaded;
- (NSString *)nextSortForCriteria:(NSString *)sortTag;
- (QSObject *)trackObjectForInfo:(NSDictionary *)trackInfo inPlaylist:(NSString *)playlist;
@end
