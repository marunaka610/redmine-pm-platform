---
marp: true
theme: default
paginate: true
size: 16:9
header: 'Redmine × AI による PM 管理負荷の削減（PoC 報告）'
style: |
  section {
    font-family: "Noto Sans JP", "Hiragino Sans", "Yu Gothic", sans-serif;
    font-size: 24px;
    padding: 56px 64px;
  }
  h1 { font-size: 40px; color: #1f3a5f; }
  h2 { font-size: 32px; color: #1f3a5f; border-bottom: 3px solid #1f3a5f; padding-bottom: 4px; }
  table { font-size: 19px; }
  th { background: #1f3a5f; color: #fff; }
  pre { font-size: 16px; line-height: 1.35; }
  .todo { color: #c0392b; font-weight: bold; }
  .small { font-size: 18px; }
  .cols { display: grid; grid-template-columns: 1fr 1fr; gap: 32px; }
  section.lead h1 { font-size: 46px; }
  section.lead { justify-content: center; }
  header { font-size: 14px; color: #888; }
  .dg { display: flex; flex-direction: column; align-items: center; gap: 6px; font-size: 20px; }
  .dg .row { display: flex; gap: 20px; align-items: center; justify-content: center; }
  .box { border: 2px solid #1f3a5f; border-radius: 8px; padding: 8px 16px; background: #eef3f9; text-align: center; }
  .box.main { background: #1f3a5f; color: #fff; min-width: 640px; }
  .box.ai { background: #fff7e6; border-color: #d08a00; }
  .box.zone { background: #f6f6f6; border-style: dashed; padding: 12px; }
  .arr { color: #1f3a5f; font-size: 18px; }
  .note { font-size: 16px; color: #555; }
---

<!-- _class: lead -->
<!-- _header: '' -->
<!-- _paginate: false -->

# Redmine × AI による<br>プロジェクト管理負荷の削減

### PoC 報告とパイロット導入のご提案

<br>

YYYY/MM/DD　〇〇部　〇〇

<!--
発表者メモ: 15〜20 分想定。結論（パイロット承認のお願い）を最初と最後で伝える。
-->

---

## 本日のご提案（結論）

1. **PM 情報を Redmine に集約** し、AI（Claude Code / Amazon Quick）から API 経由で扱える状態にする
2. **週報・点検・問い合わせ対応などの管理作業を AI が代行**、人は判断と承認に集中する
3. まずは **1 プロジェクトでパイロット導入**（〇か月）させていただきたい

<br>

| 期待効果 | 月額費用（目安） | お願い事項 |
|---|---|---|
| 管理工数 <span class="todo">〇〇h/月</span> 削減（PoC 計測値から試算） | 約 8,400 円（夜間・土日停止） | パイロットの承認、AWS 環境・予算、協力メンバー |

---

## 現状の課題

<div class="cols">
<div>

### 情報が分散している
- WBS は Excel、チケットは別ツール、計画書は Word
- 同じ情報を何度も転記・二重管理

### 報告資料づくりが重い
- 週報・進捗会議資料を毎回手作業で集計
- 不具合の収束判断も手作業でグラフ化

</div>
<div>

### PM に問い合わせが集中
- 「今どうなっている？」に PM が都度回答
- 抜け漏れ（期日なし・担当者なし等）の点検も目視

### AI を活かしきれていない
- Amazon Quick・Claude Code は使えるが、
  **AI が読み書きできる管理データの置き場がない**

</div>
</div>

---

## 提案の全体像

<div class="dg">
  <div class="box">利用者（PM・メンバー・リーダー）</div>
  <div class="arr">▼ 画面（グリッド編集・WBS ツリー・帳票・グラフ）</div>
  <div class="box main"><b>Redmine（PM 情報の集約先）</b><br><span style="font-size:17px">チケット / WBS / 計画書・完了報告書 / 不具合曲線 / EVM</span></div>
  <div class="arr">▲▼ REST API（すべての機能を API で提供）</div>
  <div class="box">MCP サーバー <span class="note">… AI 向けの安全な窓口（権限・2 段階確認・操作ログ）</span></div>
  <div class="arr">▲▼</div>
  <div class="row">
    <div class="box ai"><b>Claude Code</b>（開発者・PM）<br><span class="note">週報下書き / WBS 生成 / 更新</span></div>
    <div class="box ai"><b>Amazon Quick</b>（リーダー・関係者）<br><span class="note">自然言語で進捗を質問 / 定期点検</span></div>
  </div>
</div>

---

## なぜ今か

- 職場で **Amazon Quick・Claude Code が既に使える**
- AI は「データが API で取れる場所」にあれば、集計・文章化・点検を高精度にこなせる
- MCP（Model Context Protocol）の普及で、**AI とツールの接続が標準化** された
- Redmine は OSS（ライセンス費用なし）、REST API が標準装備、プラグインで拡張可能

<br>

> **管理基盤を API 連携前提で作れば、AI の効果がすぐに出る** — それを PoC で確かめた

---

## PoC の概要

| 項目 | 内容 |
|---|---|
| 期間 | YYYY/MM 〜 YYYY/MM（個人環境・休日に実施） |
| データ | **架空プロジェクトのみ**（社外秘情報は不使用） |
| 環境 | AWS 上の Redmine（ECS on EC2、インターネット非公開） |
| AI | Claude Code（MCP 経由で Redmine を操作） |
| 構築 | すべてコード化（AWS CDK・Docker）→ **職場環境にも再現可能** |
| 費用 | 月 約 450 円（使う時だけ起動）、PoC 総額 <span class="todo">〇〇円（実績）</span> |

---

## デモ① 入力を楽にする

<div class="cols">
<div>

### Excel ライクなチケット編集
- 一覧上でセルを直接編集
- **Excel から範囲コピー＆貼り付け**で一括登録
- 権限・ワークフローは Redmine のルールを厳守

### WBS ツリー
- 親子チケットを WBS 番号付きツリーで表示
- ドラッグ＆ドロップ・インデントで構成変更
- 工数・進捗を親に自動集計

</div>
<div>

<span class="todo">［スクリーンショット: グリッド編集画面］</span>

<br>

<span class="todo">［スクリーンショット: WBS ツリー画面］</span>

</div>
</div>

---

## デモ② AI が管理作業を代行する

| シナリオ | AI への指示（例） | AI が行うこと |
|---|---|---|
| 週報作成 | 「今週の週報を作って」 | 完了・遅延・課題・リスクを集計し下書き → 人が確認 |
| データ点検 | 「抜け漏れをチェックして」 | 期日なし・担当なし・親子の期間矛盾・長期放置を一覧化 |
| 進捗の問い合わせ | 「遅れているタスクと原因は？」 | チケットと履歴を調べて回答 |
| WBS 作成 | 「この要件から WBS を作って」 | WBS 案を生成 → 画面で確認 → 一括登録 |
| 作業記録 | 「今日の作業をチケットに反映」 | 作業内容からチケット更新・工数登録を提案 |

<span class="todo">［デモ動画 or スクリーンショット］</span>

---

## デモ③ 見える化・帳票

<div class="cols">
<div>

### 不具合曲線（信頼度成長曲線）
- 累積検出数・解決数・計画線を自動描画
- ゴンペルツ曲線で **収束予測・残存不具合数** を算出

### 計画書・完了報告書
- 様式画面で作成、体制・マイルストーン・実績値は **自動転記**
- 承認・版管理、PDF / Excel 出力

</div>
<div>

<span class="todo">［スクリーンショット: 不具合曲線］</span>

<br>

<span class="todo">［スクリーンショット: 完了報告書］</span>

</div>
</div>

---

## 効果（PoC 計測結果）

| ユースケース | 従来（手作業） | AI 連携 | 削減率 |
|---|---|---|---|
| U1 週報作成 | <span class="todo">〇〇分</span> | <span class="todo">〇〇分</span> | <span class="todo">〇〇%</span> |
| U2 WBS 作成 | <span class="todo">〇〇分</span> | <span class="todo">〇〇分</span> | <span class="todo">〇〇%</span> |
| U3 データ品質点検 | <span class="todo">〇〇分</span> | <span class="todo">〇〇分</span> | <span class="todo">〇〇%</span> |
| U4 進捗の問い合わせ | <span class="todo">〇〇分</span> | <span class="todo">〇〇分</span> | <span class="todo">〇〇%</span> |
| U7 完了報告書作成 | <span class="todo">〇〇分</span> | <span class="todo">〇〇分</span> | <span class="todo">〇〇%</span> |

<p class="small">計測方法: 架空プロジェクトで同じ作業を手作業と AI 連携で各 3 回実施し平均。AI 出力の修正箇所数・事実誤りの有無も記録。</p>

---

## 安全性 — AI に任せて大丈夫か

| リスク | 対策 |
|---|---|
| AI による誤更新・大量更新 | 書込は **確認（dry-run）→ 実行** の 2 段階、件数上限、**削除は不可** |
| 権限の過剰付与 | 利用者本人の権限で動作。AI 専用ユーザーは閲覧＋限定的な更新のみ |
| 誰が何をしたか分からない | Redmine の更新履歴＋ MCP の操作ログで追跡可能 |
| 承認の形骸化 | 計画書・報告書の **承認は人が画面で実施**（AI からは不可） |
| 外部からの攻撃 | **インターネットに公開しない**（イントラ＋VPN 経由のみ） |
| データの取扱い | 利用する AI サービスのデータ取扱いを情報セキュリティ部門と確認 |

---

## 費用

<div class="cols">
<div>

### PoC（実績）
- 月額 約 450 円（使う時だけ起動）
- 総額 <span class="todo">〇〇円</span>

### 職場導入（目安・月額）
| 構成（EC2＋RDS） | 月額 |
|---|---|
| 常時稼働 | 約 2.2 万円 |
| 夜間・土日停止 | 約 1.5 万円 |
| **夜間・土日停止＋固定費削減** | **約 8,400 円** |

</div>
<div>

### 補足
- Redmine・プラグインはライセンス費用なし
- 稼働は **平日 8:00〜20:00**（時間外は手動起動可）
- 止められない固定費（NAT Gateway）を NAT インスタンス等に置換
- 40 名利用で **約 210 円/人・月**
- Quick・Claude Code の費用は既存契約の範囲

</div>
</div>

---

## 職場導入時の構成案

<div class="dg">
  <div class="row">
    <div class="box zone">社内イントラ<br><div class="box" style="margin-top:6px">ブラウザ</div><div class="box ai" style="margin-top:6px">Claude Code</div></div>
    <div class="arr">── Site-to-Site VPN ──▶</div>
    <div class="box zone">AWS（Private Subnet・インターネット非公開）
      <div class="row" style="margin-top:6px">
        <div class="box">内部 ALB</div><div class="arr">▶</div>
        <div><div class="box">/ → Redmine（ECS on EC2）</div><div class="box" style="margin-top:6px">/mcp → MCP サーバー</div></div>
      </div>
      <div class="note" style="margin-top:6px">RDS for PostgreSQL / S3 バックアップ</div>
    </div>
  </div>
  <div class="row"><div class="box ai">Amazon Quick</div><div class="arr">▶ マネージドなゲートウェイ（AgentCore Gateway 等）経由で段階的に追加</div></div>
</div>

| PoC との違い | PoC | 職場 |
|---|---|---|
| 接続 | 個人 PC から SSM トンネル | イントラから VPN |
| DB | コンテナ＋EBS | RDS（運用負荷削減） |
| 認証 | Redmine ローカル＋2FA | 社内 IdP と SSO（検討） |

---

## 導入ステップ

| ステップ | 期間（目安） | 内容 | 判断ポイント |
|---|---|---|---|
| 0. 準備 | 〇週 | AWS 環境・ネットワーク・セキュリティ確認 | 情報セキュリティ部門の合意 |
| 1. パイロット | 〇か月 | 1 プロジェクトで Redmine＋Claude Code 連携を運用 | 削減時間・定着度・データ品質 |
| 2. 評価 | 〇週 | 効果測定・利用者アンケート・改善 | 横展開の可否 |
| 3. 横展開 | 段階的 | 対象プロジェクト拡大、Amazon Quick 連携の追加 | 費用対効果 |

<br>

> IaC（CDK）で構築済みのため、**環境構築は数日** で可能

---

## リスクと対策

| リスク | 対策 |
|---|---|
| 現場に定着しない | Excel ライク入力・WBS 取込で移行負荷を下げる。パイロットで改善 |
| データが入らず AI が活きない | AI による抜け漏れ点検を定期実行、入力ルールをテンプレート化 |
| 運用が属人化する | すべてコード化（CDK・Docker）、手順書・バックアップ／リストア訓練 |
| AI の誤り | 下書き→人が確認の運用を徹底、書込は 2 段階確認 |
| プラグインのバージョン追従 | API ファースト設計・プラグイン分割で影響範囲を局所化 |

---

## お願い事項

1. **パイロット導入の承認**（対象: 〇〇プロジェクト、期間: 〇か月）
2. **AWS 環境と予算**（月額 約 1 万円程度）
3. **協力メンバー**（PM 〇名、メンバー 〇名）
4. **情報セキュリティ部門との確認の場**（AI 利用・データ取扱い）

<br>

ご清聴ありがとうございました。

---

<!-- _class: lead -->

# 付録

---

## 付録 A: 機能一覧（抜粋）

| 区分 | 機能 | 実現方式 |
|---|---|---|
| 入力 | Excel ライク編集、WBS ツリー、Excel 取込 | カスタムプラグイン |
| AI | MCP サーバー（参照・更新・点検）、Claude Code スキル | カスタム |
| 帳票 | 計画書・完了報告書・週報 | カスタムプラグイン |
| 品質 | 不具合曲線、テスト消化曲線、品質メトリクス | カスタムプラグイン |
| 進捗 | EVM（SPI/CPI）、バーンダウン、要員負荷 | カスタムプラグイン |
| 標準 | 課題・リスク・変更要求・QA 管理、ガント | Redmine 標準＋設定 |

---

## 付録 B: AI に提供するツール（MCP）

| 分類 | ツール | 書込 |
|---|---|---|
| 参照 | チケット検索、プロジェクト状況要約、WBS ツリー、不具合曲線、EVM、帳票 | - |
| 点検 | データ品質チェック（期日・担当・期間矛盾・放置） | - |
| 更新 | チケット一括作成・更新、WBS 一括登録、コメント追記、工数登録、帳票の下書き保存 | ○（2 段階確認） |

<p class="small">削除・承認操作は AI に提供しない。</p>
