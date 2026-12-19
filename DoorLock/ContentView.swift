import SwiftUI
import LocalAuthentication

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var input = ""
    @State private var offsetX: CGFloat = 0
    @State private var welcome = false
    @State private var settings = false
    @State private var message = ""
    @State private var now = Date()
    @State private var showScan = false

    private let rows = [["1","2","3"],["4","5","6"],["7","8","9"],["bio","0","del"]]

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.08), Color(white: 0.18)],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 28) {
                Spacer()
                Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(.white)
                Text("Введите код").font(.title3).foregroundStyle(.white.opacity(0.8))
                HStack(spacing: 18) {
                    ForEach(0..<4, id: \.self) { i in
                        Circle()
                            .fill(i < input.count ? Color.white : Color.clear)
                            .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 2))
                            .frame(width: 18, height: 18)
                    }
                }
                .offset(x: offsetX)
                Text(locked ? "Заблокировано: \(remaining) с" : message).font(.footnote).foregroundStyle(.red).frame(height: 18)
                VStack(spacing: 16) {
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: 24) {
                            ForEach(row, id: \.self) { key in keyView(key) }
                        }
                    }
                }
                Button { if locked { Haptics.error() } else { showScan = true } } label: {
                    Label("Сканировать код карты", systemImage: "qrcode.viewfinder")
                        .font(.footnote).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
            }
            if welcome {
                WelcomeView().transition(.opacity).zIndex(1)
            }
        }
        .sheet(isPresented: $settings) { SettingsView().environmentObject(store) }
        .fullScreenCover(isPresented: $showScan) {
            ScanSheet(title: "Наведите на код карты") { handleCard($0) }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { now = $0 }
    }

    @ViewBuilder
    private func keyView(_ key: String) -> some View {
        Button {
            tap(key)
        } label: {
            Group {
                if key == "bio" { Image(systemName: "touchid").font(.system(size: 32)) }
                else if key == "del" { Image(systemName: "delete.left").font(.system(size: 26)) }
                else { Text(key).font(.system(size: 34, weight: .medium)) }
            }
            .foregroundStyle(.white)
            .frame(width: 80, height: 80)
            .background(Circle().fill(Color.white.opacity(key == "bio" || key == "del" ? 0.0 : 0.12)))
        }
    }

    private var remaining: Int {
        max(0, Int((store.lockUntil ?? .distantPast).timeIntervalSince(now).rounded(.up)))
    }
    private var locked: Bool { remaining > 0 }

    private func handleCard(_ v: String) {
        if store.checkCard(v) {
            store.registerSuccess()
            openDoor()
        } else {
            store.registerFail()
            message = "Код карты не распознан"
            Haptics.error()
        }
    }

    private func tap(_ key: String) {
        message = ""
        switch key {
        case "bio": Haptics.bio(); biometric()
        case "del": Haptics.delete(); if !input.isEmpty { input.removeLast() }
        default:
            guard !locked else { Haptics.error(); return }
            guard input.count < 4 else { return }
            Haptics.tap()
            input += key
            if input.count == 4 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { submit() }
            }
        }
    }

    private func submit() {
        let r = store.check(input)
        input = ""
        switch r {
        case .admin: store.registerSuccess(); settings = true
        case .ok: store.registerSuccess(); openDoor()
        case .denied:
            message = "Неверный код"
            store.registerFail()
            Haptics.error()
            withAnimation(.linear(duration: 0.05).repeatCount(6, autoreverses: true)) { offsetX = 10 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { offsetX = 0 }
        }
    }

    private func biometric() {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) else {
            message = "Биометрия недоступна"
            return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                           localizedReason: "Открыть дверь") { ok, _ in
            DispatchQueue.main.async { if ok { store.registerSuccess(); openDoor() } else { Haptics.error() } }
        }
    }

    private func openDoor() {
        Haptics.unlock()
        withAnimation(.easeInOut(duration: 0.4)) { welcome = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + store.openSeconds) {
            withAnimation(.easeInOut(duration: 0.4)) { welcome = false }
        }
    }
}

struct WelcomeView: View {
    @State private var phase = false
    var body: some View {
        ZStack {
            Color(red: 0.0, green: 0.35, blue: 0.15)
            LinearGradient(colors: [Color(red: 0.2, green: 0.9, blue: 0.5),
                                    Color(red: 0.65, green: 1.0, blue: 0.75)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(phase ? 1 : 0)
            VStack(spacing: 20) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 90))
                Text("Добро пожаловать!").font(.largeTitle.bold())
            }
            .foregroundStyle(.white)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { phase = true }
        }
    }
}
