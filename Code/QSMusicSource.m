#import "QSMusicSource.h"
#import "QSMusicDatabase.h"

@implementation QSMusicObjectSource

- (id)init {
	if (self = [super init]) {
		_recentTracks = nil;
		if ([[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicMonitorTracks"]) {
			_recentTracks = [NSMutableArray array];
			//MusicMonitorDeactivate();
			//MusicMonitorActivate([[NSBundle bundleForClass:[self class]]pathForResource:@"MusicMonitor" ofType:@""]);
			
			
//			int thisID = MusicGetCurrentTrack();
//			if (thisID > 0)
//				[recentTracks addObject:[NSString stringWithFormat:@"%d", thisID]];
//			
			[[NSDistributedNotificationCenter defaultCenter] addObserver:self selector:@selector(MusicStateChanged:) name:@"com.apple.Music.playerInfo" object:nil];
			//	[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(quitMonitor:) name:NSApplicationWillTerminateNotification object:nil];
		}
		_Music = QSMusic();
        [_Music setDelegate:self];
	}
	return self;
}
//-(void)quitMonitor:(NSNotification *)notif {
//	MusicMonitorDeactivate();
//	
//}


- (void)MusicStateChanged:(NSNotification *)notif {
	NSString *trackID = [[notif userInfo] objectForKey:@"Track ID"];
	// userInfo is missing some data, like Sample Rate - get better info
	NSMutableDictionary *trackInfo = [[[QSMusicDatabase sharedInstance] trackInfoForID:trackID] mutableCopy];
	if ([[[notif userInfo] objectForKey:@"Player State"] isEqualToString:@"Playing"]) {
		
		NSString *newTrack = [self currentTrackID];
		if ([newTrack integerValue] <= 0) {
			return;
		}
        NSUInteger persistentIDNumber = [[trackInfo objectForKey:@"PersistentID"] integerValue];
        NSString *currentTrackPersistentID = [NSString stringWithFormat:@"%lX", (unsigned long)persistentIDNumber];
		NSString *lastPersistentID = @"0";
        // library entries use "Persistent ID"
        [trackInfo setObject:currentTrackPersistentID forKey:@"Persistent ID"];
        [trackInfo removeObjectForKey:@"PersistentID"];
		if ([[self recentTracks] count]) {
			lastPersistentID = [[[self recentTracks] objectAtIndex:0] objectForKey:@"Persistent ID"];
		}
		// don't add the track again when hitting pause, then play
		if (currentTrackPersistentID && ![currentTrackPersistentID isEqualToString:lastPersistentID]) {
			[[self recentTracks] insertObject:trackInfo atIndex:0];
		}
		while ([[self recentTracks] count] > 25) [[self recentTracks] removeLastObject];
		
		if (![[QSMusicDatabase sharedInstance] trackInfoForID:newTrack]) {
			// playing a track that wasn't in the library on last scan
			[[QSMusicDatabase sharedInstance] registerAdditionalTrack:trackInfo forID:newTrack];
		}
		if ([[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicNotifyTracks"]) {
			[self showNotificationForTrack:newTrack info:trackInfo];
		}
		[[QSLib objectWithIdentifier:QSMusicRecentTracksBrowser] unloadChildren];
	}
}


- (NSArray *)typesForProxyObject:(id)proxy {
	NSString *ident = [proxy identifier];
	if ([ident isEqualToString:@"QSCurrentTrackProxy"]) {
		return [NSArray arrayWithObject:QSMusicTrackIDPboardType];
	} else if ([ident isEqualToString:@"QSCurrentPlaylistProxy"]) {
		return [NSArray arrayWithObject:QSMusicPlaylistIDPboardType];
	} else if ([ident isEqualToString:@"QSCurrentSelectionProxy"]) {
		return [NSArray arrayWithObject:QSMusicTrackIDPboardType]; 		
	}
	return nil;
}

- (id)resolveProxyObject:(id)proxy {
	if (![proxy isKindOfClass:[NSString class]])
		proxy = [proxy identifier];
	if ([proxy isEqualToString:@"QSRandomTrackProxy"]) {
		srand(time(NULL));
		NSArray *allTracks = [[QSMusicDatabase sharedInstance] tracksMatchingCriteria:nil];
		long upper = [allTracks count];
		if (upper >= 1) {
			NSUInteger trackIndex = random() % upper;
			NSDictionary *randomTrack = [allTracks objectAtIndex:trackIndex];
			return [[QSMusicDatabase sharedInstance] trackObjectForInfo:randomTrack inPlaylist:nil];
		}
	}
	// the rest of these require Music to be running
	if (![[self Music] isRunning]) {
		return nil;
	}
	if ([proxy isEqualToString:@"QSCurrentTrackProxy"]) {
		id object = [[QSMusicDatabase sharedInstance] trackObjectForInfo:[self currentTrackInfo]
								inPlaylist:nil];
		//NSLog(@"object %@", object);
		return object;
	} else if ([proxy isEqualToString:@"QSCurrentAlbumProxy"]) {
		
		id newObject = [self browserObjectForTrack:[self currentTrackInfo] andCriteria:@"Album"];
		return newObject;
	} else if ([proxy isEqualToString:@"QSCurrentArtistProxy"]) {
		id newObject = [self browserObjectForTrack:[self currentTrackInfo] andCriteria:@"Artist"];
		return newObject;
	} else if ([proxy isEqualToString:@"QSCurrentPlaylistProxy"]) {
		NSString *name = [[[self Music] currentPlaylist] name];
		NSDictionary *thisPlaylist = [[QSMusicDatabase sharedInstance] playlistInfoForName:name];
		
		QSObject *newObject = [QSObject objectWithName:name];
		[newObject setObject:[thisPlaylist objectForKey:@"Playlist ID"] forType:QSMusicPlaylistIDPboardType];
		[newObject setIdentifier:[thisPlaylist objectForKey:@"Playlist Persistent ID"]];
		[newObject setPrimaryType:QSMusicPlaylistIDPboardType];
		return newObject;
	}
	return nil;
}

- (NSTimeInterval)cacheTimeForProxy:(id)proxy
{
    NSString *ident = [proxy identifier];
    if ([ident isEqualToString:@"QSRandomTrackProxy"]) {
        return 8.0;
    }
    return 3.0;
}

- (NSDictionary *)trackInfoForID:(id)trackID
{
	NSMutableDictionary *trackInfo = nil;
	// check the in-memory database first
	id libraryTrackInfo;
	if (libraryTrackInfo = [[QSMusicDatabase sharedInstance] trackInfoForID:trackID]) {
		trackInfo = libraryTrackInfo;
	}
	if (!trackInfo) {
		// fall back to querying Music (if it's running)
		if ([[self Music] isRunning]) {
			MusicLibraryPlaylist *libraryPlaylist = QSMusicPlaylis();
			NSArray *trackResult = [[libraryPlaylist tracks] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"databaseID == %@", trackID]];
			if ([trackResult count] > 0) {
				MusicFileTrack *track = [trackResult lastObject];
                trackInfo = [NSMutableDictionary dictionaryWithCapacity:1];
				[trackInfo setObject:[track persistentID] forKey:@"Persistent ID"];
				[trackInfo setObject:[track artist] forKey:@"Artist"];
				[trackInfo setObject:[track albumArtist] forKey:@"Album Artist"];
				[trackInfo setObject:[track composer] forKey:@"Composer"];
				[trackInfo setObject:[track genre] forKey:@"Genre"];
				[trackInfo setObject:[track album] forKey:@"Album"];
				[trackInfo setObject:[track name] forKey:@"Name"];
				[trackInfo setObject:[NSNumber numberWithInteger:[track rating]] forKey:@"Rating"];
				[trackInfo setObject:[NSString stringWithFormat:@"%d", (int)[track albumRating]] forKey:@"Album Rating"];
				[trackInfo setObject:[track kind] forKey:@"Kind"];
				[trackInfo setObject:[NSNumber numberWithInteger:1] forKey:@"Artwork Count"];
                if ([track respondsToSelector:@selector(location)]) {
                    [trackInfo setObject:[track location] forKey:@"Location"];
                }
				[trackInfo setObject:[NSString stringWithFormat:@"%d", (int)[track playedCount]] forKey:@"Play Count"];
				if ([track playedDate]) {
					[trackInfo setObject:[track playedDate] forKey:@"Play Date"];
				}
				[trackInfo setObject:[NSString stringWithFormat:@"%d", (int)[track skippedCount]] forKey:@"Skip Count"];
				[trackInfo setObject:[track time] forKey:@"Total Time"];
				[trackInfo setObject:[NSString stringWithFormat:@"%d", (int)[track trackNumber]] forKey:@"Track Number"];
				[trackInfo setObject:[NSString stringWithFormat:@"%d", (int)[track year]] forKey:@"Year"];
			}
		}
	}
	return trackInfo;
}

- (id)currentTrackInfo {
	return [self trackInfoForID:[self currentTrackID]];
}

- (NSString *)currentTrackID {
	return [NSString stringWithFormat:@"%ld", (long)[[[self Music] currentTrack] databaseID]];
}

- (void)showCurrentTrackNotification {
	if ([[self Music] isRunning]) {
        NSMutableDictionary *trackInfo = [self currentTrackInfo];
        // if rating has changed recently, it might not be in the database yet
        NSNumber *rating = [NSNumber numberWithInteger:[[[self Music] currentTrack] rating]];
        [trackInfo setObject:rating forKey:@"Rating"];
		[self showNotificationForTrack:0 info:trackInfo];
	} else {
		NSBeep();
	}
}

- (void)showNotificationForTrack:(id)trackID info:(NSDictionary *)trackInfo {
	if (!trackInfo) {
		trackInfo = [self trackInfoForID:trackID];
		// don't try to display a notification with nothing
		if (!trackInfo) {
			return;
		}
	}
	
	QSObject *track = [[QSMusicDatabase sharedInstance] trackObjectForInfo:trackInfo inPlaylist:nil];
	
	[[NSNotificationCenter defaultCenter] postNotificationName:@"QSEventNotification" object:@"QSMusicTrackChangedEvent" userInfo:[NSDictionary dictionaryWithObject:track forKey:@"object"]];
	
	[[NSNotificationCenter defaultCenter] postNotificationName:QSMusicTrackChangeNotification
													   object:self userInfo:trackInfo];
	
	//NSLog(@"TRACKINFO %@", trackInfo);
	if (trackInfo) {
		NSString *name = [trackInfo objectForKey:@"Name"];
		NSString *artist = [trackInfo objectForKey:@"Artist"];
		NSString *album = [trackInfo objectForKey:@"Album"];
		NSString *location = [trackInfo objectForKey:@"Location"];
		
		//NSLog(@"%@ %@ %@", name, artist, album);
		if ([trackInfo objectForKey:@"Total Time"] == nil && !album && !artist && [location hasPrefix:@"http"]) {
			NSString *streamTitle = [[self Music] currentStreamTitle];
			
			if (streamTitle) {
				artist = name;
				name = streamTitle;
				//		NSLog(@"%@ %@ %@", name, artist, album);
				NSArray *components = [name componentsSeparatedByString:@" - "];
				if ([components count] == 2) {
					album = artist;
					artist = [components objectAtIndex:0];
					name = [components objectAtIndex:1];
				} 	
			}
		}
		
		NSMutableArray *array = [NSMutableArray array];
		if (artist) [array addObject:artist];
		if (album) [array addObject:album];
		NSString *text = [array componentsJoinedByString:@"\n"];

		
		NSImage *icon = nil;
		icon = [self imageForTrack:trackInfo];
		//NSLog(@"info : %@", trackInfo);
		if (!icon && ![trackInfo objectForKey:@"Location"]) {
			MusicTrack *currentTrack = [[self Music] currentTrack];
			NSData *data = [[[currentTrack artworks] objectAtIndex:0] rawData];
			icon = [[NSImage alloc] initWithData:data];
		}
			
		if (!icon) icon = [QSResourceManager imageNamed:@"com.apple.Music"];
		
		QSShowNotifierWithAttributes([NSDictionary dictionaryWithObjectsAndKeys:
			@"QSMusicTrackChangeNotification", QSNotifierType,
			name, QSNotifierTitle,
			text, QSNotifierText,
			icon, QSNotifierIcon,
			trackInfo, @"MusicTrackInfo",
			[self starsForRating:[[trackInfo objectForKey:@"Rating"] integerValue]], QSNotifierDetails,	nil]);
	}
}

- (NSAttributedString *)starsForRating:(NSUInteger)rating
{
//	NSLog(@"rating %d", rating);
	if (rating == 0) return nil;
	NSString *string = @"";
	for (NSUInteger i = 0; i < rating; i += 20) {
        unsigned short starOrHalf = (rating - i == 10)?0xbd:0x2605;
		string = [string stringByAppendingFormat:@"%C", starOrHalf];
	}
    NSFont *starFont = [NSFont fontWithName:@"AppleGothic" size:20];
    if (!starFont) {
        starFont = [NSFont systemFontOfSize:20];
    }
    NSDictionary *attrs = @{NSFontNameAttribute: starFont};
	return [[NSAttributedString alloc] initWithString:string attributes:attrs];
}

- (NSArray *)recentTrackObjects {
	NSMutableArray *objects = [NSMutableArray arrayWithCapacity:1];
	//NSDictionary *tracks = [[self MusicLibrary] objectForKey:@"Tracks"];
	
	for (NSDictionary *trackInfo in [self recentTracks]) {
//		currentTrack = [self trackInfoForID:trackID];
		if (trackInfo)
			[objects addObject:[[QSMusicDatabase sharedInstance] trackObjectForInfo:trackInfo inPlaylist:nil]];
	}
	return objects; 	
}

- (BOOL)indexIsValidFromDate:(NSDate *)indexDate forEntry:(NSDictionary *)theEntry {
	// TODO: implement this
	return NO;
}

- (NSImage *)iconForEntry:(NSDictionary *)dict {
	return [QSResourceManager imageNamed:@"MusicIcon"];
}

- (NSString *)identifierForObject:(QSObject *)object
{
	if ([[object primaryType] isEqualToString:QSMusicPlaylistIDPboardType]) {
		//NSLog(@"getplaylistid");
		return nil;
		return [@"[Music Playlist] :" stringByAppendingString:[object objectForType:QSMusicPlaylistIDPboardType]];
	}
	if ([[object primaryType] isEqualToString:QSMusicBrowserPboardType]) {
		id value = [object objectForType:QSMusicBrowserPboardType];
		if (!value) return nil;
		return [@"[Music Browser] :" stringByAppendingString:[[value allValues] componentsJoinedByString:@", "]];
	}
	return nil;
}



- (NSArray *)objectsForEntry:(NSDictionary *)theEntry {
	[[QSMusicDatabase sharedInstance] loadMusicLibrary];
	if (![[QSMusicDatabase sharedInstance] isLoaded]) return nil;
	
	NSMutableArray *objects = [NSMutableArray arrayWithCapacity:1];
	
	//Tracks
	QSObject *newObject = nil;
	
	
	/*
	 if (fDEV) {
		 NSDictionary *tracks = [MusicLibrary objectForKey:@"Tracks"];
		 NSString *key;
		 NSDictionary *trackInfo;
		 NSImage *icon = [QSResourceManager imageNamed:@"MusicTrackIcon"];
		 NSEnumerator *trackEnumerator = [tracks keyEnumerator];
		 while(key = [trackEnumerator nextObject]) {
			 trackInfo = [tracks objectForKey:key];
			 newObject = [QSObject objectWithName:[trackInfo objectForKey:@"Name"]];
			 [newObject setObject:key forKey:QSMusicTrackIDPboardType];
			 [newObject setPrimaryType:QSMusicTrackIDPboardType];
			 [newObject setIcon:icon];
			 [objects addObject:newObject];
		 }
	 }
	 */
	
	
	if ([[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicMonitorTracks"]) {
		newObject = [QSObject objectWithName:@"Recent Tracks"];
		[newObject setObject:[NSDictionary dictionary] forType:QSMusicBrowserPboardType];  
		[newObject setPrimaryType:QSMusicBrowserPboardType];
		[newObject setIdentifier:QSMusicRecentTracksBrowser];
		//[newObject setIcon:[QSResourceManager imageNamed:@"MusicIcon"]];
		[newObject setObject:@"Recent" forMeta:kQSObjectIconName];
		
		[objects addObject:newObject];
		
	}
	
	[objects addObjectsFromArray:[self browseMasters]];
	
	//Playlists
	NSArray *playlists = [[QSMusicDatabase sharedInstance] playlists];
	//NSLog(@"Loading %d Playlists", [playlists count]);
	//	if (![playlists count])   NSLog(@"Library Dump: %@", [self MusicLibrary]);
	
	NSString *label = nil;
	for (NSDictionary *thisPlaylist in playlists) {
		label = [thisPlaylist objectForKey:@"Name"];
		if ([[thisPlaylist objectForKey:@"Master"] boolValue] && [label isEqualToString:@"Library"]) {
			continue;
		}
		if ([[thisPlaylist objectForKey:@"Folder"] boolValue]) {
			// skip folders
			continue;
		}
        NSString *parentID = [thisPlaylist objectForKey:@"Parent Persistent ID"];
		if (parentID) {
			// this playlist is inside a folder - get the parent's name
            NSArray *playlistResult = [[[QSMusicDatabase sharedInstance] playlists] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"%K == %@", @"Playlist Persistent ID", parentID]];
            if ([playlistResult count] > 0) {
                NSDictionary *parent = [playlistResult objectAtIndex:0];
                label = [label stringByAppendingFormat:@" (in %@)", [parent objectForKey:@"Name"]];
            }
		}
		
		newObject = [QSObject objectWithName:[label stringByAppendingString:@" Playlist"]];
		[newObject setLabel:label];
		[newObject setObject:[thisPlaylist objectForKey:@"Playlist ID"] forType:QSMusicPlaylistIDPboardType];
		[newObject setIdentifier:[thisPlaylist objectForKey:@"Playlist Persistent ID"]];
		[newObject setPrimaryType:QSMusicPlaylistIDPboardType];
		[objects addObject:newObject];
	}
	return objects;
}

// Object Handler Methods
- (void)setQuickIconForObject:(QSObject *)object {
	if ([[object primaryType] isEqualToString:QSMusicPlaylistIDPboardType]) {
		NSDictionary *playlistDict = [[QSMusicDatabase sharedInstance] playlistInfoForID:[object objectForType:QSMusicPlaylistIDPboardType]];
		if ([playlistDict objectForKey:@"Smart Criteria"])
			[object setIcon:[QSResourceManager imageNamed:@"MusicSmartPlaylistIcon"]];
		else if ([[playlistDict objectForKey:@"Name"] isEqualToString:@"Quicksilver"])
			[object setIcon:[QSResourceManager imageNamed:@"MusicQuicksilverPlaylistIcon"]];
		else if ([[playlistDict objectForKey:@"Name"] isEqualToString:@"Purchased Music"])
			[object setIcon:[QSResourceManager imageNamed:@"MusicPurchasedMusicPlaylistIcon"]];
		else 
			[object setIcon:[QSResourceManager imageNamed:@"MusicPlaylistIcon"]];
		return;
	}
	
	if ([[object primaryType] isEqualToString:QSMusicTrackIDPboardType])
		[object setIcon:[QSResourceManager imageNamed:@"MusicTrackIcon"]];
	
	if ([[object primaryType] isEqualToString:QSMusicBrowserPboardType]) {
		NSImage *icon = nil;
		NSDictionary *browseDict = [object objectForType:QSMusicBrowserPboardType];
		NSString *displayType = [browseDict objectForKey:@"Type"];
		//NSDictionary *criteriaDict = [browseDict objectForKey:@"Criteria"];
		
		NSString *name = [NSString stringWithFormat:@"Music%@BrowserIcon", displayType];
		icon = [QSResourceManager imageNamed:name];
		if (!icon && [name isEqualToString:@"MusicTrackBrowserIcon"]) icon = [QSResourceManager imageNamed:@"MusicTrackIcon"];
		if (!icon) {
			icon = [QSResourceManager imageNamed:@"MusicIcon"];
		}
		[object setIcon:icon];
		
		return;
	}
}

- (BOOL)loadIconForObject:(QSObject *)object {
    if (![[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicShowArtwork"]) {
        return NO;
    }
	if ([[object primaryType] isEqualToString:QSMusicBrowserPboardType]) {
		NSDictionary *browseDict = [object objectForType:QSMusicBrowserPboardType];
		NSString *displayType = [browseDict objectForKey:@"Type"];
		NSDictionary *criteriaDict = [browseDict objectForKey:@"Criteria"];
		NSString *album = [criteriaDict objectForKey:@"Album"];
		
		//	if (0 && [displayType isEqualToString:@"Genre"]) {
		//			NSImage *genreImage = imageForCommonGenre([criteriaDict objectForKey:@"Genre"]);
		//			if (genreImage) {
		//				[object setIcon:genreImage];
		//				return YES;
		//			}
		//		}
		if ([displayType isEqualToString:@"Album"] && album) {
			NSArray *valueArray = [[QSMusicDatabase sharedInstance] tracksMatchingCriteria:criteriaDict];
            if ([valueArray count]) {
                // get the icon from the first non-video track
                for (NSDictionary *track in valueArray) {
                    if (![[track objectForKey:@"Has Video"] boolValue]
                        && ![[track objectForKey:@"Kind"] isEqualToString:@"Music LP"]) {
                        [object setIcon:[self imageForTrack:track]];
                        return YES;
                    }
                }
                // if they were all videos, just use the first one
                NSDictionary *iconTrack = [valueArray objectAtIndex:0];
                [object setIcon:[self imageForTrack:iconTrack]];
                return YES;
            }
		}
	} else if ([[object primaryType] isEqualToString:QSMusicTrackIDPboardType]) {
		NSImage *icon = [self imageForTrack:[object objectForType:QSMusicTrackIDPboardType]];
		if (icon) {
			[object setIcon:icon];
			return YES;
		}
	}
	return NO;
}

- (NSImage *)imageForTrack:(NSDictionary *)trackDict
{
	NSImage *icon = nil;
	NSSize iconSize = QSMaxIconSize;
	if ([trackDict objectForKey:@"Location"]) {
		NSString *URLString = [trackDict objectForKey:@"Location"];
		if (!URLString) return nil;
		NSURL *locationURL = [NSURL URLWithString:URLString];
		if ([[locationURL scheme] isEqualToString:@"file"]) {
			NSString *path = [locationURL path];
			BOOL shadowsAndGloss = ![[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicPlainArtwork"];
			icon = [NSImage imageWithPreviewOfFileAtPath:path ofSize:iconSize asIcon:shadowsAndGloss];
		} else if ([[self Music] isRunning] && [[self Music] currentStreamURL]) {
			NSURL *artworkURL = [NSURL URLWithString:[[self Music] currentStreamURL]];
			icon = [[NSImage alloc] initWithContentsOfURL:artworkURL];
		}
	} else if ([[self Music] isRunning]) {
		// get image with Scripting Bridge
		NSString *searchFilter = @"persistentID == %@";
		NSArray *trackID = trackDict[@"Persistent ID"];
		SBElementArray *tracks = (SBElementArray *)[[QSMusicPlaylist() tracks] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:searchFilter, trackID]];
		if ([tracks count]) {
			MusicTrack *track = tracks[0];
			if ([track artworks]) {
				icon = [[[track artworks] objectAtIndex:0] data];
				if (![icon isKindOfClass:[NSImage class]]) {
					icon = nil;
				}
			}
		}
	}
	return icon;
}

- (BOOL)objectHasChildren:(QSObject *)object
{
	if ([[object primaryType] isEqualToString:QSMusicPlaylistIDPboardType]) {
		NSDictionary *playlistDict = [[QSMusicDatabase sharedInstance] playlistInfoForID:[object objectForType:QSMusicPlaylistIDPboardType]];
		return [(NSArray *)[playlistDict objectForKey:@"Playlist Items"] count];
	} else if ([[object primaryType] isEqualToString:QSMusicBrowserPboardType]) {
		return YES;  
	} else if ([[object primaryType] isEqualToString:QSMusicTrackIDPboardType]) {
		return YES;
	}
	return NO;
}
- (BOOL)objectHasValidChildren:(QSObject *)object
{
	return YES;
}

- (NSString *)detailsOfObject:(QSObject *)object {
	NSString *details = nil;
	if ([[object primaryType] isEqualToString:QSMusicPlaylistIDPboardType]) {
		// Playlist details
		NSDictionary *info = [[QSMusicDatabase sharedInstance] playlistInfoForID:[object objectForType:QSMusicPlaylistIDPboardType]];
		NSUInteger count = [(NSArray *)[info objectForKey:@"Playlist Items"] count];
		if (count) {
            NSString *ess = (count == 1) ? @"" : @"s";
			details = [NSString stringWithFormat:@"%d track%@", (int)count, ess];
			return details;
		}
	} else if ([[object primaryType] isEqualToString:QSMusicBrowserPboardType]) {
		// Browser item details
		details = [[[[object objectForType:QSMusicBrowserPboardType] objectForKey:@"Criteria"] allValues] componentsJoinedByString:[NSString stringWithFormat:@" %C ", (unsigned short)0x25B8]];
		if (![details isEqualToString:[object displayName]]) {
			return details;
		}
	} else if ([[object primaryType] isEqualToString:QSMusicTrackIDPboardType]) {
		// Track details
		NSDictionary *info = [object objectForType:QSMusicTrackIDPboardType];
		NSString *artist = [info objectForKey:@"Artist"];
		NSString *album = [info objectForKey:@"Album"];
		NSString *year = [info objectForKey:@"Year"];
		details = artist;
		if (album) {
			details = [details stringByAppendingFormat:@" - %@", album];
		}
		if (year) {
			details = [details stringByAppendingFormat:@" (%@)", year];
		}
		return details;
	} else if ([[object primaryType] isEqualToString:QSProxyType]) {
		QSObject *random = [object resolvedObject];
		if ([[random primaryType] isEqualToString:QSMusicTrackIDPboardType]) {
			NSDictionary *info = [random objectForType:QSMusicTrackIDPboardType];
			NSString *artist = [info objectForKey:@"Artist"];
			NSString *title = [info objectForKey:@"Name"];
			return [NSString stringWithFormat:@"%@, by %@", title, artist];
		}
	}
	return nil;
}

- (NSArray *)MusicGetChildren
{
	// this repeats the list created in objectsForEntry, but executes MUCH faster than re-running that method
	NSMutableArray *children = [NSMutableArray arrayWithCapacity:1];
	if ([[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicMonitorTracks"]) {
		QSObject *recents = [QSLib objectWithIdentifier:QSMusicRecentTracksBrowser];
		if (recents) {
			[children addObject:[QSLib objectWithIdentifier:QSMusicRecentTracksBrowser]];
		}
	}
	QSAction *showCurrentTrack = (QSAction *)[QSLib objectWithIdentifier:@"QSMusicShowCurrentTrack"];
	if (showCurrentTrack) {
		[children addObject:showCurrentTrack];
	}
	[children addObjectsFromArray:[self browseMasters]];
	[children addObjectsFromArray:[QSLib arrayForType:QSMusicPlaylistIDPboardType]];
	return children;
}

- (BOOL)loadChildrenForObject:(QSObject *)object {
	if ([[object primaryType] isEqualToString:QSFilePathType]) {
		NSArray *children = [self MusicGetChildren];
		[object setChildren:children];
		return YES; 	
	}
	
	NSArray *children = [self childrenForObject:object];
	
	if (children) {
		[object setChildren:children];
		return YES;  
	}
	return NO;
}

- (QSObject *)browserObjectForTrack:(NSDictionary *)trackDict andCriteria:(NSString *)rootType {
	NSString *value = nil;
	if ([rootType isEqualToString:@"Artist"] && [trackDict objectForKey:@"Album Artist"]) {
		value = [trackDict objectForKey:@"Album Artist"];
	} else {
		value = [trackDict objectForKey:rootType];
	}
	if (!value) return nil;
	id newObject;
	NSMutableDictionary *childCriteria = [NSMutableDictionary dictionaryWithObjectsAndKeys:
		[NSDictionary dictionaryWithObject:value forKey:rootType] , @"Criteria",
		[[QSMusicDatabase sharedInstance] nextSortForCriteria:rootType] , @"Result", rootType, @"Type", nil];
	newObject = [QSObject objectWithName:value];
	[newObject setObject:childCriteria forType:QSMusicBrowserPboardType];  
	[newObject setPrimaryType:QSMusicBrowserPboardType];
	return newObject;
}

- (NSArray *)childrenForObject:(QSObject *)object {
	if ([[object primaryType] isEqualToString:QSMusicTrackIDPboardType]) {
		
		NSDictionary *trackDict = [object objectForType:QSMusicTrackIDPboardType];
		
		NSArray *sortTags = [NSArray arrayWithObjects:@"Genre", @"Artist", @"Composer", @"Album", nil]; 	
		
		
		NSMutableArray *objects = [NSMutableArray arrayWithCapacity:1];
		QSObject *newObject = nil;
		for (NSString *rootType in sortTags) {
			newObject = [self browserObjectForTrack:trackDict andCriteria:rootType];
			if (newObject)
				[objects addObject:newObject];
		}
		return objects;
		
		
	} else  if ([[object primaryType] isEqualToString:QSMusicPlaylistIDPboardType]) {
		NSDictionary *playlistDict = [[QSMusicDatabase sharedInstance] playlistInfoForID:[object objectForType:QSMusicPlaylistIDPboardType]];
		NSMutableArray *objects = [NSMutableArray arrayWithCapacity:1];
		
		NSArray *trackIDs = [[playlistDict objectForKey:@"Playlist Items"] valueForKeyPath:@"Track ID.stringValue"];
		
		NSArray *tracks = [[QSMusicDatabase sharedInstance] trackInfoForIDs:trackIDs];
		for (NSDictionary *currentTrack in tracks) {
			id object = [[QSMusicDatabase sharedInstance] trackObjectForInfo:currentTrack inPlaylist:[playlistDict objectForKey:@"Playlist Persistent ID"]];
			if (object) [objects addObject:object];
			else NSLog(@"Ignoring Track %@", currentTrack);
		}
		return objects;
	} else if ([[object primaryType] isEqualToString:QSMusicBrowserPboardType]) {
		if ([[object identifier] isEqualToString:QSMusicRecentTracksBrowser])
			return [self recentTrackObjects];
		
		NSArray *criterion = [object arrayForType:QSMusicBrowserPboardType];
		NSMutableArray *children = [NSMutableArray array];
		for (NSDictionary *criteria in criterion) {
			[children addObjectsFromArray:[self childrenForBrowseCriteria:criteria]];
		}
		return children;
	}
	return nil;
}

- (NSArray *)childrenForBrowseCriteria:(NSDictionary *)browseDict {
	NSDictionary *criteriaDict = [browseDict objectForKey:@"Criteria"];
	NSString *displayType = [browseDict objectForKey:@"Result"];
	
	NSArray *trackArray = [[QSMusicDatabase sharedInstance] tracksMatchingCriteria:criteriaDict];
	
	//NSLog(@"%d items", [trackArray count]);
	
	NSDictionary *nextSort = [NSDictionary dictionaryWithObjectsAndKeys:
		@"Artist", @"Genre",
		@"Album", @"Artist",
		@"Album", @"Composer",
		@"Track", @"Album",
		@"Year", @"Album",
		nil];
	
	
	if (displayType) {
		if ([displayType isEqualToString:@"Track"]) {
			NSMutableArray *objects = [NSMutableArray arrayWithCapacity:1];  
			NSMutableArray *descriptors = [NSMutableArray array];
			//NSLog(@"count %d", [trackArray count]);
			if ([[criteriaDict allKeys] containsObject: @"Artist"] || [[criteriaDict allKeys] containsObject: @"Album"]) {
				[descriptors addObject:[[NSSortDescriptor alloc] initWithKey:@"Album" ascending:YES]];
				[descriptors addObject:[[NSSortDescriptor alloc] initWithKey:@"Disc Number" ascending:YES]];
				[descriptors addObject:[[NSSortDescriptor alloc] initWithKey:@"Track Number" ascending:YES]];
			} else {
				[descriptors addObject:[[NSSortDescriptor alloc] initWithKey:@"Name" ascending:YES]];
			}
			NSArray *sortedTracks = [trackArray sortedArrayUsingDescriptors:descriptors];
			for (NSDictionary *trackInfo in sortedTracks) {
				[objects addObject:[[QSMusicDatabase sharedInstance] trackObjectForInfo:trackInfo inPlaylist:nil]];
			}
			
			return objects;
			
		} else {
			NSArray *subsets = [[QSMusicDatabase sharedInstance] objectsForKey:displayType inArray:trackArray];
			
			NSMutableArray *objects = [NSMutableArray arrayWithCapacity:1];
			NSMutableArray *usedKeys = [NSMutableArray arrayWithCapacity:1];
			
			QSObject *newObject = nil;
			NSString *childSort = [nextSort objectForKey:displayType];
			if (!childSort)
				childSort = @"Track";
			
			NSMutableDictionary *childBrowseDict;
			 {
				childBrowseDict = [browseDict mutableCopy];
				if (!childBrowseDict) childBrowseDict = [NSMutableDictionary dictionaryWithCapacity:1];
				[childBrowseDict setObject:childSort forKey:@"Result"];
				[childBrowseDict setObject:displayType forKey:@"Type"];
				
				NSString *details = [[[childBrowseDict objectForKey:@"Criteria"] allValues] componentsJoinedByString:[NSString stringWithFormat:@" %C ", (unsigned short)0x25B8]];
				NSString *name = [NSString stringWithFormat:@"All %@s", displayType];
				
				if (details) name = [name stringByAppendingFormat:@" (%@) ", details];
				newObject = [QSObject objectWithName:name];
				[newObject setObject:childBrowseDict forType:QSMusicBrowserPboardType];
				[newObject setPrimaryType:QSMusicBrowserPboardType];
				[objects addObject:newObject];  
			}
			
			for (NSString *thisItem in subsets) {
				if ([usedKeys containsObject:[thisItem lowercaseString]]) continue;
				childBrowseDict = [NSMutableDictionary dictionaryWithCapacity:1];
				
				NSMutableDictionary *childCriteriaDict = [criteriaDict mutableCopy];
				if (!childCriteriaDict) childCriteriaDict = [NSMutableDictionary dictionaryWithCapacity:1];
				[childCriteriaDict setObject:thisItem forKey:displayType];
				
				[childBrowseDict setObject:displayType forKey:@"Type"];
				[childBrowseDict setObject:childSort forKey:@"Result"];
				[childBrowseDict setObject:childCriteriaDict forKey:@"Criteria"];
				newObject = [QSObject objectWithName:thisItem];
				[newObject setObject:childBrowseDict forType:QSMusicBrowserPboardType];  
				[newObject setPrimaryType:QSMusicBrowserPboardType];
				
				[usedKeys addObject:[thisItem lowercaseString]];
				[objects addObject:newObject];  
			}
			
			return objects;
			
		}
		
	} else {
		return [self browseMasters];
	}
}

- (NSArray *)browseMasters {
	NSArray *sortTags = [NSArray arrayWithObjects:@"Genre", @"Artist", @"Composer", @"Album", @"Track", nil]; 	
	NSMutableArray *objects = [NSMutableArray arrayWithCapacity:1];
	QSObject *newObject = nil;
	for (NSString *rootType in sortTags) {
		NSMutableDictionary *childCriteria = [NSMutableDictionary dictionaryWithObjectsAndKeys:rootType, @"Result", rootType, @"Type", nil];
		newObject = [QSObject objectWithName:[NSString stringWithFormat:@"Browse %@s", rootType]];
		[newObject setObject:childCriteria forType:QSMusicBrowserPboardType];  
		[newObject setPrimaryType:QSMusicBrowserPboardType];
		[objects addObject:newObject];
	}
	return objects;
}

#pragma mark Scripting Bridge delegate

- (id)eventDidFail:(const AppleEvent *)event withError:(NSError *)error
{
    NSLog(@"Music Communication Error: %@", [error localizedDescription]);
    return nil;
}

@end

@implementation QSMusicControlSource

- (instancetype)init
{
    self = [super init];
    if (self) {
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(checkForRelaunch:) name:@"QSProcessMonitorApplicationLaunched" object:nil];
    }
    return self;
}

- (void)checkForRelaunch:(NSNotification *)note {
    NSString *launchedApp = note.userInfo[@"NSApplicationBundleIdentifier"];
    if ([launchedApp isEqualToString:@"com.apple.Music"]) {
        // rescan
        [[NSNotificationCenter defaultCenter] postNotificationName:QSCatalogSourceInvalidated object:@"QSMusicControlSource"];
        [[NSNotificationCenter defaultCenter] postNotificationName:QSCatalogSourceInvalidated object:@"QSMusicEQPresets"];
        [[NSNotificationCenter defaultCenter] postNotificationName:QSCatalogSourceInvalidated object:@"QSMusicAirPlayDevices"];
    }
}

- (BOOL)indexIsValidFromDate:(NSDate *)indexDate forEntry:(NSDictionary *)theEntry {
	// rescan only if the indexDate is prior to the last launch
	NSDate *launched = [[NSRunningApplication currentApplication] launchDate];
	if (launched) {
		return ([launched compare:indexDate] == NSOrderedAscending);
	} else {
		// Quicksilver wasn't launched by LaunchServices - date unknown - rescan to be safe
		return NO;
	}
}

- (BOOL)entryCanBeIndexed:(NSDictionary *)theEntry
{
    // make sure controls are rescanned on every launch, not read from disk
    return NO;
}

- (NSArray *)objectsForEntry:(NSDictionary *)theEntry
{
	NSMutableArray *controlObjects = [NSMutableArray arrayWithCapacity:1];
	QSCommand *command = nil;
	NSDictionary *commandDict = nil;
	QSAction *newObject = nil;
	NSString *actionID = nil;
	NSDictionary *actionDict = nil;
	// create catalog objects using info specified in the plist (under QSCommands)
	NSArray *controls = [NSArray arrayWithObjects:@"QSMusicShowTrackNotification", @"QSMusicPlayPauseCommand", @"QSMusicPlayCommand", @"QSMusicPauseCommand", @"QSMusicStopCommand", @"QSMusicIncreaseVolume", @"QSMusicDecreaseVolume", @"QSMusicMute", @"QSMusicPreviousSongCommand", @"QSMusicNextSongCommand", @"QSMusicIncreaseRating", @"QSMusicDecreaseRating", @"QSMusicSetRating0", @"QSMusicSetRating1", @"QSMusicSetRating2", @"QSMusicSetRating3", @"QSMusicSetRating4", @"QSMusicSetRating5", @"QSMusicEQToggleCommand", nil];
	for (NSString *control in controls) {
		command = [QSCommand commandWithIdentifier:control];
		if (command) {
			commandDict = [command commandDict];
			actionID = [commandDict objectForKey:@"directID"];
			actionDict = [[[commandDict objectForKey:@"directArchive"] objectForKey:@"data"] objectForKey:QSActionType];
			if (actionDict) {
				newObject = [QSAction actionWithDictionary:actionDict identifier:actionID];
				[controlObjects addObject:newObject];
			}
		}
	}
	return controlObjects;
}

@end

@implementation QSMusicEQPresets

- (BOOL)indexIsValidFromDate:(NSDate *)indexDate forEntry:(NSDictionary *)theEntry
{
	NSString *sourceFile = [@"~/Library/Preferences/com.apple.Music.eq.plist" stringByExpandingTildeInPath];
	// get the last modified date on the source file
	NSFileManager *manager = [NSFileManager defaultManager];
	if (![manager fileExistsAtPath:sourceFile isDirectory:NULL]) {
		return YES;
	}
	NSDate *modDate = [[manager attributesOfItemAtPath:sourceFile error:NULL] fileModificationDate];
	// compare dates and return whether or not the entry should be rescanned
	if ([indexDate compare:modDate] == NSOrderedAscending) {
		NSLog(@"rescanning EQ presets");
		return NO;
	}
	// don't rescan by default
	return YES;
}

- (BOOL)entryCanBeIndexed:(NSDictionary *)theEntry
{
    return NO;
}

- (NSArray *)objectsForEntry:(NSDictionary *)theEntry
{
	MusicApplication *Music = QSMusic();
	if ([Music isRunning]) {
		NSArray *EQPresets = [[Music EQPresets] get];
		QSObject *newObject = nil;
		NSMutableArray *objects = [NSMutableArray arrayWithCapacity:[EQPresets count]];
		for (MusicEQPreset *eq in EQPresets) {
			NSString *name = [eq name];
			newObject = [QSObject makeObjectWithIdentifier:[NSString stringWithFormat:@"Music Preset:%@", name]];
			[newObject setName:[NSString stringWithFormat:@"%@ Equalizer Preset", name]];
			[newObject setDetails:@"Music Equalizer Preset"];
			[newObject setObject:eq forType:QSMusicEQPresetType];
			[objects addObject:newObject];
		}
		return objects;
	}
	return nil;
}

- (void)setQuickIconForObject:(QSObject *)object
{
	[object setIcon:[QSResourceManager imageNamed:@"MusicEQ"]];
}

@end

@implementation QSMusicAirPlayDevices

- (BOOL)indexIsValidFromDate:(NSDate *)indexDate forEntry:(NSDictionary *)theEntry
{
    // rescan only if the indexDate is prior to the last launch
    NSDate *launched = [[NSRunningApplication currentApplication] launchDate];
    if (launched) {
        return ([launched compare:indexDate] == NSOrderedAscending);
    } else {
        // Quicksilver wasn't launched by LaunchServices - date unknown - rescan to be safe
        return NO;
    }
}

- (BOOL)entryCanBeIndexed:(NSDictionary *)theEntry
{
    // make sure devices are rescanned on every launch, not read from disk
    return NO;
}

- (NSArray *)objectsForEntry:(NSDictionary *)theEntry
{
    MusicApplication *Music = QSMusic();
    if ([Music isRunning]) {
        NSArray *AirPlayDevices = [[Music AirPlayDevices] get];
        QSObject *newObject = nil;
        NSMutableArray *objects = [NSMutableArray arrayWithCapacity:[AirPlayDevices count]];
        for (MusicAirPlayDevice *apd in AirPlayDevices) {
            NSString *name = [apd name];
            newObject = [QSObject makeObjectWithIdentifier:[NSString stringWithFormat:@"Music AirPlay:%@", name]];
            [newObject setName:name];
            [newObject setDetails:@"Music AirPlay Device"];
            [newObject setObject:apd forType:QSMusicAirPlayDeviceType];
            [objects addObject:newObject];
        }
        return objects;
    }
    return nil;
}

@end
