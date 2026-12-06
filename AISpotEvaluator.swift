import Foundation
import CoreLocation

/// 場所が「パソストップ」としてふさわしいかを AI（またはローカルルール）で判定するサービス
final class AISpotEvaluator {
    /// Gemini APIキー（未設定時はローカルのスマート判定エンジンに自動フォールバック）
    var geminiAPIKey: String = ""

    /// 場所名・メモ・カテゴリをもとにパソストップ適合性を判定
    func evaluate(
        placeName: String,
        note: String = "",
        category: String = "",
        coordinate: CLLocationCoordinate2D
    ) async -> SpotEvaluationResult {
        let trimmedName = placeName.trimmingCharacters(in: .whitespacesAndNewlines)

        // ルール1: "test" が含まれていたら無条件で許可（大文字・小文字区別なし）
        if trimmedName.localizedCaseInsensitiveContains("test") ||
           note.localizedCaseInsensitiveContains("test") {
            return SpotEvaluationResult(
                isApproved: true,
                reason: "「test」が含まれているため、テスト用パソストップとして許可されました。",
                suggestedRarity: .rare,
                isTestBypass: true
            )
        }

        guard !trimmedName.isEmpty else {
            return SpotEvaluationResult(
                isApproved: false,
                reason: "場所名が空のため判定できません。",
                suggestedRarity: .common,
                isTestBypass: false
            )
        }

        // ルール2: Gemini API キーが設定されている場合は AI で判定
        if !geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let apiResult = await evaluateWithGeminiAPI(
                placeName: trimmedName,
                note: note,
                category: category,
                coordinate: coordinate
            ) {
                return apiResult
            }
        }

        // ルール3: オフライン / APIキー未設定時のスマートヒューリスティック判定
        return evaluateLocally(placeName: trimmedName, note: note, category: category)
    }

    private func evaluateLocally(
        placeName: String,
        note: String,
        category: String
    ) -> SpotEvaluationResult {
        let combined = "\(placeName) \(note) \(category)"

        // 不適切な場所（危険・私有地・立入禁止など）
        let blockedKeywords = ["高速道路", "線路", "立入禁止", "私有地", "工場内", "工事現場", "墓地", "病院", "救急"]
        if let blocked = blockedKeywords.first(where: { combined.localizedCaseInsensitiveContains($0) }) {
            return SpotEvaluationResult(
                isApproved: false,
                reason: "「\(blocked)」は安全性または公共マナーの観点からパソストップに不適と判定されました。",
                suggestedRarity: .common,
                isTestBypass: false
            )
        }

        // ランドマーク・公共性の高い場所
        let highValueKeywords = ["公園", "神社", "寺", "城", "美術館", "博物館", "図書館", "展望", "広場", "モニュメント", "史跡"]
        if highValueKeywords.contains(where: { combined.localizedCaseInsensitiveContains($0) }) {
            return SpotEvaluationResult(
                isApproved: true,
                reason: "公共性が高くランドマークとして親しまれている場所のため、パソストップに認定されました。",
                suggestedRarity: .epic,
                isTestBypass: false
            )
        }

        let standardKeywords = ["駅", "カフェ", "商店街", "川", "橋", "ホール", "センター", "学校", "郵便局", "タワー"]
        if standardKeywords.contains(where: { combined.localizedCaseInsensitiveContains($0) }) {
            return SpotEvaluationResult(
                isApproved: true,
                reason: "多くの人が安全に立ち寄れるスポットのため、パソストップとして許可されました。",
                suggestedRarity: .rare,
                isTestBypass: false
            )
        }

        // 一般的な名前でも安全そうな場合
        if combined.count >= 2 {
            return SpotEvaluationResult(
                isApproved: true,
                reason: "周辺の探索ポイントとして問題ないとAI判定されました。",
                suggestedRarity: .common,
                isTestBypass: false
            )
        }

        return SpotEvaluationResult(
            isApproved: false,
            reason: "パソストップとしての特徴が不足しています。具体的な施設名や特徴を入力してください。",
            suggestedRarity: .common,
            isTestBypass: false
        )
    }

    private func evaluateWithGeminiAPI(
        placeName: String,
        note: String,
        category: String,
        coordinate: CLLocationCoordinate2D
    ) async -> SpotEvaluationResult? {
        guard let url = URL(
            string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=\(geminiAPIKey)"
        ) else {
            return nil
        }

        let prompt = """
        あなたは位置情報ゲームの審査AIです。以下の場所が「パソストップ（プレイヤーが立ち寄る安全なチェックポイント）」としてふさわしいか判定し、JSONのみで返答してください。
        条件: 公園・駅・名所・公共施設・店舗などは許可(true)。私有地・危険区域・高速道路・線路などは却下(false)。
        場所名: \(placeName)
        カテゴリ: \(category)
        メモ: \(note)
        緯度経度: \(coordinate.latitude), \(coordinate.longitude)

        JSON形式:
        {"approved": true/false, "reason": "日本語で簡潔な理由", "rarity": "common|rare|epic|legendary"}
        """

        let body: [String: Any] = [
            "contents": [
                ["parts": [["text": prompt]]]
            ],
            "generationConfig": [
                "responseMimeType": "application/json"
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode) else {
                return nil
            }

            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let candidates = json["candidates"] as? [[String: Any]],
               let content = candidates.first?["content"] as? [String: Any],
               let parts = content["parts"] as? [[String: Any]],
               let text = parts.first?["text"] as? String,
               let innerData = text.data(using: .utf8),
               let parsed = try JSONSerialization.jsonObject(with: innerData) as? [String: Any] {
                let approved = parsed["approved"] as? Bool ?? false
                let reason = parsed["reason"] as? String ?? "AI審査が完了しました。"
                let rarityStr = (parsed["rarity"] as? String ?? "common").lowercased()
                let rarity: SpotRarity
                switch rarityStr {
                case "rare": rarity = .rare
                case "epic": rarity = .epic
                case "legendary": rarity = .legendary
                default: rarity = .common
                }
                return SpotEvaluationResult(
                    isApproved: approved,
                    reason: reason,
                    suggestedRarity: rarity,
                    isTestBypass: false
                )
            }
        } catch {
            return nil
        }

        return nil
    }
}
