import SwiftUI

extension Color {
    static let panel = Color(white:0.105)
    static let muted = Color(red:0.62,green:0.62,blue:0.65)
    static let like = Color(red:1,green:0.30,blue:0.43)
}
extension Font {
    static func display(_ size:CGFloat) -> Font {
        let prefs = UserDefaults.standard
        return .custom(prefs.bool(forKey:"interHeadings") ? "Inter-Regular":"Unbounded-Regular",size:size*(prefs.object(forKey:"fontScale") as? Double ?? 1)).weight(.black)
    }
    static func bodyText(_ size:CGFloat) -> Font { .custom("Inter-Regular",size:size*(UserDefaults.standard.object(forKey:"fontScale") as? Double ?? 1)) }
}
struct Badge:View {
    let size:CGFloat
    private static let logo:UIImage = {
        if let path = Bundle.main.path(forResource:"riff_mark",ofType:"png"),let mark = UIImage(contentsOfFile:path) { return mark }
        return UIImage(systemName:"waveform.circle.fill")!
    }()
    var body:some View {
        Image(uiImage:Self.logo).resizable().scaledToFit().frame(width:size,height:size).clipShape(Circle())
    }
}
struct Chips:View {
    let items:[String]
    @Binding var selection:Int
    var body:some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:8) {
                ForEach(items.indices,id:\.self) { i in
                    Button(items[i]) { selection = i }
                        .font(.bodyText(13).bold()).padding(.vertical,9).padding(.horizontal,15)
                        .foregroundStyle(i == selection ? Color.black : Color.white)
                        .background(i == selection ? Color.white : Color.panel,in:Capsule())
                }
            }
        }.buttonStyle(.plain)
    }
}
struct SearchBox:View {
    @Binding var value:String
    let prompt:String
    var body:some View {
        HStack {
            Image(systemName:"magnifyingglass").foregroundStyle(Color.muted)
            TextField(prompt,text:$value).autocorrectionDisabled().submitLabel(.search)
            if !value.isEmpty { Button { value = "" } label: { Image(systemName:"xmark") } }
        }.font(.bodyText(15)).padding(15).background(Color.panel,in:RoundedRectangle(cornerRadius:14))
    }
}
struct ShelfCover:View {
    var offline = false
    var body:some View {
        Image(uiImage:UIImage(named:offline ? "riff_downloaded_cover.webp":"riff_liked_cover.webp") ?? UIImage(systemName:offline ? "arrow.down.circle.fill":"heart.fill")!)
            .resizable().scaledToFill().aspectRatio(1,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:16))
    }
}
struct MixArt:View {
    let tracks:[Song]
    var body:some View {
        VStack(spacing:0) {
            ForEach(0..<2,id:\.self) { y in
                HStack(spacing:0) {
                    ForEach(0..<2,id:\.self) { x in
                        if !tracks.isEmpty { Art(song:tracks[(2*y+x)%tracks.count],radius:0) }
                    }
                }
            }
        }.aspectRatio(1,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:16))
    }
}
struct ShareMusic:View {
    @EnvironmentObject var music:Music
    let tracks:[Song]
    let title:String
    @State private var busy = false
    @State private var link:URL?
    @State private var failed = false
    var body:some View {
        Button {
            busy = true
            Task {
                defer { busy = false }
                do { link = try await music.share(tracks,title:title) }
                catch { failed = true }
            }
        } label: {
            if busy { ProgressView() } else { Image(systemName:"square.and.arrow.up") }
        }.disabled(music.demo || tracks.isEmpty || busy).accessibilityLabel("Поделиться")
        .sheet(isPresented:Binding(get:{link != nil},set:{ if !$0 { link = nil } })) {
            if let link { Activity(link:link).presentationDetents([.medium,.large]) }
        }.alert("Не удалось создать ссылку",isPresented:$failed) { Button("Закрыть") {} }
    }
}
struct Activity:UIViewControllerRepresentable {
    let link:URL
    func makeUIViewController(context:Context) -> UIActivityViewController { UIActivityViewController(activityItems:[link],applicationActivities:nil) }
    func updateUIViewController(_ controller:UIActivityViewController,context:Context) {}
}
struct Home:View {
    @EnvironmentObject var music:Music
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    HStack(spacing:10) {
                        Badge(size:40)
                        Text("Riff").font(.display(20))
                        Spacer()
                        NavigationLink { CollectionScreen(name:"История",tracks:music.history) } label: { Image(systemName:"clock.arrow.circlepath").frame(width:40,height:40) }
                    }
                    MyWave()
                    if !music.mixes.isEmpty {
                        HStack {
                            Label("Подборки",systemImage:"square.stack.fill").font(.display(17))
                            Spacer()
                            Button { Task { await music.load() } } label: { Image(systemName:"arrow.clockwise").foregroundStyle(Color.muted) }
                        }
                        ScrollView(.horizontal,showsIndicators:false) {
                            HStack(spacing:12) {
                                ForEach(Array(music.mixes.enumerated()),id:\.offset) { i,mix in
                                    MixCard(mix:mix,index:i)
                                }
                            }
                        }
                    }
                    LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:8) {
                        NavigationLink { CollectionScreen(name:"Любимые треки",tracks:music.likes) } label: {
                            HStack { ShelfCover().frame(width:54,height:54); Text("Любимые треки"); Spacer() }
                                .frame(height:54).background(Color.panel,in:RoundedRectangle(cornerRadius:14))
                        }
                        ForEach(music.history.prefix(3).indices,id:\.self) { i in
                            Button { music.play(music.history,i) } label: {
                                HStack { Art(song:music.history[i],radius:0).frame(width:54,height:54); Text(music.history[i].title); Spacer() }
                                    .frame(height:54).background(Color.panel).clipShape(RoundedRectangle(cornerRadius:14))
                            }
                        }
                    }.font(.bodyText(12.5).bold()).lineLimit(2).buttonStyle(.plain)
                    HStack {
                        Text("Для вас").font(.display(18))
                        Spacer()
                        Button("Ещё") { Task { await music.extendWave() } }.font(.bodyText(13))
                    }
                    VStack(spacing:14) { Rows(songs:Array(music.wave.prefix(6))) }
                    if !music.history.isEmpty {
                        NavigationLink { CollectionScreen(name:"История",tracks:music.history) } label: {
                            HStack { Text("Недавнее").font(.display(18)); Spacer(); Text("Все").font(.bodyText(13)) }
                        }
                        VStack(spacing:14) { Rows(songs:Array(music.history.prefix(4))) }
                    }
                    Text("Чарты").font(.display(18))
                    NavigationLink { CollectionScreen(name:"Чарт дня",tracks:music.chart) } label: {
                        Label("Чарт дня",systemImage:"chart.bar.fill").font(.headline)
                        Spacer()
                        Image(systemName:"chevron.right")
                    }
                    VStack(spacing:14) { Rows(songs:Array(music.chart.prefix(5))) }
                }.padding(.horizontal,18).padding(.bottom,16)
            }.refreshable { await music.load() }
        }
    }
}
struct MixCard:View {
    let mix:CollectionRow
    let index:Int
    var body:some View {
        NavigationLink { CollectionScreen(name:mix.name,tracks:mix.songs) } label: {
            VStack(alignment:.leading,spacing:6) {
                MixArt(tracks:mix.songs).frame(width:154,height:154)
                    .overlay(alignment:.topLeading) { Text("MIX 0\(index+1)").font(.caption2.bold()).padding(6).background(.black.opacity(0.7),in:RoundedRectangle(cornerRadius:7)).padding(6) }
                Text(mix.name.replacingOccurrences(of:"Daily Mix",with:"Микс дня")).font(.bodyText(13.5).bold())
                Text(mix.songs.prefix(3).map(\.artist).joined(separator:", ")).font(.bodyText(12)).foregroundStyle(Color.muted)
            }.lineLimit(1).frame(width:154,alignment:.leading)
        }.buttonStyle(.plain).overlay(alignment:.topTrailing) {
            ShareMusic(tracks:mix.songs,title:mix.name).font(.caption).frame(width:32,height:32).background(.black.opacity(0.65),in:Circle()).padding(6)
        }
    }
}
struct Shelf:View {
    @EnvironmentObject var music:Music
    @State private var query = ""
    @State private var tab = 0
    func matches(_ value:String) -> Bool { query.isEmpty || value.localizedCaseInsensitiveContains(query) }
    var body:some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:16) {
                    SearchBox(value:$query,prompt:"Поиск в медиатеке...")
                    Chips(items:["Все","Любимые и скачанные","Плейлисты","Исполнители"],selection:$tab)
                    if tab <= 1 {
                        HStack(spacing:12) {
                            libraryTile(false)
                            libraryTile(true)
                        }.buttonStyle(.plain)
                        if !query.isEmpty {
                            Rows(songs:music.likes.filter { matches($0.title+" "+$0.artist) })
                        }
                    }
                    if tab == 0 || tab == 2 {
                        HStack {
                            Text("Плейлисты").font(.display(18)); Spacer()
                            NavigationLink { ImportScreen() } label: { Image(systemName:"plus.circle.fill").font(.title2) }
                        }
                        NavigationLink { ImportScreen() } label: { Label("Импорт музыки",systemImage:"square.and.arrow.down") }
                        ForEach(music.lists.filter { matches($0.name) }) { item in
                            NavigationLink { Playlist(item:item) } label: { Label(item.name,systemImage:"music.note.list") }
                        }
                        ForEach(music.mixes.filter { matches($0.name) }) { mix in
                            NavigationLink { CollectionScreen(name:mix.name,tracks:mix.songs) } label: {
                                HStack { MixArt(tracks:mix.songs).frame(width:52,height:52); Text(mix.name).bold() }
                            }
                        }
                    }
                    if tab == 0 || tab == 3 {
                        Text("Исполнители").font(.display(18))
                        ForEach(Array(Set(music.likes.map(\.artist))).sorted().filter(matches),id:\.self) { name in
                            let songs = music.likes.filter { $0.artist == name }
                            NavigationLink { CollectionScreen(name:name,tracks:songs) } label: {
                                HStack {
                                    if let song = songs.first { Art(song:song).frame(width:48,height:48).clipShape(Circle()) }
                                    Text(name).bold()
                                }
                            }
                        }
                    }
                }.padding(16)
            }.navigationTitle("Медиатека").navigationBarTitleDisplayMode(.inline).refreshable { await music.load() }
        }
    }
    func libraryTile(_ offline:Bool) -> some View {
        let name = offline ? "Скачанные":"Любимые треки"
        let tracks = offline ? music.downloads:music.likes
        return NavigationLink { CollectionScreen(name:name,tracks:tracks) } label: {
            VStack(alignment:.leading,spacing:5) {
                ShelfCover(offline:offline)
                Text(name).font(.bodyText(14).bold())
                Text(offline ? "\(tracks.count) на телефоне":"\(tracks.count) треков · с офлайном").font(.bodyText(11.5)).foregroundStyle(Color.muted)
            }
        }.accessibilityIdentifier(offline ? "offline":"favorites")
    }
}
struct Discover:View {
    @EnvironmentObject var music:Music
    @Binding var query:String
    let categories = ["Поп","Хип-хоп","Рок","Электроника","Инди","R&B","Лоу-фай","Дэнс"]
    let colors = [0x0A3D3F,0x542047,0x0D1B2A,0x151A5E,0x283618,0x8C1C5A,0x803925,0x932F48]
    let ends = [0x1AA6A6,0xD43E72,0x1B4965,0x7A1FA2,0x606C38,0xE84393,0xDD8152,0xEE5885]
    func tone(_ v:Int) -> Color { Color(red:Double(v>>16)/255,green:Double(v>>8 & 255)/255,blue:Double(v & 255)/255) }
    var body:some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:14) {
                    SearchBox(value:$query,prompt:"Трек, исполнитель или альбом")
                    if query.isEmpty {
                        Label("Категории",systemImage:"sparkles").font(.display(18))
                        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:10) {
                            ForEach(categories.indices,id:\.self) { i in
                                Button { query = categories[i] } label: {
                                    Text(categories[i]).font(.bodyText(16).bold()).padding(12)
                                        .frame(maxWidth:.infinity,minHeight:82,alignment:.bottomLeading)
                                        .background(LinearGradient(colors:[tone(colors[i]),tone(ends[i])],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
                                }
                            }
                        }.buttonStyle(.plain)
                        Text("Недавнее").font(.display(17))
                        Rows(songs:music.history)
                    } else { Rows(songs:music.results) }
                }.padding(16)
            }.navigationTitle("Поиск").navigationBarTitleDisplayMode(.inline)
            .task(id:query) { await music.search(query) }
        }
    }
}
struct Profile:View {
    @EnvironmentObject var music:Music
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(spacing:14) {
                    VStack(spacing:12) {
                    Badge(size:82).clipShape(Circle()).overlay(Circle().stroke(.white.opacity(0.22)))
                    Text("Твой Riff").font(.display(21))
                    HStack {
                        count(music.likes.count,"лайков")
                        count(music.lists.count,"плейлистов")
                        count(Set(music.likes.map(\.artist)).count,"исполнителей")
                    }
                    Button { Task { await music.load() } } label: {
                        Text("Синхронизировать").bold().frame(maxWidth:.infinity).padding(14).foregroundStyle(.black).background(Color(white:0.89),in:Capsule())
                    }.disabled(music.pending.contains("home"))
                    }.padding(18).background(LinearGradient(colors:[Color(red:0.12,green:0.11,blue:0.16),Color.panel],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:20))
                    NavigationLink { PlaybackSettings() } label: { row("slider.horizontal.3","Звук","Скорость, таймер и воспроизведение") }
                    NavigationLink { SettingsScreen() } label: { row("gearshape","Все настройки","Оформление, караоке, импорт") }.accessibilityIdentifier("settings")
                    NavigationLink { CollectionScreen(name:"Не рекомендовать",tracks:music.disliked) } label: { row("hand.thumbsdown","Не рекомендовать","Исключённые треки") }
                    NavigationLink { DevicesView() } label: { row("airplayaudio","Устройства","Управление плеером") }
                    Button { Task { await music.load(); await music.extendWave() } } label: { row("arrow.clockwise","Обновить список и миксы","Пересобрать рекомендации") }
                    Link(destination:URL(string:"https://t.me/Rifflrc_bot")!) { row("headphones","Поддержка и Telegram-бот","@Rifflrc_bot · подписка и помощь") }
                    Button { music.logout() } label: { row("person.circle","Выйти","Завершить сеанс") }
                }.padding(16)
            }.navigationTitle("Профиль").navigationBarTitleDisplayMode(.inline)
        }
    }
    func count(_ n:Int,_ title:String) -> some View {
        VStack { Text(String(n)).font(.display(18)); Text(title).font(.bodyText(11.5)).foregroundStyle(Color.muted) }.frame(maxWidth:.infinity)
    }
    func row(_ icon:String,_ name:String,_ subtitle:String) -> some View {
        HStack(spacing:12) {
            Image(systemName:icon).frame(width:38,height:38).background(.white.opacity(0.07),in:Circle())
            VStack(alignment:.leading,spacing:4) {
                Text(name).font(.bodyText(15).bold())
                Text(subtitle).font(.bodyText(12)).foregroundStyle(Color.muted)
            }
            Spacer()
            Image(systemName:"chevron.right").font(.caption)
        }.multilineTextAlignment(.leading).padding(13).background(Color.panel,in:RoundedRectangle(cornerRadius:18))
    }
}
