//
//  QSMusicBridge.h
//  MusicPlugIn
//
//  Created by Nicholas Jitkoff on 1/22/05.
//  Copyright 2005 __MyCompanyName__. All rights reserved.
//

#import "Music.h"

MusicApplication *QSMusic(void);  // returns the Music application
MusicSource *QSMusicLibrary(void); // returns the main Library "source" (the container for all playlists)
MusicPlaylist *QSMusicPlaylist(void); // returns the playlist containing all music
