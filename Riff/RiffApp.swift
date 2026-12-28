import SwiftUI
import AVFoundation

@main struct RiffApp: App {
    @StateObject private var model = Music()
    var body: some Scene {
        WindowGroup {
            Group {
                if model.signedIn { Library() } else { Login() }
            }
            .environmentObject(model)
            .preferredColorScheme(.dark)
            .tint(.mint)
            .alert("Riff", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
                Button("Закрыть") { model.error = nil }
            } message: { Text(model.error ?? "") }
        }
    }
}

struct Login: View {
    @EnvironmentObject var music: Music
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
            Color.indigo.opacity(0.35).overlay(Image(systemName:"music.note"))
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
            }.buttonStyle(.plain)
        }
    }
}

struct Library: View {
    @EnvironmentObject var music: Music
    @State private var query = ""
    @State private var full = false
    var body: some View {
        TabView {
            NavigationStack {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:16) {
                        Button { music.play(music.wave,0) } label: {
                            HStack {
                                VStack(alignment:.leading) {
                                    Image(systemName:"waveform").font(.largeTitle)
                                    Text("Моя волна").font(.largeTitle.bold())
                                    Text("Для тебя").foregroundStyle(.white.opacity(0.75))
                                }
                                Spacer()
                                Image(systemName:"play.circle.fill").font(.system(size:60))
                            }.padding(24).foregroundStyle(.white).background(LinearGradient(colors:[.indigo,.purple],startPoint:.bottomLeading,endPoint:.topTrailing),in:RoundedRectangle(cornerRadius:26))
                        }.disabled(music.wave.isEmpty)
                        Text("Чарты треков").font(.title2.bold())
                        Rows(songs:music.chart)
                    }.padding()
                }.navigationTitle("Riff").refreshable { await music.load() }
            }.tabItem { Label("Главная",systemImage:"house.fill") }
            NavigationStack {
                List {
                    Section("Плейлисты") {
                        ForEach(music.lists,id:\.id) { item in
                            NavigationLink(item.name) { Playlist(item:item) }
                        }
                    }
                    Section("Любимые · \(music.likes.count)") { Rows(songs:music.likes) }
                }.navigationTitle("Медиатека").refreshable { await music.load() }
            }.tabItem { Label("Медиатека",systemImage:"books.vertical") }
            NavigationStack {
                List { Rows(songs:music.results) }.navigationTitle("Поиск")
                    .searchable(text:$query,prompt:"Трек или исполнитель")
                    .task(id:query) { await music.search(query) }
            }.tabItem { Label("Поиск",systemImage:"magnifyingglass") }
            NavigationStack {
                List {
                    Link("Поддержка",destination:URL(string:"https://t.me/Rifflrc_bot")!)
                    Button("Выйти",role:.destructive) { music.logout() }
                }.navigationTitle("Профиль")
            }.tabItem { Label("Профиль",systemImage:"person.circle") }
        }.task { await music.load() }
        .safeAreaInset(edge:.bottom) {
            if let song = music.queue.current {
                HStack {
                    Button { full = true } label: {
                        HStack {
                            Art(song:song).frame(width:44,height:44)
                            VStack(alignment:.leading) { Text(song.title).bold(); Text(song.artist).font(.caption) }.lineLimit(1)
                            Spacer()
                        }
                    }.buttonStyle(.plain)
                    Controls()
                }.padding(12).background(.thinMaterial)
            }
        }.sheet(isPresented:$full) { Player() }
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

struct Player: View {
    @EnvironmentObject var music: Music
    @State private var mode = 0
    var body: some View {
        VStack(spacing:20) {
            Picker("Плеер",selection:$mode) {
                Text("Трек").tag(0); Text("Текст").tag(1); Text("Очередь").tag(2)
            }.pickerStyle(.segmented)
            if let song = music.queue.current {
                if mode == 0 { Spacer(); Art(song:song); Spacer() }
                else if mode == 2 { List { Rows(songs:music.queue.tracks) } }
                else { Lyrics() }
                Text(song.title).font(.title.bold()).lineLimit(2)
                Text(song.artist).foregroundStyle(.secondary)
                Slider(value:Binding(get:{music.position},set:{music.seek($0)}),in:0...max(1,music.duration))
                Controls()
            }
        }.padding(24).presentationDragIndicator(.visible)
    }
}

struct Lyrics: View {
    @EnvironmentObject var music: Music
    var body: some View {
        let active = music.lines.lastIndex { $0.time <= music.position }
        ScrollViewReader { proxy in
            ScrollView {
                if music.lines.isEmpty { Text(music.plain).padding() }
                ForEach(music.lines.indices,id:\.self) { i in
                    Text(music.lines[i].text).font(.title2.bold()).frame(maxWidth:.infinity,alignment:.leading)
                        .foregroundStyle(active == i ? Color.mint : .secondary).padding(.vertical,6).id(i)
                        .onTapGesture { music.seek(music.lines[i].time) }
                }
            }.onChange(of:active) { _, next in
                if let next { withAnimation { proxy.scrollTo(next,anchor:.center) } }
            }
        }
    }
}
