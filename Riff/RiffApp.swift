import SwiftUI
import UniformTypeIdentifiers
import AVFoundation

@main struct RiffApp: App {
    @StateObject private var model = Music()
    @AppStorage("fontScale") var scale = 1.0
    @AppStorage("interHeadings") var inter = false
    @AppStorage("accent") var accent = 0
    var body: some Scene {
        WindowGroup {
            Group {
                if model.signedIn { Library() } else { Login() }
            }
            .environmentObject(model)
            .preferredColorScheme(.dark)
            .environment(\.font,.bodyText(15)).environment(\.locale,Locale(identifier:"ru"))
            .tint(accent == 1 ? .purple : accent == 2 ? .orange : .white)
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
        ScrollView {
            VStack(alignment:.leading,spacing:17) {
                Badge(size:70)
                Text("Здравствуйте! Войдите или зарегистрируйтесь").font(.title2.bold())
                Text("Для синхронизации телефона и компьютера нужен аккаунт Riff.").foregroundStyle(Color.muted)
                Button { showQR = true } label: {
                    Text("Войти по QR через Telegram").bold().frame(maxWidth:.infinity).padding(14).foregroundStyle(.black).background(.white,in:RoundedRectangle(cornerRadius:14))
                }.sheet(isPresented:$showQR) { QRLogin() }
                Text("Код из Telegram").bold()
                Text("Код действует 5 минут и используется один раз.").font(.bodyText(13)).foregroundStyle(Color.muted)
                TextField("8 цифр",text:$code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                    .font(.title2.monospacedDigit()).padding().background(.white.opacity(0.09),in:RoundedRectangle(cornerRadius:14))
                Button {
                    busy = true
                    Task { await music.login(code);busy = false }
                } label: {
                    Text(busy ? "Проверяем…" : "Войти").frame(maxWidth:.infinity).padding(14).overlay(RoundedRectangle(cornerRadius:14).stroke(.gray))
                }.disabled(busy || code.count != 8 || !code.allSatisfy(\.isNumber))
                Link("Открыть Telegram-бота @Rifflrc_bot",destination:URL(string:"https://t.me/Rifflrc_bot")!).font(.bodyText(14))
            }.padding(22).background(Color.panel,in:RoundedRectangle(cornerRadius:26)).padding(.horizontal,20).padding(.top,36)
        }.scrollDismissesKeyboard(.interactively)
    }
}

struct Art: View {
    let song: Song
    @AppStorage("coverRadius") private var preferredRadius = 12.0
    var radius:CGFloat? = nil
    init(song:Song,radius:CGFloat? = nil) { self.song = song;self.radius = radius }
    var body: some View {
        let covers = song.coverURLs
        AsyncImage(url:covers.first) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else if phase.error != nil, let backup = covers.dropFirst().first {
                AsyncImage(url:backup) { image in
                    image.resizable().scaledToFill()
                } placeholder: { placeholder }
            } else { placeholder }
        }.aspectRatio(1,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:radius ?? preferredRadius))
    }
    private var placeholder:some View {
            LinearGradient(colors:[Color(hue:Double(song.title.utf8.reduce(0){$0+Int($1)}%360)/360,saturation:0.75,brightness:0.92),.indigo,.black],startPoint:.topLeading,endPoint:.bottomTrailing).overlay(Image(systemName:"waveform").font(.title2))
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
                        Text(song.title).font(.headline).foregroundStyle(music.queue.current?.id == song.id ? Color.like : .white)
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

struct CollectionScreen:View {
    @EnvironmentObject var music:Music
    let name:String
    let tracks:[Song]
    @State private var filter = ""
    var body:some View {
        let source = name == "Любимые треки" ? music.likes : name == "Скачанные" ? music.downloads : name == "Не рекомендовать" ? music.disliked : tracks
        let rows = source.filter { filter.isEmpty || ($0.title+" "+$0.artist).localizedCaseInsensitiveContains(filter) }
        List {
            VStack(alignment:.leading,spacing:14) {
                if name == "Любимые треки" || name == "Скачанные" { ShelfCover(offline:name == "Скачанные").frame(width:110,height:110) }
                Text(name).font(.display(21))
                Text("\(rows.count) треков").font(.caption)
                HStack(spacing:24) {
                    Button { music.play(rows,0) } label: { Label("Играть",systemImage:"play.fill").bold().padding(.horizontal,24).padding(.vertical,12).background(.white,in:Capsule()).foregroundStyle(.black) }
                    Button { music.play(rows.shuffled(),0) } label: { Image(systemName:"shuffle") }
                    ShareMusic(tracks:rows,title:name)
                }.buttonStyle(.plain).disabled(rows.isEmpty)
            }.padding(14).frame(maxWidth:.infinity,alignment:.leading).background(LinearGradient(colors:[.purple.opacity(0.6),.indigo.opacity(0.3),.black],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:22)).listRowInsets(EdgeInsets())
            Rows(songs:rows)
        }.navigationBarTitleDisplayMode(.inline).searchable(text:$filter,prompt:"Поиск в списке")
    }
}

struct ImportScreen:View {
    @EnvironmentObject var music:Music
    @Environment(\.dismiss) var dismiss
    @State private var filePicker = false
    @State private var url = ""
    @State private var name = ""
    @State private var tracks:[Song] = []
    @State private var busy = false
    var body:some View {
        Form {
            Section("Плейлист по ссылке") {
                Text("Spotify, Яндекс Музыка, YouTube Music и SoundCloud").font(.caption).foregroundStyle(Color.muted)
                TextField("Вставь ссылку на плейлист",text:$url).autocorrectionDisabled().textInputAutocapitalization(.never).keyboardType(.URL)
                Button("Перенести плейлист") {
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
            Button { filePicker = true } label: {
                Label("Открыть файл",systemImage:"plus")
                Text("CSV, JSON или текстовый список").font(.caption).foregroundStyle(Color.muted)
            }.fileImporter(isPresented:$filePicker,allowedContentTypes:[.json,.commaSeparatedText,.plainText]) { result in
                guard case let .success(file) = result else { return }
                busy = true
                Task {
                    defer { busy = false }
                    do {
                        let rows = try await Task.detached {
                            let opened = file.startAccessingSecurityScopedResource()
                            defer { if opened { file.stopAccessingSecurityScopedResource() } }
                            let handle = try FileHandle(forReadingFrom:file)
                            defer { try? handle.close() }
                            guard let bytes = try handle.read(upToCount:5_000_001),bytes.count <= 5_000_000,
                                  let raw = String(data:bytes,encoding:.utf8) else { throw URLError(.cannotParseResponse) }
                            return try PlaylistFile.parse(raw)
                        }.value
                        name = file.deletingPathExtension().lastPathComponent
                        tracks = rows
                    } catch { music.error = "Нужен файл UTF-8 до 5 МБ с названиями и исполнителями." }
                }
            }.disabled(busy)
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

struct SettingsScreen:View {
    @EnvironmentObject var music:Music
    @AppStorage("lyricsOffset") var offset = 0.0
    @AppStorage("lyricsSource") var provider = "auto"
    @AppStorage("accent") var tint = 0
    @AppStorage("interHeadings") private var inter = false
    @AppStorage("reduce") private var reduce = false
    @AppStorage("ui_nav_alpha") private var panelAlpha = 0.78
    @AppStorage("coverRadius") private var radius = 12.0
    @AppStorage("fontScale") private var scale = 1.0
    @State private var query = ""
    var body:some View {
        List {
            SearchBox(value:$query,prompt:"Поиск по настройкам").listRowInsets(EdgeInsets())
            if matches("Интерфейс шрифт скругления цвет анимации непрозрачность панели") {
                NavigationLink {
                    Form {
                        Toggle("Заголовки Inter",isOn:$inter)
                        Text("Моя волна").font(.custom(inter ? "Inter-Regular":"Unbounded-Regular",size:22*scale).bold())
                        HStack {
                            Text("Непрозрачность панели")
                            Spacer()
                            Text("\(Int((panelAlpha * 100).rounded()))%").monospacedDigit()
                        }
                        Slider(value:$panelAlpha,in:0.60...0.96,step:0.01)
                            .accessibilityLabel("Непрозрачность панели")
                            .accessibilityValue("\(Int((panelAlpha * 100).rounded()))%")
                            .accessibilityIdentifier("navOpacity")
                        Text("Масштаб текста")
                        Slider(value:$scale,in:0.85...1.2,step:0.05)
                        Text("Скругление обложек")
                        Slider(value:$radius,in:0...22,step:1)
                        Toggle("Уменьшить анимации",isOn:$reduce)
                        Picker("Акцентный цвет",selection:$tint) { Text("Жемчуг").tag(0); Text("Сирень").tag(1); Text("Закат").tag(2) }
                    }.navigationTitle("Интерфейс")
                } label: { Label("Интерфейс",systemImage:"square.grid.2x2") }.accessibilityIdentifier("interface")
            }
            if matches("Воспроизведение звук таймер скорость") {
                NavigationLink { PlaybackSettings() } label: { Label("Воспроизведение",systemImage:"slider.horizontal.3") }
            }
            if matches("Караоке источник текст сдвиг") {
                NavigationLink {
                    Form {
                    Picker("Источник",selection:$provider) {
                        Text("Авто").tag("auto")
                        Text("LRCLIB").tag("lrclib")
                        Text("Musixmatch").tag("lrcmux")
                        Text("Genius").tag("genius")
                    }.onChange(of:provider) { _,_ in Task { await music.fetchLyrics() } }
                    Slider(value:$offset,in:-5...5,step:0.1)
                    Text("Сдвиг текста · \(offset,specifier:"%.1f") с")
                    Button("Сбросить") { offset = 0 }
                    }.navigationTitle("Караоке")
                } label: { Label("Караоке",systemImage:"mic") }
            }
            if matches("Интеграции импорт устройства") {
                NavigationLink {
                    List {
                        NavigationLink("Импорт музыки") { ImportScreen() }
                        NavigationLink("Устройства") { DevicesView() }
                    }.navigationTitle("Интеграции")
                } label: { Label("Интеграции",systemImage:"puzzlepiece.extension") }
            }
            if matches("Хранилище офлайн скачанные") {
                NavigationLink { CollectionScreen(name:"Скачанные",tracks:music.downloads) } label: {
                    HStack { Label("Хранилище",systemImage:"internaldrive"); Spacer(); Text(String(music.downloads.count)).foregroundStyle(.secondary) }
                }
            }
            if matches("Поддержка Telegram о приложении") {
                Link(destination:URL(string:"https://t.me/Rifflrc_bot")!) { Label("Поддержка и Telegram-бот",systemImage:"headphones") }
            }
        }.navigationTitle("Все настройки").navigationBarTitleDisplayMode(.inline)
    }
    func matches(_ title:String) -> Bool { query.isEmpty || title.localizedCaseInsensitiveContains(query) }
}

extension Color {
    static let floatingPanel = Color(red:26.0/255,green:26.0/255,blue:30.0/255)
}

struct Library: View {
    @AppStorage("ui_nav_alpha") private var panelAlpha = 0.78
    @Environment(\.scenePhase) var phase
    @EnvironmentObject var music:Music
    @State private var query = ""
    @State private var full = false
    @State private var tab = 0
    var body:some View {
        Group {
            switch tab {
            case 1: Shelf()
            case 2: Discover(query:$query)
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
        .safeAreaInset(edge:.bottom,spacing:0) {
        VStack(spacing:0) {
            if let song = music.queue.current {
                Mini(song:song,full:$full,panelAlpha:panelAlpha).padding(.vertical,6)
            }
            HStack(spacing:0) {
                tabButton(0,"Главная","house.fill")
                tabButton(1,"Медиатека","books.vertical.fill")
                tabButton(2,"Поиск","magnifyingglass")
                tabButton(3,"Профиль","person.crop.circle.fill")
            }.padding(.horizontal,6).padding(.vertical,5)
                .background(Color.floatingPanel.opacity(panelAlpha),in:Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.11),lineWidth:0.75))
                .padding(.top,4).padding(.bottom,12)
        }.frame(maxWidth:.infinity).background(Color.black.ignoresSafeArea(edges:.bottom))
        }.fullScreenCover(isPresented:$full) { Player() }
    }
    func tabButton(_ index:Int,_ title:String,_ symbol:String) -> some View {
        Button { tab = index } label: {
            Image(systemName:symbol).font(.title3.bold()).frame(width:58,height:44)
                .foregroundStyle(tab == index ? Color.white : Color.muted)
                .background(tab == index ? Color.white.opacity(0.18) : Color.clear,in:Capsule())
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

func timeLabel(_ value:Double) -> String {
    String(format:"%d:%02d",Int(value)/60,Int(value)%60)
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
                        .foregroundStyle(active == i ? Color.white : .secondary).padding(.vertical,6).id(i)
                        .onTapGesture { music.seek(max(0,music.lines[i].time-offset)) }
                }
            }.onAppear { if let active { proxy.scrollTo(active,anchor:.center) } }.onChange(of:active) { _, next in
                if let next { withAnimation { proxy.scrollTo(next,anchor:.center) } }
            }
        }
    }
}

struct QueueEditor:View {
    @State private var section = 0
    @EnvironmentObject var music:Music
    var body:some View {
        VStack {
            HStack { Text("Очередь воспроизведения").font(.display(15)); Spacer(); EditButton().environment(\.locale,Locale(identifier:"ru")) }
            Chips(items:["Далее · \(music.queue.tracks.count)","История"],selection:$section)
            List {
                if section == 1 { Rows(songs:music.history) } else {
                ForEach(music.queue.tracks.indices,id:\.self) { i in
                    let song = music.queue.tracks[i]
                    Button { music.play(music.queue.tracks,i,fromWave:music.isWave) } label: {
                        HStack {
                            Art(song:song).frame(width:40,height:40)
                            VStack(alignment:.leading) {
                                Text(song.title).bold().foregroundStyle(i == music.queue.index ? Color.like : Color.white)
                                Text(song.artist).font(.caption).foregroundStyle(.secondary)
                            }.lineLimit(1)
                        }
                    }.accessibilityIdentifier("queue\(i)").deleteDisabled(i == music.queue.index)
                }
                .onMove { music.queue.reorder($0,to:$1) }
                .onDelete { music.queue.remove($0) }
                }
            }.listStyle(.plain)
        }
    }
}
