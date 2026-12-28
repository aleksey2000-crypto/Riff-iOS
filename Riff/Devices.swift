import SwiftUI

struct Speaker:Identifiable {
    let id,name:String
    let state:Object
    init?(_ data:Object) {
        guard let key = data["id"] as? String, key.range(of:"^[A-Za-z0-9_-]{8,80}$",options:.regularExpression) != nil,
              data["online"] as? Bool == true else { return nil }
        id = key
        name = data["name"] as? String ?? "Riff"
        state = data["playback"] as? Object ?? [:]
    }
}

extension Music {
    private var devicesRoute:String { "/api/riff/devices" }
    private var deviceRoute:String { devicesRoute+"/"+deviceID }
    private func statePayload() -> Object {
        guard let track = queue.current else { return ["active":false] }
        let chunk = queue.transferSlice
        let items = chunk.songs.map(\.payload)
        return ["track":track.payload,"queue":items,"queueIndex":chunk.index,"active":true,
                "positionMs":Int(position*1000),"durationMs":Int(duration*1000),"isPlaying":playing]
    }
    func sendCommand(_ action:String,to device:Speaker) async {
        var body:Object = ["id":UUID().uuidString,"action":action,"senderId":deviceID]
        if action == "handoff" { body["payload"] = statePayload() }
        do {
            _ = try await request(devicesRoute+"/"+device.id+"/commands",body:body)
            if action == "handoff" { pauseLocal() }
        } catch { self.error = error.localizedDescription }
    }
    func receive(_ state:Object) {
        var items = (state["queue"] as? [Object] ?? []).compactMap(Song.init)
        if items.isEmpty,let data = state["track"] as? Object,let track = Song(data) { items = [track] }
        let offset = max(0,(state["positionMs"] as? Double ?? 0)/1000)
        play(items,state["queueIndex"] as? Int ?? 0,at:offset,autoplay:state["isPlaying"] as? Bool ?? true)
    }

    // Only poll while the signed-in app is visible. Closing the screen cancels the task.
    func monitorDevices() async {
        guard signedIn,!demo else { return }
        var registered = Date.distantPast
        var published = Date.distantPast
        var previous = ""
        while !Task.isCancelled && signedIn {
            do {
                if Date().timeIntervalSince(registered) > 25 {
                    _ = try await request(devicesRoute,body:["id":deviceID,"name":"iPhone","platform":"ios"])
                    registered = Date()
                }
                if queue.current != nil && Date().timeIntervalSince(published) > 8 {
                    _ = try await request(deviceRoute+"/playback",body:statePayload())
                    published = Date()
                }
                let result = try await request(deviceRoute+"/commands",["waitMs":"5000"])
                let rows = result["devices"] as? [Object] ?? []
                devices = rows.compactMap(Speaker.init).filter { $0.id != deviceID }
                if let cmd = result["command"] as? Object,let id = cmd["id"] as? String,
                   id.range(of:"^[A-Za-z0-9_-]{8,80}$",options:.regularExpression) != nil {
                    if id != previous {
                        previous = id
                        let data = cmd["payload"] as? Object ?? [:]
                        switch cmd["action"] as? String {
                        case "next": move(1)
                        case "prev": move(-1)
                        case "stop": pauseLocal()
                        case "play-pause": toggle()
                        case "handoff","play-track": receive(data)
                        case "seek": seek((data["positionMs"] as? Double ?? 0)/1000)
                        default: break
                        }
                    }
                    _ = try await request(deviceRoute+"/commands/"+id+"/ack",body:[:])
                    published = .distantPast
                }
                try await Task.sleep(nanoseconds:3_000_000_000)
            } catch {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds:15_000_000_000)
            }
        }
    }
}

struct DevicesView: View {
    @EnvironmentObject var music:Music
    var body:some View {
        List {
            if music.devices.isEmpty {
                ContentUnavailableView("Нет других устройств",systemImage:"airplayaudio",description:Text("Открой Riff на другом устройстве с тем же аккаунтом."))
            }
            ForEach(music.devices) { speaker in
                Section(speaker.name) {
                    if let data = speaker.state["track"] as? Object,let song = Song(data) {
                        Text(song.title+" · "+song.artist).bold()
                        Button("Продолжить на iPhone") {
                            music.receive(speaker.state)
                            guard speaker.state["isPlaying"] as? Bool == true else { return }
                            Task {
                                for _ in 0..<60 {
                                    try? await Task.sleep(nanoseconds:250_000_000)
                                    guard music.queue.current?.id == song.id else { return }
                                    if music.hasStarted {
                                        await music.sendCommand("stop",to:speaker)
                                        return
                                    }
                                }
                            }
                        }
                    }
                    ForEach(["prev","play-pause","next"],id:\.self) { action in
                        Button(action == "prev" ? "Предыдущий" : action == "next" ? "Следующий" : "Пауза / воспроизведение") {
                            Task { await music.sendCommand(action,to:speaker) }
                        }
                    }
                    Button("Перенести на устройство") { Task { await music.sendCommand("handoff",to:speaker) } }
                        .disabled(music.queue.current == nil)
                }
            }
        }.navigationTitle("Устройства")
    }
}
