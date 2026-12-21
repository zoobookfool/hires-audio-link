# AOO本家 (git.iem.at/aoo/aoo) の実態調査 — バージョン・ライセンス・Windows対応・ドキュメント

調査日: 2026-12-16。一次情報(git.iem.at上のリポジトリ本体・LICENSE・ソースコード・GitLab API・公式サイト aoo.iem.at)を直接確認。

**前提の訂正(重要)**: タスク指示では「git.iem.at/cm/aoo」とされているが、これは現存しないパスで `https://git.iem.at/cm/aoo` へのアクセスはGitLabのプロジェクトトップページとして解決される(README表示には成功する)ものの、GitLab API上の正式な `path_with_namespace` は **`aoo/aoo`**(名前空間 `aoo` グループ配下のプロジェクト `aoo`、project ID = 772)である。以下はすべて `https://git.iem.at/aoo/aoo` を一次情報源として確認した内容。

---

## 結論(先出し)

| 項目 | 結果 |
|---|---|
| 最新の**タグ付きリリース** | `v2.0-pre4`(2024-10-11公開)。2年以上新しいタグなし |
| 最新の**開発コミット**(developブランチ) | 2026-07-04(「fix get_random_id() for Emscripten」) |
| **現在もメンテされているか** | **されている**。2026-12-09付けでissueが新規オープンされており(プロジェクトメタデータの`last_activity_at`も2026-12-08)、開発者(Christof Ressi)は現在進行形でissue trageを行っている。ただし新しいタグ/リリースは2024年10月で止まっている |
| ライセンス | **Standard Improved BSD License**(3条項BSD風の自由ライセンス、寛容)。essej/aoo sonoブランチと同一のライセンス文言 |
| Windows対応 | **CI上で公式にビルド・配布対象**(MinGW32/64、MSVCのリンクフラグもINSTALL.mdに明記)。ただし現在リポジトリの`.gitlab-ci.yml`相当ファイル(`.git-ci/gitlab-iem.yml`)にwin32/win64ジョブが定義されているのみで、実際に過去2年間そのCIが正常に回っているかは本調査では未確認 |
| ドキュメント充実度 | README・INSTALL.md(287行超)・プロトコル仕様書(`doc/aoo_protocol.md`、1070行)・Doxygen設定一式が揃っており、**essej/aoo sonoブランチより大幅に体系的**。ただし「ライブラリの使い方チュートリアル」のような入門ドキュメントはなく、issueにも「Add trouble shooting section to documentation」という未解決の要望が残っている |

---

## 1. バージョン・リリース履歴

- GitLab API(`/api/v4/projects/772/repository/tags`)で確認したタグ一覧(新しい順抜粋):
  - `v2.0-pre4` — 2024-10-11 (コミット `dc2a5be2`, author: Christof Ressi)
  - `v2.0-pre3` — 2024-01-29
  - `v2.0-pre2` — 2020-06-19
  - それ以前にv1.0系(Wolfgang Jägerによる2010年実装)も存在するが、現行コードベースは2020年にChristof Ressiがゼロから再実装したもの(README「History」セクションで確認)。
- `v2.0-pre4`のリリースノート(GitLab Releases API)には、Windows amd64 (`win64`) / Windows i386 (`win32`) / macOS universal / Linux(amd64, i386, ARM64, ARMhf)向けの**ビルド済みバイナリzipが添付**されている。**Windows向け公式ビルドが実際に配布された実績がある**ことの直接証拠。
- README冒頭に明記: `**WARNING**: AOO is still alpha software, there are breaking changes between pre-releases!`。つまり開発者自身がまだ安定版未満(アルファ)と位置付けている。
- `develop`ブランチ(リリースされていない最新コード)は2024-10-11以降も活発に更新され、直近コミットは2026-07-04(「fix get_random_id() for Emscripten」)。2025年末〜2026年にかけての主な変更: ロックフリーキュー類の改善(`unbounded_mpsc_queue`書き直し、`concurrent_list`改善)、Windows Time Serverチェックの改善(2025-12-07/08)、Opus 1.6.1への追従(2026-03-18)、portaudio更新(2026-03-18)。
- **タグ(リリース)とdevelopブランチの乖離が大きい**: 最新タグは2024-10-11時点のコードで止まっており、その後1年8ヶ月分の改善(developブランチ)はまだ正式リリースされていない。「本家の最新版」を名乗るなら、タグベースでは`v2.0-pre4`、実体としては未リリースの`develop`がより新しい、という二重構造になっている。
- issueトラッカー(GitLab Issues API)では2026-12-09付で新規issue「AooClient::run() blocks forever after a server ping timeout」がオープンされており、2026-12-07付でも複数のissue(ESP-IDFでのコンパイル不可、`addInterfaceAddress()`の不具合、FreeRTOS/SCHED_FIFO下でのatomicデッドロック懸念等)が立てられている。**開発者が現在進行形でissueに反応している(=保守されている)ことの直接証拠**。
- マージリクエスト(Merge Requests API)は2021-05-20更新の1件(クローズ済み)しか見つからず、外部コントリビューターからのPRベースの開発はほとんど行われていない(開発者本人によるコミットが中心)。

## 2. ライセンス全文

リポジトリルートの`LICENSE`ファイル(`https://git.iem.at/aoo/aoo/-/raw/master/LICENSE`)を直接取得して確認。全文は以下の通り(著作権者: Winfried Ritsch, Christof Ressi and others):

> This software is copyrighted by Winfried Ritsch, Christof Ressi and others.
> The following terms (the "Standard Improved BSD License") apply to all files associated with the software unless explicitly disclaimed in individual files:
>
> Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:
> 1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
> 2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.
> 3. The name of the author may not be used to endorse or promote products derived from this software without specific prior written permission.
>
> THIS SOFTWARE IS PROVIDED BY THE AUTHOR "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
>
> ###
>
> The text above constitutes the entire aoo license; however, the aoo developer(s) also make the following non-binding requests:
>
> Any person wishing to distribute modifications to the Software is requested to send the modifications to the original developer so that they can be incorporated into the canonical version. It is also requested that these non-binding requests be included whenever the above license is reproduced.

**評価**: 3条項BSD風の非常に寛容なライセンス。「他用途に使うな」というessej/aoo sonoブランチのREADMEのような制約文言は本家LICENSEには一切無い。最後の「変更を送ってほしい」という一節は**法的拘束力のない(non-binding)お願い**と明記されているため、「薄く乗る/フォークして使う」という選択肢に対する法的な障害はない。

**要注意の矛盾点(未解決)**: 公式サイト `aoo.iem.at` の `/download/` ページおよび `/legal/` ページのフッターには **「© Licence GPLv2+」** という表記がある。これはリポジトリの`LICENSE`ファイル(BSD系)と矛盾するように見えるが、本調査で`/legal/`ページの本文を読んだ限りでは同ページの大半が別プロジェクト(VRR – Virtual Rehearsal Room)のプライバシーポリシーの流用テンプレートであり、サイト自体(Hugoベースの静的サイト、テーマ)の著作権表示である可能性が高い。**AOOコードの実際のライセンスは一次情報であるリポジトリ内`LICENSE`ファイル(BSD系)を優先すべきであり、サイトのフッター表記は未確認・要再検証の注記に留める**(confidence: 有力止まり。サイト運営者に確認するか、`/legal/`ページの原文全体を再読する必要がある)。

## 3. Windows対応状況

- **INSTALL.md**(`https://git.iem.at/aoo/aoo/-/raw/master/INSTALL.md`、287行超)に、Windows向けビルド手順が複数箇所で明記:
  - MSYS2/MinGWでのリンクフラグ: `-lpthread -lws2_32 -lssp`
  - MSVCでのリンクフラグ: `ws2_32.lib`
  - Opus依存ライブラリのMSYS2パッケージ名(32/64bit両方): `mingw32/mingw-w64-i686-opus`、`mingw64/mingw-w64-x86_64-opus`
  - Pure Data用SDKの入手先(Windows/macOS向けURL明記): `http://msp.ucsd.edu/software.html`
  - CMakeオプション`AOO_STATIC_RUNTIME`はLinuxとMinGW向けに`libgcc`/`libstdc++`/(MinGWでは)`libpthread`を静的リンクするオプションとして明記。
- **CI設定ファイル**(`.git-ci/gitlab-iem.yml`、developブランチで直接確認)に、`win32`・`win64`という名前のビルドジョブが明示的に定義されている:
  - イメージ: `registry.git.iem.at/devtools/sardinecake/windows:latest`
  - `IEMCI_CONFIGURATIONS: mingw32` / `mingw64`
  - `STATIC_RUNTIME: 1`
  - PdのWindows向けバイナリ(`pd-${PD_VERSION}-i386.msw.zip` / `pd-${PD_VERSION}.msw.zip`)を取得してビルドする手順も含む。
  - これらのジョブは`package`ステージで最終的にWindows向けzip(`aoo_<version>_win32.zip`等)を生成する`package`ジョブに組み込まれている。
- **リリース実績**: 最新タグ`v2.0-pre4`のGitLabリリースには実際に`aoo_v2.0-pre4_win64_package.zip`と`aoo_v2.0-pre4_win32_package.zip`が添付されており、**Windows向けビルド済みバイナリの配布実績は一次情報(GitLab Releases API)で確認済み**。
- **未確認点**: 現在(developブランチ、2024年10月のタグ以降)のCIパイプラインが実際にwin32/win64ジョブで**成功しているか**(パイプラインのjob実行結果そのもの)は、本調査のAPIアクセス範囲では取得できなかった(GitLab CI pipelinesのjob詳細は認証が必要な可能性があり、本調査では試行せず)。CI定義ファイルの存在とジョブ定義の内容から「Windows対応をCIの対象に含めている」ことは確認できるが、「直近のビルドが実際にグリーンか」までは未確認。

## 4. ドキュメント充実度

一次資料として確認できたドキュメント群:

| ドキュメント | 内容 | 確認状況 |
|---|---|---|
| `README.md` | 概要・機能一覧・History(2009年〜2020年の開発経緯)・ディレクトリ構成・C/C++ライブラリの説明 | 直接確認済み(205行) |
| `INSTALL.md` | CMakeによるビルド手順、OS別依存関係、CMakeオプション一覧(`AOO_BUILD_SERVER`、`AOO_LOCAL_OPUS`、`AOO_STATIC_RUNTIME`等) | 直接確認済み(287行超) |
| `doc/aoo_protocol.md` | AOOネットワークプロトコル(OSCメッセージパターン、引数の型・意味)の詳細仕様書。`/start`、`/data`等のメッセージごとに表形式で引数を記載 | 直接確認済み(**1070行**、本文冒頭を確認) |
| `doxygen/` (`Doxyfile.in`、`CMakeLists.txt`) | Doxygenによる自動APIドキュメント生成設定。`AOO_BUILD_DOCUMENTATION`というCMakeオプションでビルド時に生成可能 | 存在確認済み(内容未読了) |
| 公式サイト `aoo.iem.at` | `/overview/`、`/docs/`、`/faq/`、`/development/`、`/download/`、`/legal/`の各ページを持つHugoベースの静的サイト。リポジトリ内ドキュメントとは別に整理されたポータル | トップページ・`/legal/`・`/download/`のHTTP 200を確認、`/docs/`の中身は本調査では未読了 |
| ヘッダーファイルのDoxygenコメント | `include/*.h`の各APIに`/** \brief ... */`形式のdoxygenコメントが付与されている(`aoo_types.h`、`codec/aoo_pcm.h`で確認) | 直接確認済み |

**essej/aoo(SonoBus用sonoブランチ)との比較**: sonoブランチは単一の`aoo.h`/`aoo_pcm.h`中心の薄いヘッダー構成で、README本文も「SonoBus専用、他用途禁止」という警告が主眼だった。本家`aoo/aoo`は`include/`配下に`aoo_client.h`/`aoo_server.h`/`aoo_sink.h`/`aoo_source.h`/`codec/`サブディレクトリ(`aoo_pcm.h`/`aoo_opus.h`/`aoo_null.h`)という形でAPIが機能別に分割・整理されており、**ライブラリとして外部から使うことを前提にした設計・ドキュメント整備が明確に進んでいる**。また独立したプロトコル仕様書(`aoo_protocol.md`)を持つのは本家のみの強みで、他プロジェクトが独自に再実装・相互運用する際の拠り所になり得る。

**弱み**: 「ライブラリをゼロから組み込むチュートリアル」に相当する一次ドキュメントは見当たらなかった(`examples/`ディレクトリはあるが本調査では中身未読了)。issueトラッカーには2026-05-12付で「Add trouble shooting section to documentation」という未解決の改善要望が残っており、**開発者自身もドキュメントのトラブルシューティング面を手薄と認識している**。

## 5. サンプルレート上限・float32対応(R2の裏取りの再確認・更新)

developブランチの最新API(`include/aoo_types.h`、`include/codec/aoo_pcm.h`)を直接確認:

```c
// aoo_types.h
typedef double AooSampleRate;   // 汎用API(DLLフィルタ等)で使うサンプルレート型。倍精度float、整数上限の制約なし

// aoo_types.h — ワイヤフォーマットのヘッダ構造体
typedef struct AooFormat {
    AooInt32 structSize;
    AooInt32 numChannels;
    AooInt32 sampleRate;   // ワイヤ上のフォーマットヘッダは引き続きint32型の生Hz値
    AooInt32 blockSize;
    AooChar codecName[kAooCodecNameMaxSize];
} AooFormat;

// codec/aoo_pcm.h
AOO_ENUM(AooPcmBitDepth) {
    kAooPcmInt8 = 0, kAooPcmInt16, kAooPcmInt24, kAooPcmFloat32, kAooPcmFloat64, kAooPcmBitDepthSize
};
```

- R2レポートで確認した「essej/aoo sonoブランチの`samplerate`がint32型で固定列挙型の天井がない」という結論は、**本家developブランチでも同じ構造(`AooFormat.sampleRate`はint32)で維持されている**ことを確認。768000は問題なく収まる値。
- さらに、本家では汎用のサンプルレート型`AooSampleRate`が**倍精度float(`double`)に格上げ**されている(sonoブランチ確認当時は未確認だった点の新情報)。これはクロックドリフト補正(dynamic resampling)などサンプルレートを小数で扱う必要がある箇所向けの型であり、ワイヤフォーマット自体の上限とは別の話だが、「本家の方がAPI設計として数値型をより柔軟にしている」傾向の裏付けにはなる。
- PCMビット深度は`kAooPcmFloat32`/`kAooPcmFloat64`が引き続き存在し、R2の「float32/float64をコーデックとしてネイティブ定義」という結論は本家でも変わらず有効。

---

## 6. 採否判断への示唆

- **「既存OSSに薄く乗る/貢献する」という選択肢は法的には問題ない**: ライセンス(Standard Improved BSD)は寛容で、「他用途禁止」はessej/aoo sonoブランチ固有の制約であり、本家には無い。本家をフォーク/vendoring/ライブラリリンクのいずれでも使うことに法的障害はない。
- **ただし「本家は枯れた安定版」という期待は持てない**: 最新タグが2024-10-11の`v2.0-pre4`で止まっており、開発者自身が「アルファ、プレリリース間で破壊的変更あり」と明言している。実際の改善はdevelopブランチ(未リリース)で進んでおり、**今使うなら「タグ付きリリースではなくdevelopブランチの特定コミットを固定して使う」判断が必要**になる可能性が高い。
- **保守は生きている**(2026-12時点でissue対応あり)ため「死んだプロジェクトを掴む」リスクは低いが、**外部コントリビューターからの受け入れ体制(MRのマージ実績)はほぼ無い**(確認できたMRは2021年の1件のみ)。「貢献してマージしてもらう」前提のロードマップは楽観的すぎる可能性があり、「フォークして自前で保守する」前提で見積もる方が安全。
- **Windows対応はCIレベルで公式に組み込まれており**、過去のリリースでWindows向けバイナリの配布実績もあるため、Windows対応自体はリスクが低い候補と言える(他候補のRoc ToolkitのWindows対応が本調査時点で未確認だったのと対照的)。
- **ドキュメントは本家の方が明確に優位**(独立したプロトコル仕様書、整理されたヘッダー構成)。ただし「組み込みチュートリアル」が無い点、issueで指摘されている「トラブルシューティング文書の不足」は、自プロジェクトが本家を部品として使う場合に自前で補う必要がある箇所として見積もっておくべき。

---

## 出典一覧

- プロジェクトメタデータ(API): https://git.iem.at/api/v4/projects/772 (path_with_namespace確認、last_activity_at確認)
- README: https://git.iem.at/aoo/aoo/-/raw/master/README.md , https://git.iem.at/aoo/aoo/-/raw/develop/README.md
- INSTALL.md: https://git.iem.at/aoo/aoo/-/raw/master/INSTALL.md
- LICENSE: https://git.iem.at/aoo/aoo/-/raw/master/LICENSE
- タグ一覧(API): https://git.iem.at/api/v4/projects/772/repository/tags
- リリース一覧(API, バイナリ添付確認): https://git.iem.at/api/v4/projects/772/releases
- ブランチ一覧(API): https://git.iem.at/api/v4/projects/772/repository/branches
- developブランチの最新コミット(API): https://git.iem.at/api/v4/projects/772/repository/commits?ref_name=develop
- issueトラッカー(API, 2026-12時点の最新issue確認): https://git.iem.at/api/v4/projects/772/issues?state=all&order_by=updated_at
- マージリクエスト(API): https://git.iem.at/api/v4/projects/772/merge_requests?state=all
- CI設定: https://git.iem.at/aoo/aoo/-/raw/develop/.git-ci/gitlab-iem.yml
- API/型定義ヘッダー: https://git.iem.at/aoo/aoo/-/raw/develop/include/aoo_types.h , https://git.iem.at/aoo/aoo/-/raw/develop/include/codec/aoo_pcm.h
- プロトコル仕様書: https://git.iem.at/aoo/aoo/-/raw/develop/doc/aoo_protocol.md
- 公式サイト: https://aoo.iem.at/ , https://aoo.iem.at/download/ , https://aoo.iem.at/legal/

参照した既存レポート: `R2-transports.md`(§2 AOO (Audio over OSC) v2 / SonoBusの既存の未確認事項を本レポートで解消)
