import SwiftUI

struct MyWave:View {
    @EnvironmentObject var music:Music
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("reduce") private var quiet = false
    var body:some View {
        let active = music.isWave && music.playing
        Button {
            if music.isWave { music.toggle() }
            else if !music.wave.isEmpty { music.play(music.wave,0,fromWave:true) }
            else { Task { await music.extendWave(); music.play(music.wave,0,fromWave:true) } }
        } label: {
            VStack(spacing:8) {
                TimelineView(.animation(minimumInterval:1.0/24,paused:!active || reduceMotion || quiet)) { t in
                    let phase = active && !reduceMotion && !quiet ? t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:6.8)*2*Double.pi/6.8 : 0
                    Canvas { context,size in
                        let step = max(4.0,size.width/76)
                        for col in 0...76 {
                            let x = Double(col)*step/size.width
                            let crest = sin(x*6.1-1.8+0.26*sin(phase))
                            let center = 0.53-0.235*crest+0.035*sin(10*x+phase)
                            let width = 0.19+0.06*sin(x*9-phase)
                            let edge = min(1,max(0,sin(x*Double.pi)*3))
                            for row in 0...Int(size.height/step) {
                                let d = (Double(row)*step/size.height-center)/width
                                let intensity = (1-d*d)*edge
                                guard intensity > 0.02 else { continue }
                                let radius = step*(0.13+0.31*intensity)
                                let rect = CGRect(x:x*size.width-radius,y:Double(row)*step-radius,width:radius*2,height:radius*2)
                                context.fill(Path(ellipseIn:rect),with:.color(.white.opacity(intensity)))
                            }
                        }
                    }
                }.aspectRatio(1.55,contentMode:.fit).frame(maxHeight:275)
                HStack {
                    VStack(alignment:.leading,spacing:3) {
                        Text("Моя волна").font(.display(27)).tracking(-0.9)
                        Text(active ? "Играет для тебя" : "Музыка по твоему вкусу").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName:active ? "pause.circle.fill":"play.circle.fill").font(.system(size:56))
                }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("wave")
    }
}
