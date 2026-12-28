import SwiftUI
import CoreImage.CIFilterBuiltins

struct QRLogin: View {
    @EnvironmentObject var music:Music
    @Environment(\.dismiss) var dismiss
    @State private var attempt = 0
    @State private var image:UIImage?
    @State private var link:URL?
    @State private var pin = ""
    @State private var failure = ""

    var body:some View {
        VStack(spacing:20) {
            Text("Вход в Riff").font(.largeTitle.bold())
            if !failure.isEmpty {
                Text(failure)
                Button("Новый QR-код") { attempt += 1 }
            } else if let image,let link {
                Image(uiImage:image).interpolation(.none).resizable().frame(width:222,height:222).padding().background(.white,in:RoundedRectangle(cornerRadius:18))
                Text(pin).font(.title.monospacedDigit().bold()).tracking(6)
                Text("Сверь цифры в боте и подтверди вход. Можно открыть Telegram здесь или отсканировать код с другого телефона.")
                Link("Открыть Telegram",destination:link).buttonStyle(.borderedProminent)
            } else { ProgressView() }
            Button("Назад") { dismiss() }
        }.multilineTextAlignment(.center).padding(24)
        .task(id:attempt) { await requestLogin() }
    }

    @MainActor private func requestLogin() async {
        failure = ""; link = nil; image = nil; pin = ""
        let route = "/functions/v1/cinema-web"
        do {
            let reply = try await music.request(route,body:["action":"music-mobile"],auth:false)
            guard let id = reply["id"] as? String,id.range(of:"^[A-Za-z0-9_-]{32}$",options:.regularExpression) != nil,
                  let secret = reply["secret"] as? String,let digits = reply["pin"] as? String,
                  let url = URL(string:"https://t.me/Rifflrc_bot?start=web_"+id) else { throw URLError(.cannotParseResponse) }
            let filter = CIFilter.qrCodeGenerator()
            filter.message = Data(url.absoluteString.utf8)
            guard let qr = filter.outputImage,let cg = CIContext().createCGImage(qr,from:qr.extent) else { throw URLError(.cannotDecodeContentData) }
            image = UIImage(cgImage:cg)
            pin = digits
            link = url
            let deadline = Date().addingTimeInterval(120)
            while Date() < deadline {
                try await Task.sleep(nanoseconds:2_200_000_000)
                let answer = try await music.request(route,body:["action":"poll","id":id,"secret":secret],auth:false)
                if answer["waiting"] as? Bool == true { continue }
                try await music.verify(answer)
                return
            }
            throw URLError(.timedOut)
        } catch {
            if !Task.isCancelled { failure = "Код истёк или связь прервалась. Запроси новый код." }
        }
    }
}
