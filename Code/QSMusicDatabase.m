//
//  QSMusicDatabase.m
//  MusicPlugIn
//
//  Created by Nicholas Jitkoff on 1/22/05.
//  Copyright 2005 __MyCompanyName__. All rights reserved.
//

#import <QSCore/QSCore.h>
#import "QSMusicDatabase.h"
#import "QSMusicDefines.h"
#import <MusicLibrary/MusicLibrary.h>

@implementation QSMusicDatabase

+ (instancetype)sharedInstance
{
    static id _sharedInstance;
    if (!_sharedInstance) _sharedInstance = [[self alloc] init];
    return _sharedInstance;
}

- (id)init {
	if (self = [super init]) {
		_extraTracks = [[NSMutableDictionary alloc] init];
		[self loadMusicLibrary];
        [self createTagArrays];
	}
	return self;
}

- (NSString *)libraryID {
  	NSString *ident = [[self MusicLibrary] objectForKey:@"Library Persistent ID"];
    return ident;
}

- (void)registerAdditionalTrack:(NSDictionary *)info forID:(id)num {
	[[self extraTracks] setObject:info forKey:num];
}
- (NSDictionary *)trackInfoForID:(NSString *)theID {
	NSDictionary *tracks = [[self MusicLibrary] objectForKey:@"Tracks"];
	NSDictionary *theTrack = [tracks objectForKey:theID];
	if (!theTrack) {
		//NSLog(@"can't find track %@ in %@", theID, [tracks allKeys]);
		theTrack = [[self extraTracks] objectForKey:theID];
	}
	return theTrack;
}

- (NSArray *)trackInfoForIDs:(NSArray *)theIDs {
	NSMutableArray *tracks = [NSMutableArray array];
	for (id theID in theIDs) {
		id track = [self trackInfoForID:theID];
		if (track) [tracks addObject:track];
	}
	return tracks;
}

- (NSArray *)tracksMatchingCriteria:(NSDictionary *)criteria {
	if (![criteria count]) return [[[self MusicLibrary] objectForKey:@"Tracks"] allValues];
	NSMutableSet *items = nil;
	NSMutableSet *thisSet = nil;
	//NSLog(@"criteria %@", criteria);
	for (NSString *key in criteria) {
		NSDictionary *typeDicts = nil;
		NSArray *valueArray = nil;
		// if Artist is a criteria, check (Artist == X OR Album Artist == X)
		if ([key isEqualToString:@"Artist"]) {
			typeDicts = [[self tagDictionaries] objectForKey:key];
            NSArray *artists = [typeDicts objectForKey:[[criteria objectForKey:key] lowercaseString]];
            typeDicts = [[self tagDictionaries] objectForKey:@"Album Artist"];
            NSArray *albumArtists = [typeDicts objectForKey:[[criteria objectForKey:key] lowercaseString]];
            valueArray = [artists arrayByAddingObjectsFromArray:albumArtists];
		} else {
			typeDicts = [[self tagDictionaries] objectForKey:key];
			valueArray = [typeDicts objectForKey:[[criteria objectForKey:key] lowercaseString]];
		}
		thisSet = [NSMutableSet setWithArray:valueArray];
		if (!items) {
			items = thisSet;
		} else {
			[items intersectSet:thisSet];
		}
		//NSLog(@"match %@ = %@ %lu", key, [criteria objectForKey:key] , [items count]);
	}
	return [items allObjects];
} 

- (void)createTagArrays {
	NSArray *sortTags = [NSArray arrayWithObjects:@"Genre", @"Artist", @"Album Artist", @"Composer", @"Album", nil];
	
	NSMutableDictionary *newTagDictionaries = [NSMutableDictionary dictionaryWithCapacity:[sortTags count]];
	
	for (NSString *thisTag in sortTags) {
		[newTagDictionaries setObject:[NSMutableDictionary dictionaryWithCapacity:1] forKey:thisTag];
	}
	
	NSDictionary *tracks = [[self MusicLibrary] objectForKey:@"Tracks"];
	NSDictionary *trackInfo = nil;
	
	NSMutableDictionary *tagDict = [NSMutableDictionary dictionary];
	NSMutableArray *valueArray = [NSMutableArray array];
	NSString *thisValue = nil;
	BOOL groupCompilations = [[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicGroupCompilations"];
	BOOL showPodcasts = NO; //[[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicShowPodcasts"];
  
	for (NSString *key in tracks) {
		trackInfo = [tracks objectForKey:key];
        
		if (!showPodcasts && [[trackInfo objectForKey:@"Podcast"] boolValue]) {
			continue;
		}
    
		for (NSString *thisTag in sortTags) {
			if (groupCompilations && [thisTag isEqualToString:@"Artist"] && [[trackInfo objectForKey:@"Compilation"] boolValue]) {
				thisValue = COMPILATION_STRING;
			} else {
				thisValue = [trackInfo objectForKey:thisTag];
			}
			
			tagDict = [newTagDictionaries objectForKey:thisTag];
			NSString *lowercaseKey = [thisValue lowercaseString];
			//NSLog(thisValue);
			if (lowercaseKey) {
				if (!(valueArray = [tagDict objectForKey:lowercaseKey]) )
					[tagDict setObject:(valueArray = [NSMutableArray arrayWithCapacity:1]) forKey:lowercaseKey];
				[valueArray addObject:trackInfo];
			}
		}
	}
	[self setTagDictionaries:newTagDictionaries];
} 

- (BOOL)loadMusicLibrary {
	QSTask *loadTask = [QSTask taskWithIdentifier:@"Load Music Library"];
	[loadTask setName:@"Loading Music Library"];
	[loadTask setIcon:[QSResourceManager imageNamed:@"MusicIcon"]];
	[loadTask setShowProgress:NO];
	NSError *error = nil;
	ITLibrary *library = [ITLibrary libraryWithAPIVersion:@"1.0" error:&error];
	if (library)
	{
		NSArray *playlists = library.allPlaylists; //  <- NSArray of ITLibPlaylist
		NSArray *tracks = library.allMediaItems; //  <- NSArray of ITLibMediaItem
	}

	NSDictionary *loadedLibrary = [NSDictionary dictionaryWithContentsOfFile:[self libraryLocation]];
	if (!loadedLibrary) {
		loadedLibrary = [NSDictionary dictionary];
		//if (VERBOSE) NSLog(@"Music Library not Found");
		
		[loadTask stop];
		return NO;
	} 
	[self setITunesMusicLibrary:loadedLibrary];  
	[self createTagArrays];
	[loadTask stop];
	return YES;
}

- (NSString *)nextSortForCriteria:(NSString *)sortTag {
	NSDictionary *nextSort = [NSDictionary dictionaryWithObjectsAndKeys:
		@"Artist", @"Genre",
		@"Album", @"Artist",
		@"Album", @"Composer",
		@"Track", @"Album",
		@"Year", @"Album",
		nil];
	
	return [nextSort objectForKey:sortTag];
}

- (NSArray *)objectsForKey:(NSString *)key inArray:(NSArray *)array {
	NSMutableSet *values = [NSMutableSet setWithCapacity:1];
	BOOL groupCompilations = [key isEqualToString:@"Artist"] && [[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicGroupCompilations"];
	id value;
	
	for (id thisObject in array) {
		if (groupCompilations && [[thisObject objectForKey:@"Compilation"] boolValue])
			value = COMPILATION_STRING;
		else
			value = [thisObject objectForKey:key];
		if (value) [values addObject:value];
	}
	return [[values allObjects] sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
}

/*
 -(void)getMusicPreferences {
	 NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
	 [defaults addSuiteNamed:@"com.apple.Music"]; //Add Apple's Music item
	 NSData *musicFolderAliasData = [defaults dataForKey:@"alis:11345:Music Folder Location"];
	 NSData *preferencesData = [defaults dataForKey:@"pref:129:Preferences"];
	 
	 short location;
	 [preferencesData getBytes:&location range:NSMakeRange(14, 2)];
	 
	 bool customFolder = (location == 11345); //    [preferencesData isEqualTaData:];
	 
	 NSString *musicPath = nil;
	 
	 if (musicFolderAliasData && customFolder) {
		 musicPath = [[BDAlias aliasWithData:musicFolderAliasData] fullPath];
		 if (!musicPath) NSLog(@"Unable to find Music music library location");
		 else
			 NSLog(@"Using Music music library location: %@", [musicPath stringByAbbreviatingWithTildeInPath]);
	 }
	 if (!musicPath) {
		 NSLog(@"Using Music default music library location");
		 musicPath = [@"~/Music/Music/Music Music/" stringByExpandingTildeInPath];
	 }
	 
	 [self setMusicDirectory:musicPath];
 }
 */

- (NSArray *)playlists {
	return [[self MusicLibrary] objectForKey:@"Playlists"];
}

- (BOOL)isLoaded {
	return [[self MusicLibrary] count];
}

- (NSDictionary *)playlistInfoForID:(NSNumber *)theID {
	if (![theID isKindOfClass:[NSNumber class]]) {
		[NSApp activateIgnoringOtherApps:YES];
		//		NSRunCriticalAlertPanel(@"Music Change", @"the Music PlugIn format has changed. please remake old playlist triggers.", @"OK", nil, nil);
		return nil;
	}
	NSArray *playlists = [[self MusicLibrary] objectForKey:@"Playlists"];
	NSUInteger i = [[playlists valueForKey:@"Playlist ID"] indexOfObject:theID];
	
	if (i == NSNotFound) return nil;
	return [playlists objectAtIndex:i];
}

- (NSDictionary *)playlistInfoForName:(NSString *)theName {
	NSArray *playlists = [[self MusicLibrary] objectForKey:@"Playlists"];
	NSUInteger i = [[playlists valueForKey:@"Name"] indexOfObject:theName];
	
	if (i == NSNotFound) return nil;
	return [playlists objectAtIndex:i];
}

- (QSObject *)trackObjectForInfo:(NSDictionary *)trackInfo inPlaylist:(NSString *)playlist {
	if (!trackInfo) return nil;
	QSObject *newObject = [QSObject makeObjectWithIdentifier:[trackInfo objectForKey:@"Persistent ID"]];
	[newObject setName:[trackInfo objectForKey:@"Name"]];
	if ([trackInfo valueForKey:@"Has Video"]) {
		// set a default label
		[newObject setLabel:[NSString stringWithFormat:@"%@ (Video)", [newObject name]]];
		// override with more specific info (if found)
		NSArray *videoKinds = [NSArray arrayWithObjects:@"Music Video", @"Movie", @"TV Show", nil];
		for (NSString *vkind in videoKinds) {
			if ([trackInfo valueForKey:vkind]) {
				[newObject setLabel:[NSString stringWithFormat:@"%@ (%@)", [newObject name], vkind]];
			}
		}
	}
	[newObject setObject:trackInfo forType:QSMusicTrackIDPboardType];
	if (playlist) [newObject setObject:playlist forMeta:@"QSMusicSourcePlaylist"];
	
	NSString *path = [trackInfo objectForKey:@"Location"];
	if (path) path = [[NSURL URLWithString:path] path];
	if (path) [newObject setObject:[NSArray arrayWithObject:path] forType:QSFilePathType];
	[newObject setPrimaryType:QSMusicTrackIDPboardType];
	return newObject;
}

@end
