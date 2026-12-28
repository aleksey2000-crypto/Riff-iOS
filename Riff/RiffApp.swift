import SwiftUI
import AVFoundation

@main struct RiffApp: App {
    @StateObject private var model = Music()
    @AppStorage("accent") var accent = 0
    var body: some Scene {
        WindowGroup {
            Group {
                if model.signedIn { Library() } else { Login() }
            }
            .environmentObject(model)
            .preferredColorScheme(.dark)
            .tint(accent == 1 ? .purple : accent == 2 ? .orange : .mint)
            .alert("Riff", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
                Button("Закрыть") { model.error = nil }
            } message: { Text(model.error ?? "") }
        }
    }
}

struct Login: View {
    @EnvironmentObject var music: Music
    @State private var showQR = false
    @State private var code = ""
    @State private var busy = false
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()
            Image(systemName:"waveform").font(.system(size:56)).foregroundStyle(.mint)
            Text("Riff Music").font(.system(size:44, weight:.black))
            Text("Получи код в Telegram и введи его здесь.").foregroundStyle(.secondary)
            TextField("8 цифр", text:$code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                .font(.title.monospacedDigit()).padding().background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius:16))
            Button {
                busy = true
                Task { await music.login(code); busy = false }
            } label: {
                Text(busy ? "Проверяем…" : "Войти").frame(maxWidth:.infinity).padding(8)
            }.buttonStyle(.borderedProminent).disabled(busy || code.count != 8 || !code.allSatisfy(\.isNumber))
            Button("Войти по QR-коду",systemImage:"qrcode") { showQR = true }.disabled(busy).sheet(isPresented:$showQR) { QRLogin() }
            Link("Открыть @Rifflrc_bot", destination:URL(string:"https://t.me/Rifflrc_bot")!)
            Spacer()
        }.padding(28).background(LinearGradient(colors:[Color.indigo.opacity(0.5),.black],startPoint:.topLeading,endPoint:.bottomTrailing).ignoresSafeArea())
    }
}

struct Art: View {
    let song: Song
    var body: some View {
        AsyncImage(url:URL(string:song.art)) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            LinearGradient(colors:[Color(hue:Double(song.title.utf8.reduce(0){$0+Int($1)}%360)/360,saturation:0.75,brightness:0.92),.indigo,.black],startPoint:.topLeading,endPoint:.bottomTrailing).overlay(Image(systemName:"waveform").font(.title2))
        }.aspectRatio(1,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:12))
    }
}

struct Rows: View {
    @EnvironmentObject var music: Music
    let songs: [Song]
    var body: some View {
        ForEach(songs.indices,id:\.self) { index in
            let song = songs[index]
            Button { music.play(songs,index) } label: {
                HStack(spacing:14) {
                    Art(song:song).frame(width:54,height:54)
                    VStack(alignment:.leading,spacing:5) {
                        Text(song.title).font(.headline).foregroundStyle(music.queue.current?.id == song.id ? Color.mint : .white)
                        Text(song.artist).font(.subheadline).foregroundStyle(.secondary)
                    }.lineLimit(1)
                    Spacer()
                    if music.queue.current?.id == song.id { Image(systemName:"waveform") }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).contextMenu {
                Button(music.disliked.contains{$0.cloudKey == song.cloudKey} ? "Вернуть в рекомендации":"Не рекомендовать") { Task { await music.changeFavorite(song,dislike:true) } }
                Button("В очередь",systemImage:"text.badge.plus") { music.queue.tracks.append(song) }
                Button(music.likes.contains{$0.cloudKey == song.cloudKey} ? "Убрать из любимых":"В любимые") { Task { await music.changeFavorite(song) } }
                Button(music.downloads.contains{$0.cloudKey == song.cloudKey} ? "Удалить загрузку":"Скачать") { Task { await music.download(song) } }.disabled(music.demo)
            }
        }
    }
}

struct Home: View {
    @EnvironmentObject var music:Music
    var body:some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:20) {
                    HStack {
                        if let path = Bundle.main.path(forResource:"riff_mark",ofType:"png"),let mark = UIImage(contentsOfFile:path) {
                            Image(uiImage:mark).resizable().scaledToFit().frame(width:40,height:40).clipShape(Circle())
                        }
                        Text("Riff").font(.title2.bold())
                        Spacer()
                        NavigationLink { CollectionScreen(name:"История",tracks:music.history) } label: { Image(systemName:"clock.arrow.circlepath").font(.title2) }
                    }
                    MyWave()
                    Text("Подборки").font(.title2.bold())
                    ScrollView(.horizontal,showsIndicators:false) {
                        HStack(spacing:12) {
                            NavigationLink { CollectionScreen(name:"Любимые треки",tracks:music.likes) } label: {
                                Tile(name:"Любимые треки",symbol:"heart.fill",color:.purple)
                            }
                            ForEach(music.mixes) { mix in
                                NavigationLink { CollectionScreen(name:mix.name,tracks:mix.songs) } label: {
                                    Tile(name:mix.name,symbol:"waveform",color:mix.id == music.mixes.first?.id ? .teal : .orange)
                                }
                            }
                        }
                    }.buttonStyle(.plain)
                    if !music.history.isEmpty {
                        Text("Недавнее").font(.title2.bold())
                        ScrollView(.horizontal,showsIndicators:false) {
                            HStack(spacing:14) {
                                ForEach(music.history.indices,id:\.self) { i in
                                    let song = music.history[i]
                                    Button { music.play(music.history,i) } label: {
                                        VStack(alignment:.leading) {
                                            Art(song:song).frame(width:108,height:108)
                                            Text(song.title).font(.subheadline.bold())
                                            Text(song.artist).foregroundStyle(.secondary).font(.caption)
                                        }.lineLimit(1).frame(width:108,alignment:.leading)
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    NavigationLink { CollectionScreen(name:"Чарт дня",tracks:music.chart) } label: {
                        HStack { Text("Чарт дня").font(.title2.bold()); Spacer(); Image(systemName:"chevron.right") }
                    }.buttonStyle(.plain)
                    Rows(songs:music.chart)
                }.padding(.horizontal,18)
            }.refreshable { await music.load() }
        }
    }
}

struct Tile: View {
    let name,symbol:String
    let color:Color
    var body:some View {
        VStack(alignment:.leading) {
            Image(systemName:symbol).font(.title2)
            Spacer()
            Text(name).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.75)
        }.padding(13).frame(width:146,height:92,alignment:.leading)
            .background(LinearGradient(colors:[color,color.opacity(0.38)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:18))
    }
}

struct CollectionScreen:View {
    @EnvironmentObject var music:Music
    let name:String
    let tracks:[Song]
    @State private var filter = ""
    var body:some View {
        let source = name == "Любимые треки" ? music.likes : name == "Скачанные" ? music.downloads : name == "Не рекомендовать" ? music.disliked : tracks
        let rows = source.filter { filter.isEmpty || ($0.title+" "+$0.artist).localizedCaseInsensitiveContains(filter) }
        List {
            Button("Слушать всё",systemImage:"play.fill") { music.play(rows,0) }.disabled(rows.isEmpty)
            Rows(songs:rows)
        }.navigationTitle(name).searchable(text:$filter,prompt:"Поиск в списке")
    }
}

struct Shelf:View {
    @EnvironmentObject var music:Music
    var body:some View {
        NavigationStack {
            List {
                NavigationLink { CollectionScreen(name:"Любимые треки",tracks:music.likes) } label: {
                    Label("Любимые треки · \(music.likes.count)",systemImage:"heart.fill")
                }
                NavigationLink { CollectionScreen(name:"Скачанные",tracks:music.downloads) } label: {
                    Label("Скачанные · \(music.downloads.count)",systemImage:"arrow.down.circle.fill")
                }
                NavigationLink { CollectionScreen(name:"Не рекомендовать",tracks:music.disliked) } label: { Label("Не рекомендовать",systemImage:"hand.thumbsdown") }
                NavigationLink { ImportScreen() } label: { Label("Импорт музыки",systemImage:"square.and.arrow.down") }
                Section("Плейлисты") {
                    ForEach(music.lists,id:\.id) { item in NavigationLink(item.name) { Playlist(item:item) } }
                    ForEach(music.mixes) { item in NavigationLink(item.name) { CollectionScreen(name:item.name,tracks:item.songs) } }
                }
                Section("Исполнители") {
                    ForEach(Array(Set(music.likes.map(\.artist))).sorted(),id:\.self) { artist in
                        NavigationLink(artist) { CollectionScreen(name:artist,tracks:music.likes.filter{$0.artist == artist}) }
                    }
                }
            }.navigationTitle("Медиатека").refreshable { await music.load() }
        }
    }
}

struct ImportScreen:View {
    @EnvironmentObject var music:Music
    @Environment(\.dismiss) var dismiss
    @State private var url = ""
    @State private var name = ""
    @State private var tracks:[Song] = []
    @State private var busy = false
    var body:some View {
        Form {
            Section("Плейлист по ссылке") {
                TextField("Riff, YouTube Music, Spotify, Яндекс, Apple",text:$url).autocorrectionDisabled().textInputAutocapitalization(.never).keyboardType(.URL)
                Button("Загрузить список") {
                    Task {
                        busy = true
                        defer { busy = false }
                        do {
                            guard let address = URL(string:url),address.scheme == "https",let host = address.host?.lowercased() else { throw URLError(.badURL) }
                            if let code = RiffLink.id(address) {
                                let data = try await music.request("/r-links/"+code,auth:false)
                                tracks = (data["items"] as? [Object] ?? []).compactMap(RiffLink.decode)
                                guard !tracks.isEmpty else { throw URLError(.cannotParseResponse) }
                                name = data["t"] as? String ?? "Из Riff"
                                return
                            }
                            let routes = ["music.youtube.com":"playlist","www.youtube.com":"playlist","youtube.com":"playlist","open.spotify.com":"spotify","music.yandex.ru":"yandex","music.yandex.kz":"yandex","music.apple.com":"apple","vk.com":"vk","vk.ru":"vk","soundcloud.com":"playlist","www.deezer.com":"playlist"]
                            guard let route = routes[host] else { throw URLError(.unsupportedURL) }
                            let data = try await music.request("/api/riff/tv/engine/api/"+route+"-import",["url":url])
                            let list = data["playlist"] as? Object ?? data
                            tracks = (list["tracks"] as? [Object] ?? []).compactMap(Song.imported)
                            name = list["name"] as? String ?? "Мой плейлист"
                            if tracks.isEmpty { throw URLError(.cannotParseResponse) }
                        } catch { music.error = error.localizedDescription }
                    }
                }.disabled(url.isEmpty || busy || music.demo)
            }
            if !music.likes.isEmpty {
                Button("Создать из любимых") { tracks = music.likes; name = "Мой плейлист" }
            }
            if !tracks.isEmpty {
                TextField("Название",text:$name)
                Button("Сохранить · \(tracks.count)") {
                    Task {
                        busy = true
                        defer { busy = false }
                        do { try await music.savePlaylist(name,songs:tracks); dismiss() }
                        catch { music.error = error.localizedDescription }
                    }
                }.disabled(busy || name.isEmpty || music.demo)
                ForEach(tracks.indices,id:\.self) { i in Text(tracks[i].title) }
                    .onDelete { tracks.remove(atOffsets:$0) }
            }
        }.navigationTitle("Импорт музыки")
    }
}

struct Profile:View {
    @EnvironmentObject var music:Music
    @AppStorage("lyricsOffset") var offset = 0.0
    @AppStorage("lyricsSource") var provider = "auto"
    @AppStorage("accent") var tint = 0
    var body:some View {
        NavigationStack {
            Form {
                NavigationLink { DevicesView() } label: { Label("Устройства",systemImage:"airplayaudio") }
                Section("Моя музыка") {
                    LabeledContent("Любимые",value:String(music.likes.count))
                    LabeledContent("Скачанные",value:String(music.downloads.count))
                }
                Section("Настройки") {
                    Picker("Акцент",selection:$tint) { Text("Мята").tag(0); Text("Сирень").tag(1); Text("Закат").tag(2) }
                    Picker("Скорость",selection:Binding(get:{music.rate},set:music.speed)) {
                        ForEach([Float(0.75),1,1.25,1.5,2],id:\.self) { n in Text("\(n,specifier:"%.2f")×").tag(n) }
                    }
                    Toggle("Перемешать",isOn:$music.shuffle)
                    Toggle("Повтор трека",isOn:$music.repeatOne)
                    Menu(music.sleepUntil == nil ? "Таймер сна" : "Таймер включён") {
                        ForEach([15,30,60],id:\.self) { mins in Button("\(mins) мин") { music.sleepUntil = Date().addingTimeInterval(Double(mins*60)) } }
                        Button("Отменить") { music.sleepUntil = nil }
                    }
                }
                Section("Караоке") {
                    Picker("Источник",selection:$provider) {
                        Text("Авто").tag("auto")
                        Text("LRCLIB").tag("lrclib")
                        Text("Musixmatch").tag("lrcmux")
                        Text("Genius").tag("genius")
                    }.onChange(of:provider) { _,_ in Task { await music.fetchLyrics() } }
                    Slider(value:$offset,in:-5...5,step:0.1)
                    Text("Сдвиг текста · \(offset,specifier:"%.1f") с")
                    Button("Сбросить") { offset = 0 }
                }
                Link("Поддержка",destination:URL(string:"https://t.me/Rifflrc_bot")!)
                Button("Выйти",role:.destructive) { music.logout() }
            }.navigationTitle("Профиль")
        }
    }
}

struct Library: View {
    @Environment(\.scenePhase) var phase
    @EnvironmentObject var music:Music
    @State private var query = ""
    @State private var full = false
    @State private var tab = 0
    var body:some View {
        VStack(spacing:0) {
        Group {
            switch tab {
            case 1: Shelf()
            case 2:
            NavigationStack {
                List { Rows(songs:query.isEmpty ? music.history : music.results) }.navigationTitle("Поиск")
                    .searchable(text:$query,prompt:"Трек или исполнитель").task(id:query) { await music.search(query) }
            }
            case 3: Profile()
            default: Home()
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).task {
            #if DEBUG && targetEnvironment(simulator)
            if music.demo {
                let args = ProcessInfo.processInfo.arguments
                if args.contains("-library") { tab = 1 }
                if args.contains("-profile") { tab = 3 }
                if args.contains("-search") { tab = 2 }
                if args.contains("-player") || args.contains("-lyrics") || args.contains("-queue") {
                    try? await Task.sleep(nanoseconds:600_000_000)
                    full = true
                }
            }
            #endif
            await music.load()
        }
        .task(id:phase) { if phase == .active { await music.monitorDevices() } }
        VStack(spacing:6) {
            if let song = music.queue.current {
                HStack {
                    Button { full = true } label: {
                        HStack {
                            Art(song:song).frame(width:44,height:44)
                            VStack(alignment:.leading) { Text(song.title).bold(); Text(song.artist).font(.caption) }.lineLimit(1)
                            Spacer()
                        }
                    }.accessibilityIdentifier("openPlayer").buttonStyle(.plain)
                    Controls()
                }.padding(12).background(.thinMaterial)
            }
            HStack(spacing:0) {
                tabButton(0,"Главная","house.fill")
                tabButton(1,"Медиатека","books.vertical.fill")
                tabButton(2,"Поиск","magnifyingglass")
                tabButton(3,"Профиль","person.crop.circle.fill")
            }.padding(4).background(Color(white:0.10),in:Capsule()).padding(.horizontal,16)
        }
        }.sheet(isPresented:$full) { Player() }
    }
    func tabButton(_ index:Int,_ title:String,_ symbol:String) -> some View {
        Button { tab = index } label: {
            Image(systemName:symbol).font(.title3.bold()).frame(maxWidth:.infinity,minHeight:44)
                .foregroundStyle(tab == index ? Color.black : Color.gray)
                .background(tab == index ? Color.white : Color.clear,in:Capsule())
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityIdentifier("tab"+String(index))
    }
}
struct Playlist: View {
    @EnvironmentObject var music: Music
    let item: Mix
    @State private var songs:[Song] = []
    var body: some View {
        List { Rows(songs:songs) }.navigationTitle(item.name).task {
            do { songs = try await music.songs("playlist",["id":item.id]) }
            catch { if !Task.isCancelled { music.error = error.localizedDescription } }
        }
    }
}

struct Controls: View {
    @EnvironmentObject var music: Music
    var body: some View {
        HStack(spacing:18) {
            Button { music.move(-1) } label: { Image(systemName:"backward.fill") }
            Button { music.toggle() } label: { Image(systemName:music.playing ? "pause.circle.fill" : "play.circle.fill").font(.largeTitle) }
            Button { music.move(1) } label: { Image(systemName:"forward.fill") }
        }.foregroundStyle(.white)
    }
}

private func timeLabel(_ value:Double) -> String {
    String(format:"%d:%02d",Int(value)/60,Int(value)%60)
}

struct Player: View {
    @EnvironmentObject var music: Music
    @State private var mode = 0
    @State private var link:URL?
    var body: some View {
        VStack(spacing:20) {
            Picker("Плеер",selection:$mode) {
                Text("Трек").tag(0); Text("Текст").tag(1); Text("Очередь").tag(2)
            }.pickerStyle(.segmented)
            if let song = music.queue.current {
                if mode == 0 { Spacer(); Art(song:song).gesture(DragGesture().onEnded { swipe in
                    if abs(swipe.translation.width) > 55 { music.move(swipe.translation.width < 0 ? 1 : -1) }
                }); Spacer() }
                else if mode == 2 { QueueEditor() }
                else { Lyrics() }
                Text(song.title).font(.title.bold()).lineLimit(2)
                Text(song.artist).foregroundStyle(.secondary)
                HStack(spacing:26) {
                    Button { Task { await music.changeFavorite(song) } } label: { Image(systemName: music.likes.contains{$0.cloudKey == song.cloudKey} ? "heart.fill" : "heart") }.accessibilityIdentifier("favorite")
                    Button { music.shuffle.toggle() } label: { Image(systemName:"shuffle").opacity(music.shuffle ? 1:0.45) }
                    if let link { ShareLink(item:link) } else {
                        Button { Task { do { link = try await music.share([song],title:song.title) } catch { music.error = error.localizedDescription } } } label: { Image(systemName:"link") }.disabled(music.demo)
                    }
                }.onChange(of:song.id) { _,_ in link = nil }
                Slider(value:Binding(get:{music.position},set:{music.seek($0)}),in:0...max(1,music.duration))
                HStack { Text(timeLabel(music.position)); Spacer(); Text(timeLabel(music.duration)) }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Controls()
            }
        }.padding(24).presentationDragIndicator(.visible).onAppear {
            #if DEBUG && targetEnvironment(simulator)
            if music.demo && ProcessInfo.processInfo.arguments.contains("-lyrics") { mode = 1 }
            if music.demo && ProcessInfo.processInfo.arguments.contains("-queue") { mode = 2 }
            #endif
        }
    }
}

struct Lyrics: View {
    @EnvironmentObject var music: Music
    @AppStorage("lyricsOffset") var offset = 0.0
    var body: some View {
        let active = music.lines.lastIndex { $0.time <= music.position + offset }
        ScrollViewReader { proxy in
            ScrollView {
                if music.lines.isEmpty { Text(music.plain).padding() }
                ForEach(music.lines.indices,id:\.self) { i in
                    Text(music.lines[i].text).font(.title2.bold()).frame(maxWidth:.infinity,alignment:.leading)
                        .foregroundStyle(active == i ? Color.mint : .secondary).padding(.vertical,6).id(i)
                        .onTapGesture { music.seek(max(0,music.lines[i].time-offset)) }
                }
            }.onAppear { if let active { proxy.scrollTo(active,anchor:.center) } }.onChange(of:active) { _, next in
                if let next { withAnimation { proxy.scrollTo(next,anchor:.center) } }
            }
        }
    }
}

struct QueueEditor:View {
    @EnvironmentObject var music:Music
    var body:some View {
        VStack {
            HStack { Text("В очереди · \(music.queue.tracks.count)").bold(); Spacer(); EditButton().environment(\.locale,Locale(identifier:"ru")) }
            List {
                ForEach(music.queue.tracks.indices,id:\.self) { i in
                    let song = music.queue.tracks[i]
                    Button { music.play(music.queue.tracks,i,fromWave:music.isWave) } label: {
                        HStack {
                            Art(song:song).frame(width:40,height:40)
                            VStack(alignment:.leading) {
                                Text(song.title).bold().foregroundStyle(i == music.queue.index ? Color.mint : Color.white)
                                Text(song.artist).font(.caption).foregroundStyle(.secondary)
                            }.lineLimit(1)
                        }
                    }.accessibilityIdentifier("queue\(i)").deleteDisabled(i == music.queue.index)
                }
                .onMove { music.queue.reorder($0,to:$1) }
                .onDelete { music.queue.remove($0) }
            }.listStyle(.plain)
        }
    }
}
