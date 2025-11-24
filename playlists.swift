// swift-tools-version:5.5.0
import iTunesLibrary

let library = try ITLibrary(apiVersion: "1.1")
let playlists = library.allPlaylists

for playlist in playlists {
    for item in playlist.items {
    print("\(item.title) by \(item.artist?.name ?? "<blank>") from playlist \(playlist.name)")
    }
}
