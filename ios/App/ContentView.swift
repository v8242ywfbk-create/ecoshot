import EchoShotCore
import SwiftUI

struct ContentView: View {
    let model: AppModel

    var body: some View {
        ZStack {
            model.camera.preview.ignoresSafeArea()
            countdown
            VStack(spacing: 14) {
                status
                Spacer()
                timers
                controls
            }
            .padding()
        }
        .background(.black)
        .preferredColorScheme(.dark)
    }

    /// Groß genug, um die Zahl aus einigen Metern Entfernung zu lesen.
    @ViewBuilder private var countdown: some View {
        if case .countdown(let remaining, _) = model.controller.phase {
            Text("\(remaining)")
                .font(.system(size: 260, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .foregroundStyle(.white)
                .shadow(radius: 12)
                .accessibilityIdentifier("countdown")
        }
    }

    private var status: some View {
        VStack(spacing: 6) {
            if let problem = model.problem {
                Text(problem).foregroundStyle(.yellow)
            } else if !model.controller.message.isEmpty {
                Text(model.controller.message).bold().accessibilityIdentifier("message")
            } else {
                Text("Sag: „Foto in 5 Sekunden“").bold()
            }
            if model.isListening {
                Label(model.transcript.isEmpty ? "Ich höre zu …" : model.transcript, systemImage: "mic.fill")
                    .font(.callout)
                    .lineLimit(2)
                    .truncationMode(.head)
            }
        }
        .multilineTextAlignment(.center)
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(0.55), in: .rect(cornerRadius: 18))
    }

    private var timers: some View {
        HStack(spacing: 12) {
            ForEach([3, 5, 10], id: \.self) { seconds in
                Button("\(seconds) s") { model.run(.shoot(seconds: seconds)) }
                    .accessibilityLabel("Foto in \(seconds) Sekunden")
                    .accessibilityIdentifier("timer-\(seconds)")
            }
        }
        .buttonStyle(.borderedProminent)
        .tint(.black.opacity(0.55))
    }

    private var controls: some View {
        HStack {
            roundButton(model.isListening ? "mic.fill" : "mic.slash.fill",
                        label: model.isListening ? "Sprachsteuerung ausschalten" : "Sprachsteuerung einschalten",
                        color: model.isListening ? .red : .black.opacity(0.55)) { model.toggleListening() }
            Spacer()
            if case .countdown = model.controller.phase {
                roundButton("xmark", label: "Countdown abbrechen", size: 78, color: .red) { model.run(.stop) }
            } else {
                Button { model.run(.shoot(seconds: 0)) } label: {
                    Circle().fill(.white).frame(width: 66).padding(6).overlay(Circle().stroke(.white, lineWidth: 3))
                }
                .accessibilityLabel("Foto aufnehmen")
                .disabled(model.controller.phase == .capturing)
            }
            Spacer()
            roundButton("arrow.triangle.2.circlepath.camera", label: "Kamera wechseln", color: .black.opacity(0.55)) {
                model.run(.switchCamera)
            }
        }
    }

    private func roundButton(_ icon: String, label: String, size: CGFloat = 58, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title2).foregroundStyle(.white)
                .frame(width: size, height: size).background(color, in: .circle)
        }
        .accessibilityLabel(label)
    }
}
