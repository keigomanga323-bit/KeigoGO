import SwiftUI
import CoreLocation

struct SpotProposalView: View {
    @Bindable var viewModel: GameViewModel
    let playerLocation: CLLocation?

    @Environment(\.dismiss) private var dismiss
    @State private var placeName: String = ""
    @State private var note: String = ""
    @State private var geminiKey: String = ""
    @State private var isSubmitting: Bool = false
    @State private var evaluationResult: SpotEvaluationResult?

    var body: some View {
        NavigationStack {
            Form {
                Section("パソストップ候補を入力") {
                    TextField("場所の名前（例: 桜公園 / testスポット）", text: $placeName)
                    TextField("特徴・メモ（任意）", text: $note)

                    Button("「testスポット」をクイック入力") {
                        placeName = "testスポット"
                        note = "テスト用のパソストップ候補"
                    }
                    .font(.caption)
                }

                Section {
                    Text("「test」を含む名称を入力すると、AI審査をバイパスして即座にパソストップとして許可されます。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("AI設定（任意）") {
                    SecureField("Gemini API Key（空欄時はローカルAI判定）", text: $geminiKey)
                        .onChange(of: geminiKey) { _, newValue in
                            viewModel.aiEvaluator.geminiAPIKey = newValue
                        }
                }

                Section {
                    Button {
                        Task {
                            await submit()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if isSubmitting {
                                ProgressView()
                            } else {
                                Label("AIでふさわしい場所か判定して登録", systemImage: "sparkles")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                    }
                    .disabled(placeName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSubmitting || playerLocation == nil)
                }

                if let result = evaluationResult {
                    Section("AI判定結果") {
                        HStack {
                            Image(systemName: result.isApproved ? "checkmark.seal.fill" : "xmark.octagon.fill")
                                .foregroundStyle(result.isApproved ? .green : .red)
                                .font(.title2)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(result.isApproved ? "パソストップに認定されました！" : "認定されませんでした")
                                    .font(.headline)
                                    .foregroundStyle(result.isApproved ? .green : .red)
                                Text(result.reason)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if result.isApproved {
                            LabeledContent("レア度", value: result.suggestedRarity.rawValue)
                            Button("マップで確認する") {
                                dismiss()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            .navigationTitle("パソストップ AI審査")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                geminiKey = viewModel.aiEvaluator.geminiAPIKey
            }
        }
    }

    private func submit() async {
        guard let loc = playerLocation else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        evaluationResult = await viewModel.submitPasoStopCandidate(
            name: placeName,
            note: note,
            near: loc
        )
    }
}
