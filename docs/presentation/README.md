# presentation

職場リーダー陣向け提案プレゼンの想定（[Marp](https://marp.app/) 形式）。構成の考え方は [08](../08-poc-and-adoption.md#4-プレゼンのストーリー案powerpoint-1520-分) を参照。

- `proposal.md` — スライド本体。赤字の「〇〇」「［スクリーンショット］」は PoC の計測・画面完成後に差し替える
- 図は HTML で描いているため、出力時は `--html` が必要

```bash
# HTML / PDF
npx @marp-team/marp-cli docs/presentation/proposal.md --html -o proposal.html
npx @marp-team/marp-cli docs/presentation/proposal.md --html --pdf -o proposal.pdf
# PowerPoint（各スライドを画像として埋め込む。テキスト編集可能版は --pptx-editable（実験的機能））
npx @marp-team/marp-cli docs/presentation/proposal.md --html --pptx -o proposal.pptx
```

VS Code の拡張機能「Marp for VS Code」でもプレビューできる（設定で HTML を許可）。
