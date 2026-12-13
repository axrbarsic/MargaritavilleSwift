import SwiftUI

struct VoiceTranscriptionPanel: View {
    @Environment(\.interactionFeedback) private var feedback

    let title: String
    let target: VoiceAttachmentTarget
    let workSession: WorkSessionStore
    let onSaved: @MainActor () -> Void
    @State private var viewModel: VoiceNoteViewModel
    private let delivery = VoiceAttachmentDelivery.shared

    init(
        title: String,
        target: VoiceAttachmentTarget,
        workSession: WorkSessionStore,
        onSaved: @escaping @MainActor () -> Void = {}
    ) {
        self.title = title
        self.target = target
        self.workSession = workSession
        self.onSaved = onSaved
        _viewModel = State(initialValue: VoiceNoteViewModel(service: VoiceTranscriptionService(destination: target)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: toggleRecording) {
                HStack(spacing: 12) {
                    Image(systemName: viewModel.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                        .font(.system(size: 34, weight: .black))
                        .foregroundStyle(viewModel.isRecording ? OceanKeyTheme.open : OceanKeyTheme.accent)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(viewModel.isRecording ? "Остановить" : title)
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .foregroundStyle(.white)

                        Text(viewModel.statusText)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(OceanKeyTheme.secondaryText)
                            .lineLimit(2)
                    }

                    Spacer()
                }
                .padding(14)
                .background(.black.opacity(viewModel.isRecording ? 0.34 : 0.20))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(
                            (viewModel.isRecording ? OceanKeyTheme.open : OceanKeyTheme.accent).opacity(0.28),
                            lineWidth: 1
                        )
                }
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.canToggle)
            .opacity(viewModel.canToggle ? 1 : 0.68)

            if viewModel.isRecording {
                Text("Запись сохраняется на устройстве. Расшифровка зависит от поддержки русского языка на iPhone.")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(OceanKeyTheme.secondaryText.opacity(0.74))
            }
            if let error = delivery.errors[target] {
                Text(error).font(.footnote).foregroundStyle(OceanKeyTheme.pending)
            }
            if let draft = delivery.pending[target]?.first, !viewModel.isRecording {
                Button("Прикрепить сохранённый черновик") {
                    delivery.submit(draft, target: target, store: workSession, onSaved: onSaved)
                }
            }
        }
        .task { await delivery.refresh(target) }
        .onDisappear {
            viewModel.cancel()
        }
    }

    private func toggleRecording() {
        if viewModel.isRecording {
            feedback.tap()
        } else {
            feedback.holdStart()
        }
        viewModel.toggle(transcript: "", onTranscript: { _ in }) { [delivery, target, workSession, onSaved] result in
            delivery.submit(result.audioURL, target: target, store: workSession, onSaved: onSaved)
        }
    }
}

#Preview {
    VoiceTranscriptionPanel(title: "Голосовая заметка", target: .room("303"), workSession: .preview())
        .padding()
        .background(OceanKeyTheme.background)
}
