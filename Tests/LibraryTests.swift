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
