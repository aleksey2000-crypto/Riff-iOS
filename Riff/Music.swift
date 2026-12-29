import Foundation
import AVFoundation
import Combine
import MediaPlayer
import Security

struct Mix: Identifiable { let id, name: String }


enum Vault {
    static var key: Object {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"xyz.rifflrc.music",kSecAttrAccount as String:"login"]
    }
    static func read() -> Object {
        var q = key
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&result) == errSecSuccess,
              let data = result as? Data else { return [:] }
        return (try? JSONSerialization.jsonObject(with:data) as? Object) ?? [:]
    }
    static func save(_ value: Object) throws {
        var q = key
        q[kSecValueData as String] = try JSONSerialization.data(withJSONObject:value)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemDelete(key as CFDictionary)
        guard SecItemAdd(q as CFDictionary,nil) == errSecSuccess else { throw URLError(.cannotWriteToFile) }
    }
}

@MainActor final class Music: ObservableObject {
    @Published var devices:[Speaker] = []
    let deviceID:String = {
        if let value = UserDefaults.standard.string(forKey:"deviceID") { return value }
        let value = UUID().uuidString
        UserDefaults.standard.set(value,forKey:"deviceID")
        return value
    }()
    @Published var signedIn = false
    @Published var error: String?
    @Published var history:[Song] = []
    @Published var mixes:[CollectionRow] = []
    @Published var downloads:[Song] = []
    @Published var demo = false
    @Published var rate: Float = 1
    @Published var sleepUntil: Date?
    @Published var shuffle = false
    @Published var repeatOne = false
    @Published var pending = Set<String>()
    var accountID:String { (credentials["user"] as? Object)?["id"] as? String ?? "" }
    @Published var disliked:[Song] = []
    @Published var isWave = false
    @Published var wave:[Song] = []
    @Published var chart:[Song] = []
    @Published var likes:[Song] = []
    @Published var lists:[Mix] = []
    @Published var results:[Song] = []
    @Published var queue = Queue()
    @Published var position = 0.0
    @Published var duration = 0.0
    @Published var playing = false
    @Published var lines:[Lyric] = []
    @Published var plain = ""
    private let origin = URL(string:"https://92.5.154.152.nip.io")!
    private let api = "/api/riff/tv/"
    private var credentials = Vault.read()
    private var epoch = UUID()
    private var refresh: Task<Void,Error>?
    private var playback: Task<Void,Never>?
    private let player = AVPlayer()
    private var timer: Any?
    private var end: NSObjectProtocol?
    private var failure: NSKeyValueObservation?

    init() {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-previewLibrary") {
            demo = true
            signedIn = true
            seedPreview()
            return
        }
        #endif
        installCommands()
        signedIn = credentials["access_token"] != nil
        timer = player.addPeriodicTimeObserver(forInterval:CMTime(seconds:0.25,preferredTimescale:600),queue:.main) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                if time.seconds.isFinite { self.position = time.seconds }
                if let value = self.player.currentItem?.duration.seconds, value.isFinite { self.duration = value }
                self.playing = self.player.timeControlStatus != .paused
                if let end = self.sleepUntil, end <= Date() {
                    self.player.pause()
                    self.sleepUntil = nil
                }
                self.publishPlayback()
            }
        }
    }

    private var lastPlaybackState = ""
    private func publishPlayback() {
        guard let song = queue.current else { return }
        let state = "\(song.id)-\(playing)-\(Int(position))-\(duration)"
        guard state != lastPlaybackState else { return }
        lastPlaybackState = state
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle:song.title,
            MPMediaItemPropertyArtist:song.artist,
            MPMediaItemPropertyPlaybackDuration:duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime:position,
            MPNowPlayingInfoPropertyPlaybackRate:Double(player.rate)
        ]
    }
    private func installCommands() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player.play() }
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player.pause() }
            return .success
        }
        commands.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.move(1) }
            return .success
        }
        commands.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.move(-1) }
            return .success
        }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let value = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            Task { @MainActor in self?.seek(value) }
            return .success
        }
    }

    func request(_ path:String, _ params:[String:String] = [:], body:Object? = nil, auth:Bool = true) async throws -> Object {
        let start = epoch
        if auth && (credentials["expires_at"] as? Double ?? 0) < Date().timeIntervalSince1970 + 60 {
            if refresh == nil {
                refresh = Task {
                    defer { refresh = nil }
                    guard let key = credentials["refresh_token"] as? String else { throw URLError(.userAuthenticationRequired) }
                    let value = try await request("/auth/v1/token",["grant_type":"refresh_token"],body:["refresh_token":key],auth:false)
                    try accept(value)
                }
            }
            try await refresh?.value
        }
        guard start == epoch else { throw CancellationError() }
        var parts = URLComponents(url:origin.appendingPathComponent(path),resolvingAgainstBaseURL:false)!
        if !params.isEmpty { parts.queryItems = params.map { URLQueryItem(name:$0.key,value:$0.value) } }
        guard let url = parts.url else { throw URLError(.badURL) }
        var req = URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:25)
        if auth {
            guard let value = credentials["access_token"] as? String else { throw URLError(.userAuthenticationRequired) }
            req.setValue("Bearer " + value,forHTTPHeaderField:"Authorization")
        }
        if let body {
            req.httpMethod = "POST"
            req.setValue("application/json",forHTTPHeaderField:"Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject:body)
        }
        let (data,response) = try await URLSession.shared.data(for:req)
        try Task.checkCancellation()
        guard epoch == start else { throw CancellationError() }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            if status == 401 && path == "/auth/v1/token" { logout() }
            let message = status == 402 ? "Нужна активная подписка Riff" :
                status == 401 ? "Проверь код или войди заново" : "Ошибка сервера (\(status))"
            throw NSError(domain:"Riff",code:status,userInfo:[NSLocalizedDescriptionKey:message])
        }
        if path == "/r-links" { return ["code":String(decoding:data,as:UTF8.self)] }
        let decoded = try JSONSerialization.jsonObject(with:data)
        if let rows = decoded as? [Object] { return ["rows":rows] }
        guard let value = decoded as? Object else { throw URLError(.cannotParseResponse) }
        return value
    }
    func accept(_ value:Object) throws {
        guard value["access_token"] is String else { throw URLError(.userAuthenticationRequired) }
        var saved = value
        saved["expires_at"] = Date().timeIntervalSince1970 + (value["expires_in"] as? Double ?? 3600)
        try Vault.save(saved)
        credentials = saved
        signedIn = true
    }
    func verify(_ answer:Object) async throws {
        guard let hash = answer["token_hash"] as? String else { throw URLError(.userAuthenticationRequired) }
        let value = try await request("/auth/v1/verify",body:["token_hash":hash,"type":answer["type"] as? String ?? "magiclink"],auth:false)
        try Task.checkCancellation()
        try accept(value)
    }
    func login(_ code:String) async {
        do {
            let answer = try await request("/functions/v1/redeem-telegram-code",body:["code":code],auth:false)
            try await verify(answer)
        } catch { self.error = error.localizedDescription }
    }
    func logout() {
        epoch = UUID()
        playback?.cancel()
        refresh?.cancel()
        SecItemDelete(Vault.key as CFDictionary)
        credentials = [:]
        player.replaceCurrentItem(with:nil)
        queue = Queue()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
        devices = []; history = []; mixes = []; downloads = []; pending.removeAll(); sleepUntil = nil
        disliked = []; isWave = false; wave = []; chart = []; likes = []; lists = []; results = []; lines = []; plain = ""
        signedIn = false
    }
    func songs(_ route:String,_ params:[String:String] = [:]) async throws -> [Song] {
        let data = try await request(api+route,params)
        return (data["tracks"] as? [Object] ?? []).compactMap(Song.init)
    }
    func load() async {
        if demo { return }
        guard pending.insert("home").inserted else { return }
        defer { pending.remove("home") }
        restoreDownloads()
        await readCollections()
        for route in ["wave","chart","playlists"] {
            guard signedIn && !Task.isCancelled else { return }
            do {
                switch route {
                case "wave": wave = try await songs(route).filter { !disliked.contains($0) }
                case "chart": chart = try await songs(route)
                default:
                    let data = try await request(api+route)
                    lists = (data["playlists"] as? [Object] ?? []).compactMap {
                        guard let id = $0["id"] as? String, let name = $0["name"] as? String else { return nil }
                        return Mix(id:id,name:name)
                    }
                }
            } catch is CancellationError { return }
            catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        if wave.isEmpty { await extendWave() }
    }
    func search(_ text:String) async {
        let query = text.trimmingCharacters(in:.whitespacesAndNewlines)
        if demo { results = chart.filter { ($0.artist + $0.title).localizedCaseInsensitiveContains(query) }; return }
        guard query.count >= 2 else { results = []; return }
        do {
            try await Task.sleep(nanoseconds:200_000_000)
            results = try await songs("search",["q":query])
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    func move(_ by:Int) {
        if shuffle && by == 1 && queue.tracks.count > 1 {
            play(queue.tracks,(queue.index + Int.random(in:1..<queue.tracks.count)) % queue.tracks.count,fromWave:isWave)
            return
        }
        if queue.move(by) { play(queue.tracks,queue.index,fromWave:isWave) }
    }
    func toggle() {
        if demo { playing.toggle(); return }
        if player.currentItem == nil || player.currentItem?.status == .failed { play(queue.tracks,queue.index,fromWave:isWave) }
        else if playing { player.pause(); playing = false }
        else {
            if position >= duration - 0.25 && duration > 0 { seek(0) }
            player.play(); playing = true
        }
    }
    func speed(_ value:Float) {
        rate = value
        player.defaultRate = value
        if playing { player.rate = value }
    }
    func seek(_ value:Double) { if demo { position = value; return }; player.seek(to:CMTime(seconds:value,preferredTimescale:600)) }
    var hasStarted:Bool { player.timeControlStatus == .playing }
    func pauseLocal() { player.pause(); playing = false }
    func play(_ tracks:[Song],_ index:Int,fromWave:Bool = false,at start:Double = 0,autoplay:Bool = true,retrying:Bool = false) {
        guard tracks.indices.contains(index) else { return }
        playback?.cancel()
        if let end { NotificationCenter.default.removeObserver(end) }
        failure = nil
        player.replaceCurrentItem(with:nil)
        let song = tracks[index]
        queue = Queue(tracks:tracks,index:index)
        position = 0; duration = song.duration; lines = []; plain = "Загрузка…"; playing = false
        isWave = fromWave
        if demo {
            position = 46
            lines = Lyric.parse("[00:00]Город ещё не проснулся\n[00:24]Свет на мокром стекле\n[00:42]Я запомню эту минуту\n[00:52]И оставлю её тебе")
            return
        }
        playback = Task {
            do {
                let url = try await playbackURL(song,refreshLink:retrying)
                try Task.checkCancellation()

                let audio = AVAudioSession.sharedInstance()
                try audio.setCategory(.playback)
                try audio.setActive(true)
                let item = AVPlayerItem(url:url)
                end = NotificationCenter.default.addObserver(forName:.AVPlayerItemDidPlayToEndTime,object:item,queue:.main) { [weak self, weak item] _ in
                    Task { @MainActor in
                        guard let self, let item, self.player.currentItem === item else { return }
                        self.playing = false
                        if self.repeatOne { self.seek(0); self.player.play() } else { self.move(1) }
                    }
                }
                failure = item.observe(\.status,options:[.new]) { [weak self] item,_ in
                    Task { @MainActor in
                        guard let self, self.player.currentItem === item, item.status == .failed else { return }
                        self.playing = false
                        if !retrying && autoplay {
                            self.play(self.queue.tracks,self.queue.index,fromWave:self.isWave,at:max(start,self.position),retrying:true)
                        } else { self.error = "Не удалось запустить трек" }
                    }
                }
                player.replaceCurrentItem(with:item)
                player.defaultRate = rate
                if start > 0 { seek(start) }
                if autoplay { player.play() }
                Task { [weak self,weak item] in
                    guard let self,let item else { return }
                    if fromWave && self.queue.tracks.count - index <= 3 { await self.extendWave() }
                    for _ in 0..<60 {
                        guard self.player.currentItem === item, item.status != .failed else { return }
                        if item.currentTime().seconds > 1 {
                            await self.recordPlay(song,fromWave:fromWave)
                            return
                        }
                        try? await Task.sleep(nanoseconds:500_000_000)
                    }
                }
                await fetchLyrics()
            } catch {
                guard !Task.isCancelled else { return }
                let e = error as NSError
                if (e.domain == "Riff" && e.code == 404) || (e.domain == NSURLErrorDomain && [NSURLErrorBadURL,NSURLErrorResourceUnavailable].contains(e.code)) {
                    self.error = "Для этого трека пока нет доступного источника"
                } else { self.error = error.localizedDescription }
            }
        }
    }
    private var lyricRequest = UUID()
    func fetchLyrics() async {
        guard !demo,let song = queue.current else { return }
        let id = UUID()
        lyricRequest = id
        var params = song.parameters
        params["source"] = UserDefaults.standard.string(forKey:"lyricsSource") ?? "auto"
        let response = try? await request(api+"engine/api/lyrics",params)
        guard lyricRequest == id,!Task.isCancelled,queue.current == song else { return }
        let text = response?["lyrics"] as? String ?? ""
        lines = Lyric.parse(text)
        plain = text.isEmpty ? "Текст недоступен" : text
    }
}
