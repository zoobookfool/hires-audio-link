# R7 - Roc Toolkit の Windows 対応可否とサンプルレート実質上限 (R2 の未確認2点の裏取り)

調査日: 2026-12-16 (JST想定、取得時刻 UTC 2026-12-15T20:39 時点のGitHub情報)
対象: roc-streaming/roc-toolkit (GitHub)。リポジトリは2026-12-06時点でpushあり、活動中。確認時点の最新タグ付きリリースは v0.4.0 (GitHub Releases一覧で先頭)。

## 結論サマリ

1. **Windows対応: 非対応 (未サポート)。MinGWクロスビルドの移植作業が進行中だが、draft PRの段階で未マージ・CIジョブなし・公式リリースなし。** 確認済み。
2. **サンプルレートの実質上限: 公開ヘッダ/内部コードのどこにも数値上限の実装は見つからない。唯一のチェックは「0でないこと」のみ。実務上の制約はRTPタイムスタンプが32bitであることに由来する巻き戻り間隔の短縮(768kHzで約93分)だが、コードは符号付き差分でラップアラウンドに対応する設計になっており、これ自体は動作停止要因にならない。** 確認済み(「上限なし」という事実の確認であり、「どこかに768kHz対応の実績がある」という意味ではない)。

---

## 1. Windows対応

### 1.1 CI設定 (.github/workflows) — 一次情報

- リポジトリの `.github/workflows/build.yml` を取得し全ジョブ名を確認した。
  - 存在するジョブ: `linux-x86_64`, `linux-arm`, `linux-mips`, `linux-checks`, `android-linux`, `android-macos`, `android-emu`, `macos`
  - **Windowsのジョブは存在しない。** `windows`, `mingw`, `msvc`, `win32` の文字列はワークフローファイル中に一切現れない(grep で0件、唯一ヒットしたのは `rocstreaming/toolchain-mips-openwrt-linux-atheros` のようなLinuxクロスツールチェーンのイメージ名の中の無関係な文字列、および `android-macos` ジョブ名の "macos" 部分)。
  - 出典: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/.github/workflows/build.yml (取得済み、master HEAD)

### 1.2 README / 公式ドキュメントのプラットフォーム表 — 一次情報

- README.md の "Platforms" セクションは独自の説明を持たず、`https://roc-streaming.org/toolkit/docs/portability.html` に委譲している。
- `docs/portability/supported_platforms.html` を確認(WebFetchで内容取得)。
  - **「公式にサポートされるプラットフォーム」として明記されているのは GNU/Linux, macOS, Android の3つのみ。** Windows は本ページのどこにも記載がない(サポート対象外と明記されているわけではなく、「そもそも言及されていない」= 公式サポート対象に含まれていない)。
  - 定期テスト対象のLinuxディストリ一覧、Android API 29/24、macOS 15/14/13 がテスト対象として明記。
- Roadmap (`docs/development/roadmap.html`) には Windows 関連項目が3つ、いずれも未完了(チェックボックス未チェック)として記載:
  - "Audio backends: WASAPI (Windows)" — 未完了
  - "Integrations: Virtual audio device for Windows" — 未完了
  - "Portability: Windows" — 未完了
  - サンプルレート上限についてはロードマップに記載なし(「自動チャンネル/レート変換」は完了済み項目として記載があるが、対応レート範囲の記載はない)。
- 出典: https://roc-streaming.org/toolkit/docs/portability/supported_platforms.html 、https://roc-streaming.org/toolkit/docs/development/roadmap.html 、https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/README.md

### 1.3 Issue/PR調査 — 一次情報(GitHub Issues/PR本文・コメント日付を確認)

GitHub Issue検索 (`repo:roc-streaming/roc-toolkit windows in:title`) で4件ヒット:

| # | タイトル | 状態 | 備考 |
|---|---|---|---|
| #132 | Windows port | **Open** | 2017年作成の親トラッキングIssue。2019年に#292をサブタスクとして作成した後、技術的な進展コメントなし。ラベル変更のみ2024-2025に発生。 |
| #292 | Minimal MinGW build for Windows | **Open** | 2019年作成。**2025年6月〜10月にかけて具体的な作業(SCons対応、target_windowsディレクトリ追加等)が進行**。詳細は下記。 |
| #144 | fcntl alterantive for windows | Closed | 2017年頃の些末な修正。 |
| #143 | Scons-Script Which extension for windows | Closed | 2017年、SConsのPATH検索ヘルパーに関する議論。 |

**#292 (Minimal MinGW build for Windows) の最新状況 (2025-06〜2025-10のコメントを確認、現在もOpen):**
- 2025-06-09: メンテナ gavv が4コミットをpush (MinGW向けSCons対応、Windows defines/libs、ソケットコードを `target_posix` から新設の `target_berkley` へ移動、`target_posix` の一部ファイルのWindows版置き換え、`target_windows` ディレクトリ新設)。
- 2025-06-11: コントリビュータ JMD-tech がdraft PR **#817** "Early fixes for MinGW build" を作成。
- 2025-06-18: `-fpermissive` なしでMinGWビルドが通ることを報告、Linux上でroc-send/roc-receiveのテストは動作確認。
- 2025-07-22: 一旦 "ready for review" にマーク、レビュー待ち。
- 2025-10-04: MinGWクロスコンパイルの警告をすべて解消したと報告。**同日、PRは再度draftに戻された** ("S-work-in-progress" ラベル付与)。
- 残作業として明記されているもの: `target_posix` の残りのファイル(crash handler, die, singleton, thread, semaphore, console, temp file)のWindows版実装、公式SConsパスでのフルビルド、OpenFECのMinGW対応、CIへの組み込み。**CIにMinGWビルドジョブはまだ追加されていない。**
- PR #817自体は **未マージ、draft、レビュー承認なし** (2025-10-04時点が最新の動き。それ以降の更新は本調査では確認できず)。
- 出典: https://github.com/roc-streaming/roc-toolkit/issues/292 、 https://github.com/roc-streaming/roc-toolkit/pull/817 、 https://github.com/roc-streaming/roc-toolkit/issues/132

**注記:** この移植作業は **MinGW (GCC) クロスコンパイルによるビルド可否の検証**が中心で、Windows上でのネイティブオーディオバックエンド(WASAPI等。ロードマップでは別項目として未完了)や、公式リリースバイナリでのWindows提供、CI上での継続的な動作保証はいずれも未達成。「ビルドが通るかもしれない」段階であり、「Windowsで動作する実績」と呼べる段階ではない。

### 1.4 結論(Windows)

- **現時点 (2026-12-16) で roc-toolkit は Windows を公式サポートしていない。** README/ドキュメント/CIのいずれにもWindows対応の記載・ジョブがなく、ロードマップ上も「未完了」項目。
- **コミュニティによるMinGW移植の試みは2025年に実質的に進行したが、2025年10月時点でdraft PRの段階にとどまり、未マージ。** リリース済みバージョン(最新 v0.4.0含む)にWindows対応は含まれていない可能性が高い(少なくとも対応を明記した一次情報はない)。
- 本プロジェクトの実機(Windows + RtAudio/jacktrip.exe Windows版)でRoc Toolkitを使う場合、**公式ビルド済みバイナリやconfigure/sconsの公式手順でWindows向けにビルドできる状態ではない**。自前でdraft PRのパッチを当ててMinGWでクロスビルドする、あるいはWSL経由でLinuxとして動かす、という回避策が必要になり、いずれも「実機検証ゼロの領域」を自ら切り開く作業になる。

---

## 2. サンプルレートの実質上限

### 2.1 公開API (一次情報: ソースコード)

- `src/public_api/include/roc/config.h` の `roc_media_encoding` 構造体:
  ```c
  typedef struct roc_media_encoding {
      unsigned int rate;      // コメント: "Defines number of samples per channel per second (e.g. 44100)."
      roc_format format;
      roc_channel_layout channels;
      unsigned int tracks;    // コメント: "Should be in range [1; 1024]."
  } roc_media_encoding;
  ```
  - `tracks` には明示的な数値範囲 `[1; 1024]` がコメントで指定されているのに対し、**`rate` にはそのような範囲指定がコメントにも型にも存在しない**(単に `unsigned int`)。これは前回調査(R2)の「ドキュメントに明記なし」という所見と一致し、ソース上でも同様であることを再確認した。
  - 出典: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/src/public_api/include/roc/config.h

### 2.2 内部実装 (一次情報: ソースコード)

- `src/internal_modules/roc_audio/sample_spec.h` / `.cpp` (レート・チャンネル仕様を扱う中核クラス `SampleSpec`):
  - `sample_rate_` は `size_t` 型(符号なし、プラットフォーム依存だが通常64bit)。
  - 実装中で発見できたチェックは次の1種類のみ: `roc_panic_if_msg(sample_rate_ == 0, "sample spec: invalid sample rate");` (ゼロでないことのみを検証。上限チェックは発見できず)。
  - 出典: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/src/internal_modules/roc_audio/sample_spec.cpp

- `src/internal_modules/roc_audio/builtin_resampler.cpp` (内蔵リサンプラー):
  - レート比 (`input_sample_rate / output_sample_rate`) を使った計算はあるが、`== 0` のチェック以外にレート自体の上限チェックは見当たらない。
  - ※本プロジェクトの用途(送受で同一レート、リサンプルなし)ではこのパスは経由しない可能性が高いが、念のため確認した。
  - 出典: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/src/internal_modules/roc_audio/builtin_resampler.cpp

### 2.3 実務上の制約になりうる要素(確認できた事実ベースの考察)

- `src/internal_modules/roc_packet/units.h` で RTP的なストリームタイムスタンプ型 `stream_timestamp_t` は `uint32_t`(32bit符号なし)と定義。
  - 768kHzの場合、2^32 サンプルで一巡するまでの時間は 2^32 / 768000 ≈ 5592秒 ≈ **約93分**で巻き戻る計算になる(JackTripの384kHzでの実績 24.8Mbpsのケースより巻き戻り頻度が上がる)。
  - ただし同ファイル内に `stream_timestamp_diff()` / `stream_timestamp_lt()` という**符号付き差分でラップアラウンドを扱う設計のヘルパー関数**が定義されており、32bitタイムスタンプの周回自体は設計上考慮済みで、これ自体が768kHzでの動作を妨げる実装上の上限にはならないと判断できる(確認できたのは「ラップアラウンド対応のコードが存在する」という事実であり、「768kHzで実際に正しく動くことを検証したテストがある」という意味ではない)。
  - 出典: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/src/internal_modules/roc_packet/units.h

### 2.4 結論(サンプルレート上限)

- **公開API・内部コードのいずれにも、サンプルレートの数値的な上限を強制するチェックや定数は見つからなかった。** 実装上許容されるのは「0より大きい `unsigned int`/`size_t`」のみで、768kHzはもちろんそれ以上の値も型としては受理されうる。
- これは「768kHzで動作することが保証されている」という意味ではなく、「上限を定める記述・実装が見当たらない」という消極的な事実確認にとどまる。実際に768kHzで動かした実績・テストは本調査でも一切見つからなかった(GitHub Issue検索・CIにも該当なし)。
- 32bitのストリームタイムスタンプによる巻き戻り間隔の短縮という潜在的な注意点はあるが、ラップアラウンド対応コードが存在するため、これが実装上のハードリミットだとは言えない。

---

## 3. 調査方法メモ

- GitHub API (`api.github.com`) はレート制限 (未認証: 60回/時) に複数回到達したため、リリース一覧やディレクトリ一覧の一部取得はWebFetch経由のHTMLページ読み込みで代替した。これにより一次情報(Issue/PR本文、コメント日時)は確認できたが、API越しの構造化データ(全releaseのpublished_at等)は一部未取得。
- 取得した一次ソースはすべて `raw.githubusercontent.com/roc-streaming/roc-toolkit/master/...` (ソースコード) および `github.com/roc-streaming/roc-toolkit/issues or pull` (Issue/PR本文・コメント)、`roc-streaming.org/toolkit/docs/...` (公式ドキュメント)。

## 4. 参考URL一覧

- CI設定: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/.github/workflows/build.yml
- README: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/README.md
- 対応プラットフォーム: https://roc-streaming.org/toolkit/docs/portability/supported_platforms.html
- ロードマップ: https://roc-streaming.org/toolkit/docs/development/roadmap.html
- Windows port (親Issue): https://github.com/roc-streaming/roc-toolkit/issues/132
- Minimal MinGW build (サブタスクIssue): https://github.com/roc-streaming/roc-toolkit/issues/292
- MinGWビルドPR: https://github.com/roc-streaming/roc-toolkit/pull/817
- 公開API: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/src/public_api/include/roc/config.h
- SampleSpec実装: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/src/internal_modules/roc_audio/sample_spec.cpp
- 内蔵リサンプラー: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/src/internal_modules/roc_audio/builtin_resampler.cpp
- パケットタイムスタンプ型: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/src/internal_modules/roc_packet/units.h
- GitHub Releases一覧: https://api.github.com/repos/roc-streaming/roc-toolkit/releases
