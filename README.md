# TipMate: Tip Calculator

チップ計算アプリ。放置された Tip Calculator % Pro（最終更新2022年）の実測された不満3点だけを直した改善版。
仕様書: `~/workspace/research_notes/app-clone-candidates/tipmate-spec.md`
名称・UI・文言はオリジナル（Apple Guideline 4.3 回避）。

## 直した不満（元アプリのUSレビュー実測）

1. **税抜き小計の入力欄がない** → 小計（税抜）・税率・税額を分離。税は「税率から自動計算」と「税額を直接入力（上書き）」の切替式で、実効税率も表示。チップの計算基礎を税抜／税込で選択可能。
2. **割り勘で一人あたりのチップ額が出ない** → 一人あたりチップと一人あたり合計を結果欄に同時表示。
3. **端数の切り上げ／切り下げボタンが効かない** → 端数処理（なし／切り上げ／切り下げ／四捨五入）を合計・一人あたりのどちらにも実際に適用。丸めた差額はチップに吸収され、小計＋税＋チップ＝合計が常に一致する。

- iOS 17+ / iPhone / SwiftUI / サーバ不要・完全ローカル（履歴は UserDefaults に JSON 保存）
- 無料ダウンロード + 買い切り（非消耗型）Proアンロック $9.99（StoreKit 2）。サブスクなし
- 通貨は端末ロケールに従う。主戦場はUS、日本は割り勘計算機として訴求
- 英語/日本語ローカライズ（Localizable.xcstrings、RegisterSafe と同方式）

## プロジェクト構成

```
TipMate/
├── TipMate.xcodeproj/             # Xcode 16形式（フォルダ同期グループ使用）
├── TipMate.storekit               # StoreKitローカルテスト用商品定義（Pro $9.99）
├── TipMate/                       # アプリ本体（同期グループ配下は自動でターゲットに入る）
│   ├── TipMateApp.swift           # @main、StoreManager / HistoryStore を環境に注入
│   ├── ContentView.swift          # 計算画面（請求・チップ・割り勘・結果・履歴保存）
│   ├── TipEngine.swift            # 計算ロジック（税・チップ・端数処理・日本式割り勘）、履歴レコード
│   ├── HistoryStore.swift         # 計算履歴のローカル保存（無料は直近3件に自動トリム）
│   ├── HistoryView.swift          # 履歴一覧（タップで全入力を復元）
│   ├── StoreManager.swift         # StoreKit 2 購入/復元/権利確認、無料/Pro制限（UnlockLimits）
│   ├── PaywallView.swift          # Pro案内・購入画面
│   ├── Localizable.xcstrings      # en/ja 文字列カタログ
│   └── Assets.xcassets            # AppIcon（仮：緑地に%）、AccentColor
└── codemagic.yaml                 # Codemagic ビルドチェック（RegisterSafe と同方式）
```

## 無料 / Pro の線引き（実装済み）

| 項目 | 無料 | Pro（$9.99買い切り） |
|---|---|---|
| 計算・チップ率プリセット（15/18/20/22/25%） | 可 | 可 |
| 税抜／税込の基礎選択・税額の直接入力 | 可 | 可 |
| 割り勘・端数処理（全モード） | 可 | 可 |
| カスタムチップ率をその場で入力 | 可 | 可 |
| カスタムチップ率の保存 | 不可（ペイウォール） | 可 |
| 日本式割り勘（幹事が端数を吸収） | 不可（ペイウォール） | 可 |
| 計算履歴 | 直近3件まで | 無制限 |

## 仕様の解釈メモ

- 「カスタム率の保存」が Pro 項目のため、その場限りのカスタム率入力自体は無料とし、プリセット列への保存を Pro にした。
- 端数処理の単位は通貨の主単位（$1／¥1）。日本式割り勘も同じ単位で切り上げ、幹事が残りを吸収する。
- 計算履歴は自動保存ではなく「履歴に保存」ボタンの明示操作で保存する（入力途中の値が溜まらないように）。
- 税率プリセットは 0／5／8／10%（仕様書に値の指定なし）。

## Macで開いてビルドする手順

1. このフォルダをMacにコピーし、`TipMate.xcodeproj` を Xcode 16 以降で開く。
2. ターゲット TipMate の Signing & Capabilities で自分の開発チームを選択する
   （Bundle ID `com.tipmate.app` は必要に応じて変更）。
3. StoreKitテスト: スキーム編集 > Run > Options > StoreKit Configuration で
   `TipMate.storekit` を選択すると、実課金なしで購入フローを確認できる。
4. iPhone（iOS 17+）シミュレータまたは実機で実行する。

## 未検証事項（重要）

- **この開発環境はLinuxで Xcode / Swift が無いため、コンパイル確認は一切できていません。**
  ファイル構成・pbxprojの参照整合性・JSON妥当性・括弧バランスの静的チェックのみ実施済み。
  初回ビルド（Codemagic）で型エラー等が出る可能性があります。

## 未完成 / 残タスク

- [ ] GitHub リポジトリ作成と push、Codemagic 登録（本人の手順。RegisterSafe と同じ流れ）
- [ ] Codemagic での初回ビルドとエラー修正、実機確認
- [ ] App Store Connect に Pro 商品（`com.tipmate.pro.unlock`、非消耗型、$9.99）を登録
- [ ] AppIcon の正式デザイン（現在は仮の%マーク）
- [ ] アプリ名 TipMate の正式決定（仮名）
- [ ] App Store 用のプライバシーポリシー、スクリーンショット、説明文
