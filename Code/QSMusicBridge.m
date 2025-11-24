//
//  QSMusicBridge.m
//  MusicPlugIn
//
//  Created by Nicholas Jitkoff on 1/22/05.
//  Copyright 2005 __MyCompanyName__. All rights reserved.
//

#import "QSMusicBridge.h"

static MusicApplication *Music;

MusicApplication *QSMusic()
{
	if (!Music) {
		Music = [SBApplication applicationWithBundleIdentifier:@"com.apple.Music"];
	}
	return Music;
}

MusicSource *QSMusicLibrary()
{
	NSArray *librarySource = [[[QSMusic() sources] get] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"kind == %i", MusicESrcLibrary]];
	if ([[librarySource objectAtIndex:0] exists]) {
		return [librarySource objectAtIndex:0];
	}
	return nil;
}

MusicPlaylist *QSMusicPlaylist()
{
	NSArray *MusicPlaylists = [[[QSMusicLibrary() playlists] get] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"specialKind == %i", MusicESpKMusic]];
	if ([[MusicPlaylists objectAtIndex:0] exists]) {
		return [MusicPlaylists objectAtIndex:0];
	}
	return nil;
}
