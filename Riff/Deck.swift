import SwiftUI
struct PlaybackSettings:View {
    @EnvironmentObject var music:Music
    var body:some View {
        Form {
            Picker("Скорость",selection:Binding(get:{music.rate},set:music.speed)) {
                ForEach([Float(0.75),1,1.25,1.5,2],id:\.self) { n in Text("\(n,specifier:"%.2f")×").tag(n) }
            }
            Toggle("Перемешать",isOn:$music.shuffle)
            Toggle("Повтор трека",isOn:$music.repeatOne)
            Menu(music.sleepUntil == nil ? "Таймер сна" : "Таймер включён") {
                ForEach([15,30,60],id:\.self) { mins in Button("\(mins) мин") { music.sleepUntil = Date().addingTimeInterval(Double(mins*60)) } }
                Button("Отменить") { music.sleepUntil = nil }
            }
        }.navigationTitle("Звук").navigationBarTitleDisplayMode(.inline)
    }
}
struct Mini:View {
    var panelColor:Color { Color.floatingPanel.opacity(min(0.96,panelAlpha + 0.08)) }
    @EnvironmentObject var music:Music
    let song:Song
    @Binding var full:Bool
    let panelAlpha:Double
    var body:some View {
        HStack(spacing:10) {
            Button { full = true } label: {
                HStack {
                    Art(song:song,radius:8).frame(width:44,height:44)
                    VStack(alignment:.leading,spacing:2) {
                        Text(song.title).font(.bodyText(13.5).bold())
                        Text(song.artist).font(.bodyText(11.5)).foregroundStyle(Color.muted)
                    }.lineLimit(1)
                    Spacer()
                }.contentShape(Rectangle())
            }.accessibilityIdentifier("openPlayer")
            Heart(song:song)
            Button { music.toggle() } label: { Image(systemName:music.playing ? "pause.fill":"play.fill").font(.title2).frame(width:40,height:44) }
        }.buttonStyle(.plain).padding(.horizontal,10).frame(height:58).background(panelColor)
        .overlay(alignment:.bottom) {
            GeometryReader { g in
                Rectangle().fill(.tint).frame(width:g.size.width*min(1,max(0,music.position/max(1,music.duration))),height:2)
            }.frame(height:2)
        }.clipShape(RoundedRectangle(cornerRadius:16))
        .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(.white.opacity(0.11),lineWidth:0.75))
        .padding(.horizontal,12)
    }
}
struct Heart:View {
    @EnvironmentObject var music:Music
    let song:Song
    var body:some View {
        let liked = music.likes.contains { $0.cloudKey == song.cloudKey }
        Button { Task { await music.changeFavorite(song) } } label: {
            Image(systemName:liked ? "heart.fill":"heart").font(.title3).foregroundStyle(liked ? Color.like:Color.white).frame(width:40,height:44)
        }.accessibilityIdentifier("favorite")
    }
}
struct Player: View {
    @EnvironmentObject var music:Music
    @Environment(\.dismiss) var dismiss
    @State private var mode = 0
    @State private var queue = false
    @State private var sound = false
    @State private var devices = false
    @AppStorage("lyricsSource") private var source = "auto"
    var body:some View {
        VStack(spacing:10) {
            HStack {
                Button { dismiss() } label: { Image(systemName:"chevron.down").frame(width:40,height:40).background(Color.panel,in:Circle()) }
                Spacer()
                Label(music.isWave ? "Моя волна":"Riff Music",systemImage:"waveform").font(.bodyText(13).bold())
                Spacer()
                Button { queue = true } label: { Image(systemName:"music.note.list").frame(width:40,height:40).background(Color.panel,in:Circle()) }.accessibilityIdentifier("openQueue")
                if let song = music.queue.current {
                    ShareMusic(tracks:[song],title:song.title).id(song.id).frame(width:40,height:40).background(Color.panel,in:Circle())
                }
            }
            Picker("Плеер",selection:$mode) {
                Text("Трек").tag(0); Text("Текст").tag(1)
            }.pickerStyle(.segmented).frame(width:200)
            if let song = music.queue.current {
                if mode == 0 {
                    Art(song:song,radius:22).frame(maxWidth:.infinity,maxHeight:.infinity)
                        .gesture(DragGesture().onEnded { swipe in
                            if abs(swipe.translation.width) > 54 { music.move(swipe.translation.width < 0 ? 1 : -1) }
                        })
                } else {
                    Lyrics().frame(maxHeight:.infinity)
                    HStack {
                        Picker("Источник",selection:$source) {
                            Text("Авто").tag("auto"); Text("LRCLIB").tag("lrclib"); Text("Musixmatch").tag("lrcmux"); Text("Genius").tag("genius")
                        }.onChange(of:source) { _,_ in Task { await music.fetchLyrics() } }
                        Spacer()
                        Button("Повторить поиск текста") { Task { await music.fetchLyrics() } }.font(.caption).disabled(music.demo)
                    }
                }
                HStack(spacing:6) {
                    VStack(alignment:.leading,spacing:5) {
                        Text(song.title).font(.display(20)).lineLimit(2).minimumScaleFactor(0.75)
                        Text(song.artist).font(.bodyText(14)).foregroundStyle(Color.muted).lineLimit(1)
                    }
                    Spacer()
                    Button { devices = true } label: { Image(systemName:"airplayaudio").frame(width:36,height:44) }
                    Button { sound = true } label: { Image(systemName:"slider.horizontal.3").frame(width:36,height:44) }
                    Heart(song:song)
                }
                VStack(spacing:0) {
                    Slider(value:Binding(get:{music.position},set:{music.seek($0)}),in:0...max(1,music.duration))
                    HStack { Text(timeLabel(music.position)); Spacer(); Text(timeLabel(music.duration)) }.font(.caption.monospacedDigit()).foregroundStyle(Color.muted)
                }
                controls(song)
            }
        }.buttonStyle(.plain).padding(.horizontal,20).padding(.vertical,10)
        .background(Color(white:0.02).ignoresSafeArea())
        .sheet(isPresented:$queue) { QueueEditor().padding(18).presentationDragIndicator(.visible) }
        .sheet(isPresented:$sound) { NavigationStack { PlaybackSettings() }.presentationDetents([.medium,.large]) }
        .sheet(isPresented:$devices) { NavigationStack { DevicesView() } }
        .onAppear {
            #if DEBUG && targetEnvironment(simulator)
            if music.demo && ProcessInfo.processInfo.arguments.contains("-lyrics") { mode = 1 }
            if music.demo && ProcessInfo.processInfo.arguments.contains("-queue") { queue = true }
            #endif
        }
    }
    func controls(_ song:Song) -> some View {
        HStack(spacing:0) {
            Button { Task { await music.changeFavorite(song,dislike:true) } } label: {
                Image(systemName:music.disliked.contains(song) ? "hand.thumbsdown.fill":"hand.thumbsdown").frame(width:44,height:44)
            }
            Spacer()
            Button { music.move(-1) } label: { Image(systemName:"backward.end.fill").font(.title).frame(width:48,height:48) }
            Spacer()
            Button { music.toggle() } label: { Image(systemName:music.playing ? "pause.circle.fill":"play.circle.fill").font(.system(size:66)) }
            Spacer()
            Button { music.move(1) } label: { Image(systemName:"forward.end.fill").font(.title).frame(width:48,height:48) }
            Spacer()
            Button { Task { await music.extendWave(); music.play(music.wave,0,fromWave:true) } } label: { Image(systemName:"shuffle").frame(width:44,height:44) }.accessibilityLabel("Новая волна")
        }.font(.title3)
    }
}
