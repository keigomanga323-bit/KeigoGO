import SwiftUI

struct CollectionView: View {
    let stats: PlayerStats
    let onReset: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showResetAlert = false

    var body: some View {
        NavigationStack {
            List {
                Section("探索ステータス") {
                    LabeledContent("探索レベル", value: "Lv.\(stats.level)")
                    LabeledContent("累計スコア", value: "\(stats.totalScore) pt")
                    LabeledContent("累計獲得数", value: "\(stats.totalCollected) 個")
                    LabeledContent(
                        "図鑑コンプリート",
                        value: "\(stats.uniqueItemsCount) / \(TreasureItem.catalog.count) 種"
                    )
                }

                Section("トレジャー図鑑") {
                    ForEach(TreasureItem.catalog) { item in
                        let count = stats.collectedCounts[item.id, default: 0]
                        let discovered = count > 0

                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(discovered ? item.rarity.color.opacity(0.18) : Color.secondary.opacity(0.12))
                                    .frame(width: 44, height: 44)
                                Image(systemName: discovered ? item.symbolName : "questionmark")
                                    .font(.title3)
                                    .foregroundStyle(discovered ? item.rarity.color : .secondary)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(discovered ? item.name : "？？？")
                                        .font(.headline)
                                    Spacer()
                                    Text(item.rarity.rawValue)
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(item.rarity.color.opacity(0.15))
                                        .foregroundStyle(item.rarity.color)
                                        .clipShape(Capsule())
                                }
                                Text(discovered ? item.description : "まだ発見していません。街を歩いて探してみよう！")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if discovered {
                                    Text("獲得数: \(count)回")
                                        .font(.caption2)
                                        .foregroundStyle(.teal)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section {
                    Button("データをリセット", role: .destructive) {
                        showResetAlert = true
                    }
                }
            }
            .navigationTitle("図鑑・戦績")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") {
                        dismiss()
                    }
                }
            }
            .alert("データをリセットしますか？", isPresented: $showResetAlert) {
                Button("キャンセル", role: .cancel) {}
                Button("リセット", role: .destructive) {
                    onReset()
                }
            } message: {
                Text("獲得したスコアと図鑑の記録が初期化されます。")
            }
        }
    }
}
