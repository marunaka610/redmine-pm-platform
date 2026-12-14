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

### AI が読み書きできる「仕事の状態管理」— PoC 報告とパイロット導入のご提案

<br>

YYYY/MM/DD　〇〇部　〇〇

<!--
発表者メモ: 15〜20 分想定。結論（パイロット承認のお願い）を最初と最後で伝える。
-->

---

## 本日のご提案（結論）

1. **仕事の状態を、AI が読み書きできる場所に構造化して置く**（手段: Redmine＋MCP、カスタマイズ最小限）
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
  <div class="row">
    <div class="box ai"><b>Claude Code</b>（開発者・PM）<br><span class="note">入力・更新 / 週報下書き / WBS 生成</span></div>
    <div class="box ai"><b>Amazon Quick</b>（リーダー・関係者）<br><span class="note">自然言語で進捗を質問 / 定期点検</span></div>
    <div class="box">利用者（ブラウザ）<br><span class="note">確認・承認</span></div>
  </div>
  <div class="arr">▲▼ 入力・参照の主経路は AI</div>
  <div class="box">MCP サーバー（自作）<br><span class="note">AI 向けの安全な窓口（権限・2 段階確認・操作ログ）＋ PM ロジック（WBS・不具合曲線・EVM・点検・帳票下書き）</span></div>
  <div class="arr">▲▼ 標準 REST API</div>
  <div class="box main"><b>Redmine（仕事の状態の置き場）</b><br><span style="font-size:17px">標準機能＋設定のみ：チケット・親子・バージョン・カスタムフィールド・ワークフロー・Wiki・作業時間・変更履歴</span></div>
</div>

---

## なぜ今か

- 職場で **Amazon Quick・Claude Code が既に使える**
- AI は「データが API で取れる場所」にあれば、集計・文章化・点検を高精度にこなせる
- MCP（Model Context Protocol）の普及で、**AI とツールの接続が標準化** された
- 足りないのはツールではなく、**AI が触れる場所に状態が置かれていないこと**

<br>

> **管理基盤を API 連携前提で作れば、AI の効果がすぐに出る** — それを PoC で確かめた

---

## なぜ Redmine か

| 必要な条件 | Redmine | クラウド型（Jira / Backlog 等） |
|---|---|---|
| 仕事の状態が構造化されている | ◎ 親子・バージョン・カスタムフィールド・作業時間 | ◎ |
| 変更履歴が完全に取れる | ◎ 全項目の履歴を API / DB で取得 | ○〜◎ |
| AI 連携（API / MCP） | ○ REST API 標準、MCP は自作（安全策込み） | ◎ 公式 MCP あり |
| 組織に合わせた自由度 | ◎ 項目・ワークフローを自由に設計 | ○ プラン次第 |
| データを社内に置ける | ◎ 自社 AWS・イントラ限定 | △ SaaS |
| 費用 | ◎ ライセンス 0、月 約 1 万円（人数非依存） | △ ユーザー課金 |
| UI の使いやすさ | △ → **AI を入口にして補う** | ◎ |

<p class="small">※ 既に全社標準のツールがある場合は、同じコンセプトをそのツール＋公式 MCP で実現する選択肢もある（PoC の成果は流用可能）</p>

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

## デモ① 入力は AI 経由で

<div class="cols">
<div>

### 状態を「入れる」手間を減らす
- **Excel の表を渡して一括登録**（列の対応付けは AI が提案 → 確認 → 登録）
- **要件・設計書から WBS を生成**、WBS 番号付きの親子チケットとして登録
- **作業・会議の流れで更新**: 作業内容からチケット更新・工数登録、議事録から ToDo 起票

### Redmine は標準画面のまま
- 一覧・ガント・チケット画面で確認・修正
- カスタマイズは設定のみ → バージョンアップが容易

</div>
<div>

<span class="todo">［スクリーンショット: Claude Code での一括登録（確認→実行）］</span>

<br>

<span class="todo">［スクリーンショット: Redmine 標準画面での WBS 確認］</span>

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
- MCP サーバーが不具合データから累積曲線・計画線を算出
- ゴンペルツ曲線で **収束予測・残存不具合数**、AI がグラフ化して Wiki に添付

### 計画書・完了報告書
- Wiki テンプレートに AI が **実績を集計して下書き**
- 版管理は Wiki 標準、**承認は人**（承認用チケット＋ワークフロー）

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
- 社内の既存経路を使う前提（VPN 新設 +約 5,300 円、公開＋ゼロトラスト +約 1,800 円/月）

</div>
</div>

---

## 職場導入時の構成案

<div class="dg">
  <div class="row">
    <div class="box zone">社内イントラ<br><div class="box" style="margin-top:6px">ブラウザ</div><div class="box ai" style="margin-top:6px">Claude Code</div></div>
    <div class="arr">── 接続方式は要決定 ──▶<br><span class="small">既存経路 / VPN / 公開＋Entra ID</span></div>
    <div class="box zone">AWS（Redmine・DB は Private Subnet）
      <div class="row" style="margin-top:6px">
        <div class="box">ALB</div><div class="arr">▶</div>
        <div><div class="box">/ → Redmine（ECS on EC2）</div><div class="box" style="margin-top:6px">/mcp → MCP サーバー</div></div>
      </div>
      <div class="note" style="margin-top:6px">RDS for PostgreSQL / S3 バックアップ</div>
    </div>
  </div>
  <div class="row"><div class="box ai">Amazon Quick</div><div class="arr">▶ マネージドなゲートウェイ（AgentCore Gateway 等）経由で段階的に追加</div></div>
</div>

| PoC との違い | PoC | 職場 |
|---|---|---|
| 接続 | 個人 PC から SSM トンネル | **要決定**（下記） |
| DB | コンテナ＋EBS | RDS（運用負荷削減） |
| 認証 | Redmine ローカル＋2FA | 社内 AD（LDAP）または Entra ID |

---

## 要決定: ネットワーク接続方式

| 方式 | 追加月額 | 認証 | 長所 | 確認事項 |
|---|---|---|---|---|
| 既存経路（社内 ⇔ AWS）を利用 | **0 円** | 社内 AD（LDAP） | 費用ゼロ・社内標準の形 | 既存経路の有無 |
| Site-to-Site VPN を新設 | 約 5,300 円 | 社内 AD（LDAP） | インターネット非公開 | 社内ルーター設定、夜間も課金 |
| 公開＋ゼロトラスト | 約 1,800 円<br>（WAF・ドメイン） | Entra ID（ALB で認証） | 安い・社外からも利用可・Quick と直結しやすい | 公開の可否、Entra ID アプリ登録、条件付きアクセス（P1） |

<p class="small">パイロット（数名）は方式決定まで PoC と同じ SSM トンネルで開始可能（追加 0 円）。詳細は docs/09 §3.3。</p>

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
| データが入らず AI が活きない | **入力を AI 経由に**（作業・会議の流れで更新）、AI による抜け漏れ点検を定期実行 |
| Redmine の UI が使いにくい | 入力・参照の主経路は AI。標準 UI は確認・承認用。不便が具体化したら画面を追加 |
| 運用が属人化する | 本体は標準機能のみ（プラグインなし）でバージョンアップ容易、すべてコード化（CDK）、手順書・リストア訓練 |
| AI の誤り | 下書き→人が確認の運用を徹底、書込は 2 段階確認・削除不可 |
| 既存ツールとの重複 | 「ツールは手段」。全社標準ツールがあればそれ＋MCP で実現する選択肢も比較して判断 |

---

## 拡張の余地（必要になったら）

パイロットで「標準画面＋AI では不便」と具体化した場合に、画面を追加できるよう設計済み。

| 追加できる画面 | 内容 |
|---|---|
| Excel ライク編集 | 一覧上でセル編集・Excel からの貼り付け |
| WBS ツリー | WBS 番号付きツリー、ドラッグ＆ドロップで構成変更 |
| 帳票画面 | 計画書・完了報告書の様式画面、PDF / Excel 出力 |
| 品質・進捗ダッシュボード | 不具合曲線・EVM・要員負荷の常設画面 |

<p class="small">計算ロジックは MCP サーバー側にあるため、画面を作る場合も同じロジックを使い回せる。</p>

---

## お願い事項

1. **パイロット導入の承認**（対象: 〇〇プロジェクト、期間: 〇か月）
2. **AWS 環境と予算**（月額 約 1 万円程度）
3. **協力メンバー**（PM 〇名、メンバー 〇名）
4. **情報セキュリティ部門・ネットワーク担当との確認の場**（AI 利用・データ取扱い・接続方式）

<br>

ご清聴ありがとうございました。

---

<!-- _class: lead -->

# 付録

---

## 付録 A: 機能一覧（抜粋）

| 区分 | 機能 | 実現方式 |
|---|---|---|
| 入力 | 一括登録（Excel 表）、WBS 生成・採番、作業/議事録からの更新 | AI＋MCP サーバー |
| 帳票 | 計画書・完了報告書・週報 | Wiki テンプレート＋AI 下書き、承認は人 |
| 品質 | 不具合曲線（収束予測）、テスト消化曲線、品質メトリクス | MCP サーバーで算出＋AI が図示 |
| 進捗 | EVM（SPI/CPI）、バーンダウン、要員負荷 | MCP サーバーで算出（変更履歴から再構成） |
| 点検 | 期日なし・担当なし・期間矛盾・長期放置 | MCP サーバー |
| 標準 | 課題・リスク・変更要求・QA 管理、ガント | Redmine 標準＋設定 |

---

## 付録 B: AI に提供するツール（MCP）

| 分類 | ツール | 書込 |
|---|---|---|
| 参照 | チケット検索、プロジェクト状況要約、WBS ツリー、不具合曲線、EVM、帳票 | - |
| 点検 | データ品質チェック（期日・担当・期間矛盾・放置） | - |
| 更新 | チケット一括作成・更新、WBS 一括登録、コメント追記、工数登録、帳票の下書き保存 | ○（2 段階確認） |

<p class="small">削除・承認操作は AI に提供しない。</p>
