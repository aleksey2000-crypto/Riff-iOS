import XCTest
@testable import Riff

final class LibraryTests: XCTestCase {
    func testQueueStaysInsideCollection() throws {
        let songs = try ["one","two"].map { try XCTUnwrap(Song(["title":$0,"id":$0])) }
        var queue = Queue(tracks:songs)
        XCTAssertFalse(queue.move(-1))
        XCTAssertTrue(queue.move(1))
        XCTAssertEqual(queue.current?.id,"two")
        XCTAssertFalse(queue.move(1))
        XCTAssertTrue(queue.move(-1))
    }
    func testCloudMetadata() {
        let song = Song(["id":42,"uri":"example","title":"Test","artwork":"cover","source":"youtube"])
        XCTAssertEqual(song?.id,"42")
        XCTAssertEqual(song?.art,"cover")
        XCTAssertEqual(song?.platform,"youtube")
        XCTAssertNil(Song([:]))
    }
    func testLyrics() {
        XCTAssertEqual(Lyric.parse("[ar:demo]\n[01:00.50]B\n[00:02]A").map(\.time),[2,60.5])
    }
}

extension LibraryTests {
    func testQueueEditing() throws {
        let songs = try ["a","b","c","d"].map { try XCTUnwrap(Song(["title":$0,"id":$0])) }
        var queue = Queue(tracks:songs,index:2)
        queue.reorder(IndexSet(integer:0),to:4)
        XCTAssertEqual(queue.index,1)
        queue.reorder(IndexSet(integer:1),to:0)
        queue.remove(IndexSet([0,2]))
        XCTAssertEqual(queue.current?.id,"c")
        XCTAssertEqual(queue.tracks.count,3)
    }
    func testShare() throws {
        XCTAssertEqual(RiffLink.id(try XCTUnwrap(URL(string:"https://music.rifflrc.xyz/s/?abcdef0123-_"))),"abcdef0123-_")
        XCTAssertNil(RiffLink.id(try XCTUnwrap(URL(string:"https://other.example/s/?abcdef0123-_"))))
        XCTAssertNil(RiffLink.decode(["n":"Missing"]))
        XCTAssertEqual(RiffLink.decode(["n":"Track","i":"123","a":"Artist"])?.artist,"Artist")
    }
    func testImportedAlbumWithoutVideoID() {
        XCTAssertEqual(Song.imported(["title":"Demo","artist":"AB"])?.id,"match:AB Demo")
        XCTAssertNil(Song.imported([:]))
    }
    #if os(iOS)
    func testFavoriteMatching() {
        XCTAssertEqual(Song(["id":"x","title":"Тест (Official Video)","artist":"Ёж"])?.cloudKey,Song(["id":"y","title":"тест","artist":"еж"])?.cloudKey)
        XCTAssertTrue(Lyric.parse("[00:nan]invalid").isEmpty)
    }
    #endif
}

extension LibraryTests {
    func testDeviceTransferKeepsCurrentSong() throws {
        let songs = try (0..<120).map { try XCTUnwrap(Song(["id":String($0),"title":"Test"])) }
        for i in songs.indices {
            let slice = Queue(tracks:songs,index:i).transferSlice
            XCTAssertLessThanOrEqual(slice.songs.count,24)
            XCTAssertEqual(slice.songs[slice.index],songs[i])
        }
        XCTAssertTrue(Queue().transferSlice.songs.isEmpty)
    }
}

extension LibraryTests {
    func testCSV() throws {
        let tracks = try PlaylistFile.parse("Track Name;Artist Name(s)\n\"A; B\";\"My \"\"Band\"\"\"")
        XCTAssertEqual(tracks.first?.title,"A; B")
        XCTAssertEqual(tracks.first?.artist,"My \"Band\"")
    }
    func testPlaylistText() throws {
        XCTAssertEqual(try PlaylistFile.parse("Группа — Трек\nгруппа - трек").count,1)
        XCTAssertThrowsError(try PlaylistFile.parse("broken"))
    }
    func testJSONPlaylist() throws {
        let rows = try PlaylistFile.parse(#"{"items":[{"track":{"name":"Song","artists":[{"name":"Test"},"B"]}}]}"#)
        XCTAssertEqual(rows.first?.artist,"Test, B")
    }
}

extension LibraryTests {
    func testMediaAddresses() throws {
        XCTAssertNil(MediaAddress.url(""))
        XCTAssertNil(MediaAddress.url("not a URL"))
        XCTAssertNil(MediaAddress.url("file:///tmp/song"))
        XCTAssertEqual(MediaAddress.url("/api/riff/tv/audio-proxy?q=a%2Bb")?.query,"q=a%2Bb")
        let song = try XCTUnwrap(Song(["id":"abcdefghijk","title":"Demo","artwork":"null","thumbnail":"//example.org/a.jpg"]))
        XCTAssertEqual(song.coverURLs.compactMap { $0.host },["example.org","i.ytimg.com"])
    }
}
