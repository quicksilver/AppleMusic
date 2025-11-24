//
//  QSMusicActionProvider.m
//  MusicPlugIn
//
//  Created by Nicholas Jitkoff on 1/22/05.
//  Copyright 2005 __MyCompanyName__. All rights reserved.
//

#import "QSMusicActionProvider.h"

@implementation QSMusicActionProvider
- (id)init {
	if (self = [super init]) {
		_Music = QSMusic();
	}
	return self;
}

/*
 - (QSObject *)appendItem:(QSObject *)dObject { 
	 if ([dObject objectForType:QSMusicBrowserPboardType])
		 [self playBrowser:dObject append:YES];
	 if ([dObject objectForType:QSMusicTrackIDPboardType])
		 [self playTrack:dObject append:YES];
	 return nil;
 }
 */

#pragma mark - Standard Music actions

- (QSObject *)playItem:(QSObject *)dObject { 
	if ([dObject containsType:QSMusicPlaylistIDPboardType]) {
		[self playPlaylist:dObject];
	} else if ([dObject containsType:QSMusicBrowserPboardType]) {
		[self playBrowser:dObject];
	} else if ([dObject containsType:QSMusicTrackIDPboardType]) {
		[self playTrack:dObject append:NO];
	}
	return nil;
}

- (void)playBrowser:(QSObject *)dObject
{
	NSArray *tracksToPlay = [self trackObjectsFromQSObject:dObject];
    [self playUsingDynamicPlaylist:tracksToPlay];
}

- (void)playTrack:(QSObject *)dObject append:(BOOL)append {
	NSDictionary *errorDict = nil;
	
	// get MusicTrack objects to represent each track
	NSArray *trackResult = [self trackObjectsFromQSObject:dObject];
	
	if (append) {
		MusicPlaylist *qs = [[QSMusicLibrary() userPlaylists] objectWithName:QSMusicDynamicPlaylist];
        for (MusicTrack *track in trackResult) {
            [track duplicateTo:qs];
        }
	} else {
		NSString *playlist = [dObject objectForMeta:@"QSMusicSourcePlaylist"];
		if (playlist) {
			/* Tracks play in the context of the music library by default. To get it
			   to play in the context of a playlist, we have to get an object representing
			   the playlist, then get a track object from that playlist's tracks.
			*/
			NSPredicate *findContainer = [NSPredicate predicateWithFormat:@"persistentID == %@", playlist];
			MusicPlaylist *container = [[[QSMusicLibrary() userPlaylists] filteredArrayUsingPredicate:findContainer] objectAtIndex:0];
			// ignore all but the first track
			NSString *trackInPlaylistID = [[trackResult objectAtIndex:0] persistentID];
			NSPredicate *findTrack = [NSPredicate predicateWithFormat:@"persistentID == %@", trackInPlaylistID];
			MusicTrack *trackInPlaylist = [[[container tracks] filteredArrayUsingPredicate:findTrack] objectAtIndex:0];
			[trackInPlaylist playOnce:NO];
		} else {
			if ([trackResult count] == 1) {
				// for a single track, just play
				if ([[trackResult lastObject] videoKind] != MusicEVdKNone) {
					// give Music focus when playing a video
					[[self Music] activate];
				}
				[[trackResult lastObject] playOnce:YES];
			} else {
				// for multiple tracks, create a playlist and play
				[self playUsingDynamicPlaylist:trackResult];
			}
		}
	}
	if (errorDict) {NSLog(@"Error: %@", errorDict);}
}

- (void)playUsingDynamicPlaylist:(NSArray *)trackList
{
	MusicSource *library = QSMusicLibrary();
	MusicPlaylist *qs = [[library userPlaylists] objectWithName:QSMusicDynamicPlaylist];
	if ([qs exists]) {
		// clear the old list
		[[qs tracks] removeAllObjects];
	} else {
		// create the dynamic playlist
        @try {
            qs = [[[[self Music] classForScriptingClass:@"playlist"] alloc] init];
            [[library userPlaylists] insertObject:qs atIndex:0];
            [qs setName:QSMusicDynamicPlaylist];
        }
        @catch (NSException *exception) {
            NSLog(@"Unable to create Quicksilver playlist. Music was not responding.");
            return;
        }
	}
	// filter out booklets, Music LP, and (optionally) videos
	BOOL skipVideos = ![[NSUserDefaults standardUserDefaults] boolForKey:@"QSMusicIncludeVideos"];
	NSString *filterString = [NSString stringWithFormat:@"kind != '%@' AND kind != '%@'", QSMusicBookletKind, QSMusicLPKind];
	if (skipVideos) {
		filterString = [filterString stringByAppendingFormat:@" AND videoKind == %i", MusicEVdKNone];
	}
	NSPredicate *trackFilter = [NSPredicate predicateWithFormat:filterString];
	//NSLog(@"playlist filter: %@", [trackFilter predicateFormat]);
	NSArray *songsOnly = [trackList filteredArrayUsingPredicate:trackFilter];
	if (skipVideos && [songsOnly count] == 0) {
		// no results when skipping videos
		// see if all tracks are videos, and if so, play them anyway
		NSPredicate *videoFilter = [NSPredicate predicateWithFormat:@"videoKind != %i", MusicEVdKNone];
		NSArray *videos = [trackList filteredArrayUsingPredicate:videoFilter];
		if ([videos count] == [trackList count]) {
			songsOnly = videos;
		}
	}
	// play the resulting tracks
    for (MusicTrack *track in songsOnly) {
        [track duplicateTo:qs];
    }
	[qs playOnce:YES];
}

- (void)playPlaylist:(QSObject *)dObject
{
	// Music can only play one at a time, so grab the last one
	QSObject *lastPlaylist = [[dObject splitObjects] lastObject];
	MusicPlaylist *playlist = [self playlistObjectFromQSObject:lastPlaylist];
	[playlist playOnce:YES];
}

- (QSObject *)appendTracks:(QSObject *)dObject toPlaylist:(QSObject *)iObject
{
	// get the tracks
	NSArray *trackResult = [self trackObjectsFromQSObject:dObject];
	// get the playlist
	NSArray *playlistResult = [[QSMusicLibrary() playlists] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"persistentID == %@", [iObject identifier]]];
	if ([playlistResult count] > 0) {
        for (MusicTrack *track in trackResult) {
            [track duplicateTo:[playlistResult lastObject]];
        }
	}
	return nil;
}

- (QSObject *)revealItem:(QSObject *)dObject
{
	[[self Music] activate];
	if ([dObject containsType:QSMusicPlaylistIDPboardType]) {
		[[self playlistObjectFromQSObject:dObject] reveal];
	} else if ([dObject containsType:QSMusicTrackIDPboardType]) {
		NSArray *trackResult = [self trackObjectsFromQSObject:dObject];
		MusicTrack *track = [trackResult lastObject];
		[track reveal];
	}
	return nil;
}

- (QSObject *)download:(QSObject *)dObject
{
	for (MusicTrack *track in [self trackObjectsFromQSObject:dObject]) {
		[track download];
	}
	return nil;
}

- (QSObject *)openBooklet:(QSObject *)dObject
{
	NSArray *itemsToCheck = [self trackObjectsFromQSObject:dObject];
	for (MusicFileTrack *track in itemsToCheck) {
		if ([[track kind] isEqualToString:QSMusicBookletKind]) {
			[[NSWorkspace sharedWorkspace] openURL:[track location]];
		}
	}
	return nil;
}

- (QSObject *)getLyrics:(QSObject *)dObject
{
	MusicTrack *track = [[self trackObjectsFromQSObject:dObject] lastObject];
	NSString *lyricsText = [track lyrics];
	if ([lyricsText length]) {
		NSString *name = [NSString stringWithFormat:@"Lyrics for %@", [track name]];
		QSObject *lyrics = [QSObject objectWithName:name];
		[lyrics setObject:lyricsText forType:QSTextType];
		[lyrics setPrimaryType:QSTextType];
		return lyrics;
	}
	return nil;
}

- (QSObject *)toggleShuffle:(QSObject *)dObject
{
	for (QSObject *qsplaylist in [dObject splitObjects]) {
		MusicPlaylist *playlist = [self playlistObjectFromQSObject:qsplaylist];
		if (playlist) {
			[playlist setShuffle:![playlist shuffle]];
		}
	}
	return nil;
}

- (QSObject *)toggleEnabled:(QSObject *)dObject
{
	for (MusicTrack *track in [self trackObjectsFromQSObject:dObject]) {
		[track setEnabled:![track enabled]];
	}
	return nil;
}

- (QSObject *)love:(QSObject *)dObject
{
	if ([dObject containsType:QSMusicPlaylistIDPboardType]) {
		MusicPlaylist *playlist = [self playlistObjectFromQSObject:dObject];
		[playlist setLoved:YES];
	} else {
		for (MusicTrack *track in [self trackObjectsFromQSObject:dObject]) {
			[track setLoved:YES];
		}
	}
	return nil;
}

- (QSObject *)dislike:(QSObject *)dObject
{
	if ([dObject containsType:QSMusicPlaylistIDPboardType]) {
		MusicPlaylist *playlist = [self playlistObjectFromQSObject:dObject];
		[playlist setDisliked:YES];
	} else {
		for (MusicTrack *track in [self trackObjectsFromQSObject:dObject]) {
			[track setDisliked:YES];
		}
	}
	return nil;
}

- (QSObject *)selectEQPreset:(QSObject *)dObject
{
	MusicEQPreset *eq = [dObject objectForType:QSMusicEQPresetType];
	if ([[self Music] isRunning] && ![[[self Music] currentEQPreset] isEqual:eq]) {
        [[self Music] setEQEnabled:YES];
		[[self Music] setCurrentEQPreset:eq];
	}
	return nil;
}

- (QSObject *)selectAirPlayDevices:(QSObject *)dObject
{
    NSArray *devices = [dObject arrayForType:QSMusicAirPlayDeviceType];
    [[self Music] setCurrentAirPlayDevices:devices];
    if ([[NSUserDefaults standardUserDefaults] objectForKey:@"QSDisableEQforAirPlay"]) {
        // turn off the EQ, unless switching back to "Computer"
        BOOL playingToComputer = NO;
        for (MusicAirPlayDevice *dev in devices) {
            if ([[dev name] isEqualToString:@"Computer"]) {
                playingToComputer = YES;
            }
        }
        if (playingToComputer && [devices count] == 1) {
            // switching back to computer, enable EQ
            [[self Music] setEQEnabled:YES];
        } else {
            // at least one remote device, disable EQ
            [[self Music] setEQEnabled:NO];
        }
    }
    return nil;
}

#pragma mark - Quicksilver validation

- (NSArray *)validActionsForDirectObject:(QSObject *)dObject indirectObject:(QSObject *)iObject {
	if ([dObject objectForType:QSMusicBrowserPboardType]) {
		NSDictionary *browseDict = [dObject objectForType:QSMusicBrowserPboardType];
		if (![browseDict objectForKey:@"Criteria"])
			return nil;
	}
	return [NSArray arrayWithObject:kQSMusicPlayItemAction];
}

- (NSArray *)validIndirectObjectsForAction:(NSString *)action directObject:(QSObject *)dObject
{
	if ([action isEqualToString:@"QSMusicAddToPlaylistAction"]) {
		return [QSLib scoredArrayForType:QSMusicPlaylistIDPboardType];
	}
	return nil;
}

#pragma mark - Internal helper methods

- (NSArray *)trackObjectsFromQSObject:(QSObject *)tracks
{
	NSArray *trackResult = nil;
	// get MusicTrack objects to represent each track
	if ([tracks containsType:QSMusicPlaylistIDPboardType]) {
		// from a playlist
		trackResult = (SBElementArray *)[[self playlistObjectFromQSObject:tracks] tracks];
	} else if ([tracks containsType:QSMusicBrowserPboardType]) {
		// from browsing in Quicksilver
		NSMutableArray *formatStrings = [NSMutableArray arrayWithCapacity:1];
		NSDictionary *browseDict = nil;
		NSDictionary *criteriaDict = nil;
		NSString *formatString = nil;
		NSMutableArray *criteria = [NSMutableArray arrayWithCapacity:2];
		SBElementArray *allTracks = [QSMusicPlaylis() tracks];
		// pre-fetch artist info
		NSArray *artists = [allTracks valueForKey:@"artist"];
		NSArray *albumArtists = [allTracks valueForKey:@"albumArtist"];
		NSMutableIndexSet *indexes = [NSMutableIndexSet indexSet];
		BOOL (^artistFilter)(NSString *, NSUInteger, BOOL *);
		BOOL first = YES;
		for (QSObject *browseResult in [tracks splitObjects]) {
			browseDict = [browseResult objectForType:QSMusicBrowserPboardType];
			criteriaDict = [browseDict objectForKey:@"Criteria"];
			
			// build a search query
			formatString = @"(";
			first = YES;
			for (NSString *criteriaKey in [criteriaDict allKeys]) {
				if ([criteriaKey isEqualToString:@"Artist"] && [[criteriaDict objectForKey:@"Artist"] isEqualToString:COMPILATION_STRING]) {
					// don't use "Compilations" as a criteria
					continue;
				}
                if ([criteriaKey isEqualToString:@"Artist"]) {
					// using albumArtist in a predicate is way too slow, so instead…
					// get indexes for tracks with a matching album artist or artist and move on
                    NSIndexSet *matches = nil;
                    NSString *artist = [criteriaDict objectForKey:criteriaKey];
					artistFilter = ^BOOL(NSString *thisArtist, NSUInteger index, BOOL *stop){
						return [thisArtist isEqualToString:artist];
					};
					matches = [artists indexesOfObjectsWithOptions:NSEnumerationConcurrent passingTest:artistFilter];
					[indexes addIndexes:matches];
					matches = [albumArtists indexesOfObjectsWithOptions:NSEnumerationConcurrent passingTest:artistFilter];
					[indexes addIndexes:matches];
                    // don't do anything else for artist criteria
					continue;
                }
				if ([criteriaDict objectForKey:criteriaKey]) {
					[criteria addObject:[criteriaKey lowercaseString]];
					[criteria addObject:[criteriaDict objectForKey:criteriaKey]];
					if (first) {
						first = NO;
					} else {
						formatString = [formatString stringByAppendingString:@" AND "];
					}
                    formatString = [formatString stringByAppendingString:@"%K == %@"];
				}
			}
			formatString = [formatString stringByAppendingString:@")"];
			[formatStrings addObject:formatString];
		}
        if ([criteria count]) {
            formatString = [formatStrings componentsJoinedByString:@" OR "];
            NSPredicate *trackFilter = [NSPredicate predicateWithFormat:formatString argumentArray:criteria];
            //NSLog(@"playlist filter: %@", [trackFilter predicateFormat]);
            // TODO see if we can get the results to be in the same order as the objects passed in
            if ([indexes count]) {
                // artist was one of the criteria
                // only filter tracks that had matching artist or album artist
                trackResult = [[allTracks objectsAtIndexes:indexes] filteredArrayUsingPredicate:trackFilter];
            } else {
                // filter all tracks
                // every message to this filtered array will be slow
                // calling `get` here limits the slowness to one operation
                trackResult = [(SBElementArray *)[allTracks filteredArrayUsingPredicate:trackFilter] get];
            }
        } else {
            // artist was the only criteria - no further filtering
            trackResult = [allTracks objectsAtIndexes:indexes];
        }
	} else if ([tracks containsType:QSMusicTrackIDPboardType]) {
		// from individual track objects
		NSString *searchFilter = @"persistentID == %@";
		NSArray *trackIDs = [[tracks splitObjects] arrayByPerformingSelector:@selector(identifier)];
		NSMutableArray *filters = [NSMutableArray arrayWithCapacity:[tracks count]];
		for (NSUInteger i = 0; i < [tracks count]; i++) {
			[filters addObject:searchFilter];
		}
		searchFilter = [filters componentsJoinedByString:@" OR "];
		MusicLibraryPlaylist *libraryPlaylist = QSMusicPlaylis();
		trackResult = (SBElementArray *)[[libraryPlaylist tracks] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:searchFilter argumentArray:trackIDs]];
	}
    return trackResult;
}

- (MusicPlaylist *)playlistObjectFromQSObject:(QSObject *)playlist
{
	NSArray *playlistResult = [[QSMusicLibrary() playlists] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"persistentID == %@", [playlist identifier]]];
	if ([playlistResult count] > 0) {
		return [playlistResult objectAtIndex:0];
	}
	return nil;
}

- (void)manaullyAppendTrack:(MusicTrack *)track toPlaylist:(MusicPlaylist *)playlist
{
	[track sendEvent:'core' id:'clon' parameters:'insh', playlist, 0];
}

@end

@implementation QSMusicControlProvider

- (id)init {
	if (self = [super init]) {
		_Music = QSMusic();
	}
	return self;
}

- (void)play
{
    if ([[self Music] respondsToSelector:@selector(playOnce:)]) {
        [[self Music] playOnce:YES];
    } else if ([[self Music] playerState] != MusicEPlSPlaying) {
        [[self Music] playpause];
    }
}

- (void)pause
{
	[[self Music] pause];
}

- (void)togglePlayPause
{
	[[self Music] playpause];
}

- (void)stop
{
	[[self Music] stop];
}

- (void)next
{
	[[self Music] nextTrack];
}

- (void)previous
{
	[[self Music] backTrack];
}

- (void)volumeIncrease
{
	[[self Music] setSoundVolume:[[self Music] soundVolume] + 5];
}

- (void)volumeDecrease
{
	[[self Music] setSoundVolume:[[self Music] soundVolume] - 5];
}

- (void)volumeMute
{
	[[self Music] setMute:![[self Music] mute]];
}

- (void)ratingIncrease
{
	MusicTrack *track = [[self Music] currentTrack];
	if ([track rating] < 100) {
		[track setRating:[track rating] + 20];
	}
}

- (void)ratingDecrease
{
	MusicTrack *track = [[self Music] currentTrack];
	if ([track rating] > 0) {
		[track setRating:[track rating] - 20];
	}
}

- (void)rating0
{
	[[[self Music] currentTrack] setRating:0];
}

- (void)rating1
{
	[[[self Music] currentTrack] setRating:20];
}

- (void)rating2
{
	[[[self Music] currentTrack] setRating:40];
}

- (void)rating3
{
	[[[self Music] currentTrack] setRating:60];
}

- (void)rating4
{
	[[[self Music] currentTrack] setRating:80];
}

- (void)rating5
{
	[[[self Music] currentTrack] setRating:100];
}

- (void)equalizerToggle
{
    [[self Music] setEQEnabled:![[self Music] EQEnabled]];
}

@end
