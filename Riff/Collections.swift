import Foundation
import CryptoKit

struct CollectionRow: Identifiable {
    let id, name: String
    let songs: [Song]
}
extension Song {
    var cloudKey: String {
        func clean(_ text:String) -> String {
            text.lowercased().replacingOccurrences(of:"ё",with:"е").filter { $0.isLetter || $0.isNumber }
        }
        let name = title.replacingOccurrences(of:#"(?i)\.(mp3|m4a|flac|wav|ogg)$"#,with:"",options:.regularExpression)
            .replacingOccurrences(of:#"(?i)\s*[\[(](?:official|audio|lyrics|video|visualizer|hd|4k)[^\])]*[\])]"#,with:"",options:.regularExpression)
        return "favorite:" + SHA256.hash(data:Data((clean(artist)+"\n"+clean(name)).utf8)).map { String(format:"%02x",$0) }.joined()
    }
    var payload:Object {
        ["id":id,"title":title,"artist":artist,"duration":duration,"artwork":art,"source":platform,"uri":uri]
    }
}
extension Music {
    #if DEBUG && targetEnvironment(simulator)
    func seedPreview() {
        let names = ["Город после дождя","Радиоволна","Лунный свет","Сигнал","Зеркало","Звёздная пыль","Кассета","Океан"]
        let artists = ["Тихий берег","Кира Север","Форма","Семь минут"]
        chart = names.enumerated().compactMap { i,title in
            Song(["id":"demo\(i)","title":title,"artist":artists[i%4],"duration":198])
        }
        wave = Array(chart.reversed())
        likes = Array(chart.prefix(5))
        history = Array(chart.suffix(3))
        mixes = [CollectionRow(id:"mix",name:"Вечерний микс",songs:wave),CollectionRow(id:"second",name:"В дороге",songs:likes)]
        play(chart,0)
        playing = false
    }
    #endif

    func readCollections() async {
        do {
            var offset = 0
            var recent: [(Double,Song)] = []
            var favorites: [(Double,Song)] = []
            var daily:[CollectionRow] = []
            var negatives:[Song] = []
            while true {
                let result = try await request("/api/riff/sync",["limit":"500","offset":String(offset)])
                guard let rows = result["rows"] as? [Object] else { return }
                for row in rows {
                    guard let key = row["key"] as? String,let v = row["value"] as? Object else { continue }
                    if key == "music:daily-mixes" {
                        for (i,item) in (v["mixes"] as? [Object] ?? []).enumerated() {
                            let songs = (item["tracks"] as? [Object] ?? []).compactMap(Song.init)
                            if !songs.isEmpty { daily.append(CollectionRow(id:String(i),name:item["name"] as? String ?? item["title"] as? String ?? "Микс \(i+1)",songs:songs)) }
                        }
                    }
                    guard let data = v["track"] as? Object, let song = Song(data) else { continue }
                    if key.hasPrefix("rating:"),v["value"] as? Int == -1 { negatives.append(song) }
                    if key.hasPrefix("play:") { recent.append((v["playedAt"] as? Double ?? 0,song)) }
                    if key.hasPrefix("favorite:"), v["selected"] as? Bool == true { favorites.append((v["addedAt"] as? Double ?? 0,song)) }
                }
                if rows.count < 500 { break }
                offset += rows.count
            }
            history = recent.sorted { $0.0 > $1.0 }.prefix(80).map { $0.1 }
            disliked = negatives
            mixes = daily
            likes = favorites.sorted { $0.0 > $1.0 }.map { $0.1 }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    func changeFavorite(_ song:Song, dislike:Bool = false) async {
        let key = song.cloudKey
        guard pending.insert(key).inserted else { return }
        defer { pending.remove(key) }
        let negative = dislike && !disliked.contains { $0.cloudKey == key }
        let add = !dislike && !likes.contains { $0.cloudKey == key }
        do {
            if !demo {
                let value:Object = ["selected":add,"track":song.payload,"addedAt":Date().timeIntervalSince1970*1000]
                let change:Object = ["key":key,"value":value]
                let rating:Object = ["value":negative ? -1 : (add ? 1 : 0),"track":song.payload]
                let other:Object = ["key":key.replacingOccurrences(of:"favorite:",with:"rating:"),"value":rating]
                _ = try await request("/api/riff/sync",body:["changes":[change,other]])
            }
            disliked.removeAll { $0.cloudKey == key }
            if negative { disliked.append(song); wave.removeAll { $0.cloudKey == key } }
            likes.removeAll { $0.cloudKey == key }
            if add { likes.insert(song,at:0) }
        } catch { self.error = error.localizedDescription }
    }

    func savePlaylist(_ name:String, songs:[Song]) async throws {
        guard !name.isEmpty, !songs.isEmpty, songs.count <= 1000 else { throw URLError(.badURL) }
        let id = UUID().uuidString
        var changes:[Object] = []
        for i in stride(from:0,to:songs.count,by:20) {
            changes.append(["key":"playlist-part:\(id):\(i/20)","value":["tracks":songs.dropFirst(i).prefix(20).map(\.payload)]])
        }
        let metadata:Object = ["name":name,"parts":changes.count,"origin":"ios"]
        changes.append(["key":"playlist:"+id,"value":metadata])
        if !demo { _ = try await request("/api/riff/sync",body:["changes":changes]) }
        lists.insert(Mix(id:id,name:name),at:0)
    }

    func share(_ songs:[Song],title:String) async throws -> URL {
        guard !demo, !songs.isEmpty else { throw URLError(.unsupportedURL) }
        let items = songs.prefix(1000).map { ["i":$0.id,"n":$0.title,"a":$0.artist,"s":$0.platform,"r":$0.uri] }
        let result = try await request("/r-links",body:["k":songs.count == 1 ? "track":"mix","t":title,"u":"Riff","items":items],auth:false)
        guard let id = (result["code"] as? String)?.trimmingCharacters(in:.whitespacesAndNewlines),
              id.range(of:"^[A-Za-z0-9_-]{12}$",options:.regularExpression) != nil,
              let url = URL(string:"https://music.rifflrc.xyz/s/?"+id) else { throw URLError(.badServerResponse) }
        return url
    }

    private var storage:URL {
        URL.applicationSupportDirectory.appending(path:"Audio/"+SHA256.hash(data:Data(accountID.utf8)).map { String(format:"%02x",$0) }.joined())
    }
    private func local(_ song:Song) -> URL { storage.appending(path:String(song.cloudKey.dropFirst(9))+".m4a") }
    func restoreDownloads() {
        guard !accountID.isEmpty, let data = try? Data(contentsOf:storage.appending(path:"library.json")) else { return }
        downloads = ((try? JSONDecoder().decode([Song].self,from:data)) ?? []).filter { FileManager.default.fileExists(atPath:local($0).path) }
    }
    func playbackURL(_ song:Song, refreshLink:Bool = false) async throws -> URL {
        if !refreshLink && downloads.contains(where:{$0.cloudKey == song.cloudKey}) && FileManager.default.fileExists(atPath:local(song).path) { return local(song) }
        var resolved = song
        if song.id.hasPrefix("match:") || song.platform == "match" {
            let matches = try await songs("search",["q":song.artist+" "+song.title])
            guard let match = matches.first(where:{$0.cloudKey == song.cloudKey}) else { throw URLError(.resourceUnavailable) }
            resolved = match
        }
        func resolve(_ track:Song) async throws -> URL {
            try Task.checkCancellation()
            let data = try await request("/api/riff/tv/engine/api/stream-info",track.parameters)
            guard let path = data["streamUrl"] as? String, let url = MediaAddress.url(path) else {
                throw URLError(.resourceUnavailable)
            }
            return url
        }
        // Re-resolve stale catalog entries only for the same artist and title.
        if !refreshLink {
            do { return try await resolve(resolved) }
            catch let e as NSError {
                guard (e.domain == "Riff" && e.code == 404) ||
                    (e.domain == NSURLErrorDomain && [NSURLErrorBadURL,NSURLErrorResourceUnavailable].contains(e.code)) else { throw e }
            }
        }
        try Task.checkCancellation()
        let matches = try await songs("search",["q":song.artist+" "+song.title])
        let exact = matches.filter { $0.cloudKey == song.cloudKey }
        let candidate = exact.first { $0.id != resolved.id } ?? exact.first ?? resolved
        return try await resolve(candidate)
    }
    func download(_ song:Song) async {
        let owner = accountID
        let key = "audio"+song.id
        guard !demo, !owner.isEmpty, pending.insert(key).inserted else { return }
        defer { pending.remove(key) }
        do {
            let file = local(song)
            if downloads.contains(where:{$0.cloudKey == song.cloudKey}) {
                try FileManager.default.removeItem(at:file)
                downloads.removeAll { $0.cloudKey == song.cloudKey }
            } else {
                let url = try await playbackURL(song)
                let (tmp,res) = try await URLSession.shared.download(from:url)
                guard accountID == owner, (res as? HTTPURLResponse)?.statusCode == 200,
                      ["audio/mp4","video/mp4","audio/x-m4a","audio/mpeg","audio/aac"].contains(res.mimeType ?? "") else { throw URLError(.unsupportedURL) }
                var folder = storage
                try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
                var flags = URLResourceValues()
                flags.isExcludedFromBackup = true
                try folder.setResourceValues(flags)
                try FileManager.default.moveItem(at:tmp,to:file)
                downloads.append(song)
            }
            try JSONEncoder().encode(downloads).write(to:storage.appending(path:"library.json"),options:.atomic)
        } catch { self.error = "Не удалось изменить загрузку. Для офлайна нужен прямой аудиофайл." }
    }
}

extension Music {
    func recordPlay(_ song:Song,fromWave:Bool) async {
        let known = history.contains { $0.cloudKey == song.cloudKey }
        history = [song] + Array(history.filter { $0.cloudKey != song.cloudKey }.prefix(79))
        let key = song.cloudKey.replacingOccurrences(of:"favorite:",with:"play:")
        let value:Object = ["track":song.payload,"playedAt":Date().timeIntervalSince1970*1000,"forTaste":!fromWave || known]
        let change:Object = ["key":key,"value":value]
        _ = try? await request("/api/riff/sync",body:["changes":[change]])
    }

    func extendWave() async {
        guard signedIn,!demo,pending.insert("wave").inserted else { return }
        defer { pending.remove("wave") }
        let recent = isWave ? Array(queue.tracks.suffix(80)) : []
        let body:Object = ["algorithm":"apk-wave","history":history.map(\.payload),
                           "favorites":likes.prefix(250).map(\.payload),"limit":16,
                           "searchTracks":results.prefix(32).map(\.payload),
                           "dislikes":disliked.prefix(250).map(\.payload),"wave":true]
        do {
            let data = try await request("/api/riff/tv/engine/api/vibe",body:body)
            var seen = Set((recent + disliked).map(\.cloudKey))
            let next = (data["tracks"] as? [Object] ?? []).compactMap(Song.init).filter { seen.insert($0.cloudKey).inserted }
            if !next.isEmpty {
                wave = next
                if isWave && !recent.isEmpty { queue.tracks.append(contentsOf:next) }
            }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
