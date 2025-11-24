//
//  QSMusicSelectionSource.m
//  MusicModule
//
//  Created by Rob McBroom on 2013/07/30.
//
//

#import "QSMusicSelectionSource.h"
#import "QSMusicDefines.h"
#import "QSMusicDatabase.h"

#define QSCurrentSelectionID @"Current Music Selection"

@implementation QSMusicSelectionSource

- (id)init
{
    self = [super init];
    if (self) {
        _Music = QSMusic();
    }
    return self;
}

- (id)resolveProxyObject:(id)proxy
{
	if (![[self Music] isRunning]) {
		return nil;
	}
	if (proxy && ![proxy isKindOfClass:[NSString class]]) {
        proxy = [proxy identifier];
    }
    // if we're here via "Current Selection", proxy will be `nil`
    // if via Current Music Selection, proxy will be Music' bundle ID
    // behavior should be the same either way
    if (!proxy || [proxy isEqualToString:@"com.apple.Music"]) {
        proxy = QSCurrentSelectionID;
    }
    
    if ([proxy isEqualToString:QSCurrentSelectionID]) {
        // see if it's one or more tracks
        NSMutableArray *objects = [NSMutableArray array];
        NSArray *tracks = [[[self Music] selection] get];
        NSString *trackID = nil;
        NSDictionary *trackInfo = nil;
        // you have to iterate through this - valueForKey/arrayByPerformingSelector won't work
        for (MusicFileTrack *track in tracks) {
            trackID = [NSString stringWithFormat:@"%ld", (long)[track databaseID]];
            trackInfo = [[QSMusicDatabase sharedInstance] trackInfoForID:trackID];
            [objects addObject:[[QSMusicDatabase sharedInstance] trackObjectForInfo:trackInfo inPlaylist:nil]];
        }
        if ([objects count]) {
            return [QSObject objectByMergingObjects:objects];
        }
    }

    // no tracks selected, or selected playlist was explicitly requested
    if ([proxy isEqualToString:@"QSSelectedPlaylistProxy"] || [proxy isEqualToString:QSCurrentSelectionID]) {
        // see if the seleciton is a playlist
        MusicBrowserWindow *window = [[[self Music] browserWindows] objectAtIndex:0];
        NSString *name = [[window view] name];
        NSDictionary *thisPlaylist = [[QSMusicDatabase sharedInstance] playlistInfoForName:name];
        if (thisPlaylist) {
            QSObject *newObject = [QSObject objectWithName:name];
            [newObject setObject:[thisPlaylist objectForKey:@"Playlist ID"] forType:QSMusicPlaylistIDPboardType];
            [newObject setIdentifier:[thisPlaylist objectForKey:@"Playlist Persistent ID"]];
            [newObject setPrimaryType:QSMusicPlaylistIDPboardType];
            return newObject;
        }
    }
    return nil;
}

@end
