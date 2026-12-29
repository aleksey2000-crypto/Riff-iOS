import Foundation

typealias Object = [String:Any]

enum MediaAddress {
    static let base = URL(string:"https://92.5.154.152.nip.io")!
    static func url(_ raw:String) -> URL? {
        let value = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard value.hasPrefix("/") || value.lowercased().hasPrefix("https://"),
              let url = URL(string:value,relativeTo:base)?.absoluteURL,
              url.scheme?.lowercased() == "https", url.host != nil, url.user == nil,
              url.path != "/" else { return nil }
        return url
    }
}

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
        art = ["artwork","thumbnail","cover","artworkUrl","coverUrl","image","artwork_url"]
            .compactMap { row[$0] as? String }.compactMap(MediaAddress.url).first?.absoluteString ?? string("artwork","thumbnail","cover")
        uri = string("uri","url","id")
        id = string("id","uri","url")
        let seconds = Double(string("duration")) ?? 0
        duration = seconds.isFinite && seconds > 0 && seconds < 86400 ? seconds : 0
        let src = string("platform","source")
        platform = src.isEmpty ? "ytmusic" : src
        guard !title.isEmpty, !id.isEmpty else { return nil }
    }
    var coverURLs:[URL] {
        var urls = [MediaAddress.url(art)].compactMap { $0 }
        let host = URLComponents(string:uri)?.host?.lowercased() ?? ""
        let parts = URLComponents(string:uri)
        let video = parts?.queryItems?.first(where:{ $0.name == "v" })?.value
        if platform.lowercased().hasPrefix("yt") || platform.lowercased().contains("youtube") || host.hasSuffix(".youtube.com") || host == "youtu.be" {
            for key in [video ?? "",id,uri,parts?.url?.lastPathComponent ?? ""] {
                let code = String(key.split(separator:":").last ?? "")
                guard code.range(of:"^[A-Za-z0-9_-]{11}$",options:.regularExpression) != nil else { continue }
                if let url = URL(string:"https://i.ytimg.com/vi/\(code)/hqdefault.jpg"), !urls.contains(url) { urls.append(url) }
                break
            }
        }
        return urls
    }
    static func imported(_ row:Object) -> Song? {
        if let song = Song(row) { return song }
        guard let title = row["title"] as? String, !title.isEmpty else { return nil }
        var data = row
        data["id"] = "match:" + (row["artist"] as? String ?? "") + " " + title
        data["source"] = "match"
        return Song(data)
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
            guard parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]),m.isFinite,m >= 0,m < 1440,s >= 0,s < 60 else { return nil }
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

enum RiffLink {
    static func id(_ url:URL) -> String? {
        guard url.scheme == "https",url.host == "music.rifflrc.xyz",
            ["/s/","/s"].contains(url.path),let code = url.query,code.count == 12,
            code.range(of:"^[A-Za-z0-9_-]+$",options:.regularExpression) != nil else { return nil }
        return code
    }
    static func decode(_ row:Object) -> Song? {
        guard let id = row["i"] as? String, let title = row["n"] as? String else { return nil }
        return Song(["id":id,"uri":row["r"] as? String ?? id,"title":title,
                     "artist":row["a"] as? String ?? "","source":row["s"] as? String ?? "ytmusic"])
    }
}

extension Queue {
    mutating func remove(_ offsets:IndexSet) {
        for i in offsets.reversed() where tracks.indices.contains(i) && i != index {
            tracks.remove(at:i)
            if i < index { index -= 1 }
        }
    }
    mutating func reorder(_ offsets:IndexSet, to target:Int) {
        guard (0...tracks.count).contains(target), offsets.allSatisfy(tracks.indices.contains) else { return }
        let moved = offsets.map { tracks[$0] }
        let start = target - offsets.filter { $0 < target }.count
        if let at = offsets.firstIndex(of:index) {
            index = start + offsets.distance(from:offsets.startIndex,to:at)
        } else {
            index -= offsets.filter { $0 < index }.count
            if start <= index { index += moved.count }
        }
        for i in offsets.reversed() { tracks.remove(at:i) }
        tracks.insert(contentsOf:moved,at:start)
    }
}

extension Queue {
    var transferSlice: (songs:[Song], index:Int) {
        guard current != nil else { return ([],0) }
        let start = max(0,index-4)
        return (Array(tracks.dropFirst(start).prefix(24)),index-start)
    }
}

enum PlaylistFile {
    static func parse(_ raw:String) throws -> [Song] {
        let text = raw.trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:"\u{feff}")))
        var songs:[Song] = []
        var seen = Set<String>()
        func add(_ name:String,_ performer:String) {
            let title = name.trimmingCharacters(in:.whitespacesAndNewlines)
            let artist = performer.trimmingCharacters(in:.whitespacesAndNewlines)
            guard !title.isEmpty,!artist.isEmpty,songs.count < 1000,
                  seen.insert(artist.lowercased()+"\n"+title.lowercased()).inserted,
                  let song = Song.imported(["title":title,"artist":artist]) else { return }
            songs.append(song)
        }
        func walk(_ value:Any,depth:Int) {
            guard depth < 32,songs.count < 1000 else { return }
            if let list = value as? [Any] { for item in list { walk(item,depth:depth+1) };return }
            guard let row = value as? Object else { return }
            let title = ["trackName","title","name"].compactMap { row[$0] as? String }.first
            let credit = ["artistName","artist","artist_name"].compactMap { row[$0] as? String }.first
            let names = (row["artists"] as? [Any] ?? []).compactMap { ($0 as? Object)?["name"] as? String ?? $0 as? String }
            let artist = credit ?? names.joined(separator:", ")
            if let title,!artist.isEmpty { add(title,artist) }
            else { for child in row.values { walk(child,depth:depth+1) } }
        }
        if text.hasPrefix("{") || text.hasPrefix("[") {
            walk(try JSONSerialization.jsonObject(with:Data(text.utf8)),depth:0)
        } else {
            let lines = text.components(separatedBy:.newlines).filter { !$0.isEmpty }
            let header = lines.first ?? ""
            let separator:Character = header.filter{$0 == ";"}.count > header.filter{$0 == ","}.count ? ";" : ","
            func cells(_ line:String) -> [String] {
                var fields:[String] = [], quoted = false, field = ""
                let chars = Array(line)
                var i = 0
                while i < chars.count {
                    let c = chars[i]
                    if c == "\"" {
                        if quoted && i+1 < chars.count && chars[i+1] == "\"" { field.append(c); i += 1 }
                        else { quoted.toggle() }
                    } else if c == separator && !quoted { fields.append(field);field = "" }
                    else { field.append(c) }
                    i += 1
                }
                return (fields+[field]).map{$0.trimmingCharacters(in:.whitespaces)}
            }
            let keys = cells(header.lowercased())
            let title = keys.firstIndex { ["title","track name","track_name","trackname","название","название трека","name"].contains($0) }
            let artist = keys.firstIndex { ["artist","artists","artist name(s)","artist name","artist_name","artistname","исполнитель"].contains($0) }
            if let title,let artist {
                for line in lines.dropFirst() {
                    let row = cells(line)
                    if row.count > max(title,artist) { add(row[title],row[artist]) }
                }
            } else {
                for line in lines {
                    if let r = line.range(of:#"\s+[—–-]\s+"#,options:.regularExpression) {
                        add(String(line[r.upperBound...]),String(line[..<r.lowerBound]))
                    }
                }
            }
        }
        if songs.isEmpty { throw URLError(.cannotParseResponse) }
        return songs
    }
}
