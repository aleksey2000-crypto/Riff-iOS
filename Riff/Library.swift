import Foundation

struct Song: Identifiable, Equatable, Codable {
    let id, title, artist, art, uri, platform: String
    let duration: Double
    init?(_ row: [String: Any]) {
        func string(_ keys: String...) -> String {
            for key in keys {
                if let v = row[key] as? String, !v.isEmpty { return v }
                if let v = row[key] as? NSNumber { return v.stringValue }
            }
            return ""
        }
        title = string("title","name")
        artist = string("artist","uploader")
        art = string("artwork","thumbnail","cover")
        uri = string("uri","url","id")
        id = string("id","uri","url")
        let seconds = Double(string("duration")) ?? 0
        duration = seconds.isFinite && seconds > 0 && seconds < 86400 ? seconds : 0
        let src = string("platform","source")
        platform = src.isEmpty ? "ytmusic" : src
        guard !title.isEmpty, !id.isEmpty else { return nil }
    }
    var parameters: [String:String] {
        ["id":id,"url":uri,"title":title,"artist":artist,"platform":platform,"duration":String(Int(duration)),"q":artist+" "+title]
    }
}

struct Lyric: Equatable {
    let time: Double
    let text: String
    static func parse(_ raw: String) -> [Lyric] {
        raw.components(separatedBy: .newlines).compactMap { line -> Lyric? in
            guard line.hasPrefix("["), let end = line.firstIndex(of: "]") else { return nil }
            let parts = line[..<end].dropFirst().split(separator: ":")
            guard parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) else { return nil }
            return Lyric(time: 60*m+s, text: String(line[line.index(after:end)...]))
        }.sorted { $0.time < $1.time }
    }
}

struct Queue {
    var tracks: [Song] = []
    var index = 0
    var current: Song? { tracks.indices.contains(index) ? tracks[index] : nil }
    mutating func move(_ delta: Int) -> Bool {
        guard tracks.indices.contains(index + delta) else { return false }
        index += delta
        return true
    }
}
