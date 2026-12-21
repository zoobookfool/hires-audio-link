# 低遅延・高音質伝送ソフト/ライブラリ調査 — 768kHz/32bit float/データロスなし への到達可能性

調査日: 2026-12-16。一次情報(公式リポジトリのソースコード・ドキュメント・仕様PDF・GitHub Releases)を優先し、裏が取れないものは「未確認」「有力」と明記する。

---

## 0. 結論(先出し)

**「768kHz/32bit float/ビット一致(可逆)」を今日そのまま満たす既存の完成実装は存在しない。** どの対象も、(a) サンプルレートの仕様上/実装上の上限が768kHzに届かない、(b) float32をビット一致で運べない(整数変換やリサンプルが入る)、(c) ロス回復や暗号化が未整備、のいずれかで欠落がある。

**最も近いもの上位3つ:**

1. **JackTrip(現行採用中)** — float32をmemcpyでビット一致伝送できる(確認済み)。384kHzは列挙型に存在せずUNDEF扱いだが両端一致で接続は成立する(自プロジェクトで実証済み)。768kHzはUNDEF判定にすら引っかからない可能性があり未検証。ロス回復なし(ジッタバッファのみ)、UDP音声は暗号化なし。**不足点**: 768kHz実機検証ゼロ、再送/FEC皆無、ライブラリとして部品化はできない(スタンドアロンアプリ)。
2. **AOO v2(ライブラリ) / SonoBus(アプリ)** — AOOライブラリは`AOO_PCM_FLOAT32`/`AOO_PCM_FLOAT64`をコーデックとしてネイティブ定義し、サンプルレートはint32型で仕様上の上限なし(ソース確認済み)。再送(resend)機構も標準装備。**不足点**: SonoBusアプリ自体は48kHz超はPCM限定・192kHzで不具合報告(二次情報)、768kHzでの動作実績なし、AOO単体をライブラリとして組み込む一次ドキュメントが薄い(SonoBus専用フォークは「他用途に使うな」と明記)。
3. **Roc Toolkit** — 公開C APIが`ROC_FORMAT_PCM_FLOAT32`をネイティブ定義(ソース確認済み)し、FEC(Reed-Solomon/LDPC)を標準装備、ライブラリ/CLI両方で部品化しやすい。**不足点**: 最大サンプルレートの仕様上限が未確認(ドキュメントに明記なし)、RTP上の組み込みエンコーディングはL16(16bit)のみでfloat32は独自エンコーディング登録が必要、768kHzでの実績情報がゼロ。

どれも「768kHzそのものでの実証」は無く、**768kHzは現時点でどのソフトにとっても未踏領域**という点で各対象は横並びである。上記3つは「float32をコーデックとしてネイティブに持つ/伝送できる」という一点で他(VBAN, zita-njbridge, NetJack2, FarPlay, AES67系)より一歩近い。

---

## 1. JackTrip

- **最新版**: v3.0.1(2026-08-30公開)。v3.0.0(2026-04-26)、v2.7.2(2026-02-08)。(出典: GitHub Releases API, https://github.com/jacktrip/jacktrip/releases)
- **最大サンプルレート**: 仕様上の列挙型`samplingRateT`は`SR22`〜`SR192`+`UNDEF`(自プロジェクトでv2.2.2/v3.0.0/mainのソース確認済み、`AudioInterface.h`)。384kHzはUNDEF扱いで接続可能なことを自プロジェクトで実WAN実証済み(双方向確立・mismatches=0・BitResolution=32確認)。768kHzは未検証。UNDEFへの丸め判定自体がどこまでの値をUNDEFとして受理するか(int32桁あふれ等)はソース上未確認。
- **float32ビット一致**: `-b 32`はint32変換ではなく、JACK内部の`sample_t`(float32)を`memcpy`でそのまま伝送する「本物のfloat32」(`AudioInterface.cpp`確認済み、自プロジェクトの実WAN実測でワイヤ上`BitResolution=0x20`を確認)。
- **チャンネル数**: 制限は実質JACKのポート数依存、コマンドライン引数で任意設定可能。
- **ロス回復**: 再送・FECなし。ジッタバッファ(`-q`)のみ。`SeqNumber`によるロス検出はあるが回復はしない。
- **クロックドリフト対策**: RtAudioバックエンドに`checkSampleRate()`/`getClosestSampleRate()`(libsamplerate利用時は黙示的リサンプル=ビット一致が崩れる)。JACKバックエンド使用時は明示的なドリフト補正機構は無し(自プロジェクト調査)。
- **暗号化**: TCP認証ハンドシェイク(`-A`)のみTLS。UDP音声ペイロードは平文(`UdpDataProtocol.cpp`に暗号化処理なし、自プロジェクト確認済み)。
- **ライブラリ/部品化**: スタンドアロンのCLIアプリ(`jacktrip`バイナリ)であり、C/C++ライブラリAPIやPython/他言語バインディングは提供されていない。設定ファイル機構も無く(`Settings.cpp`確認済み)、コマンドライン引数のみ。「部品」として組み込むには別プロセスとして起動しプロキシで挟む形(本プロジェクトのStage2方式)になる。
- **ライセンス(重要な訂正)**: `docs/requirements.md`は「AGPL-3.0系と見られるが未確認」としていたが、**本調査でLICENSE.mdおよびソースファイル(`JackTrip.cpp`等)のヘッダーを直接確認した結果、コア部分はMITライセンス、Classic mode GUIのみGPLと明記されている**(出典: https://raw.githubusercontent.com/jacktrip/jacktrip/main/LICENSE.md 、`JackTrip.cpp`のファイル先頭コメント)。CLIのみを使う限りAGPLの懸念は当たらない。これは要件文書の未解決課題(§9)への回答になる。
- **対応OS**: Windows/macOS/Linux。
- **保守状況**: 活発(2026-08に3.0.1リリース、JackTrip Labs社が継続開発)。

## 2. AOO (Audio over OSC) v2 / SonoBus

- **バージョン**: アップストリーム(git.iem.at/cm/aoo)はv2.0-a1(プレリリース表記、出典: essej/sonobusのビルド設定記述の検索結果)。SonoBusが使うのは`essej/aoo`リポジトリの`sono`ブランチ(SonoBus専用フォーク、git-subrepoで本体にベンダリング)。README冒頭に**「DO NOT USE IT FOR ANY OTHER PURPOSE」**と明記されており、他プロジェクトの部品として使う一次的な想定はこのフォークには無い(出典: https://github.com/essej/aoo README抜粋)。一般目的で使うなら上流 git.iem.at/cm/aoo を見るべきだが、本調査では上流の最新リリース日時・タグは未確認(未確認)。
- **PCMコーデックのビット深度(裏取り済み)**: ソースコード(`lib/aoo/aoo_pcm.h`、essej/aoo sono ブランチ)で確認。

  ```c
  typedef enum { AOO_PCM_INT16, AOO_PCM_INT24, AOO_PCM_FLOAT32, AOO_PCM_FLOAT64, AOO_PCM_BITDEPTH_SIZE } aoo_pcm_bitdepth;
  ```
  float32だけでなくfloat64まで列挙型に存在する。PCMコーデックなのでビット一致(無圧縮)。
- **サンプルレート上限(裏取り済み)**: `aoo_format`構造体(`aoo.h`)の`samplerate`フィールドは`int32_t`。固定の列挙型ではなく生のHz値を直接格納するため、JackTripのような列挙型上限(SR192打ち止め)の制約が構造的に存在しない。768000も型としては問題なく収まる(ただし実際にエンコーダ/デコーダがその値をどこまで正しく処理するかは未検証、"未確認")。
- **再送(resend)機構(裏取り済み)**: `aoo.h`に`AOO_RESEND_BUFSIZE`(既定1000ms)、`AOO_RESEND_LIMIT`(既定5回)、`AOO_RESEND_INTERVAL`(既定10ms)、`AOO_SEND_REDUNDANCY`(既定1=冗長送信なし、増やすと冗長送信)が定義されており、**resendもFEC的な冗長送信も両方オプションとして標準装備**。送信側がN ms分のバッファを保持し、受信側(sink)が欠損フレームを明示的に再送要求する方式(ソースの双方向OSCメッセージ)。
- **ライブラリとしての使いやすさ**: essej/aoo READMEに「lib -- C++ library with a C interface, create and manage AoO sources/sinks」と明記、Pure Data外部オブジェクト(`aoo_send~`/`aoo_receive~`)も提供。ロックフリーバッファでオーディオスレッドとネットワークスレッドを分離できる設計。C ABIがあるため他言語からの利用も現実的。
- **ライセンス**: essej/aoo(sonoブランチ)のLICENSEファイルで確認 — "Standard Improved BSD License"(Winfried Ritsch, Christof Ressi他)。寛容なOSSライセンス。
- **SonoBusアプリ自体の制約(二次情報、要検証)**: ユーザー事前メモは「48kHzより上はPCMのみ、192kHzで不具合報告」としていた。本調査でSonoBusユーザーメーリングリストの投稿(2021年)を確認したところ、「Opus使用時は内部的に48kHzへリサンプルされる」「192kHz設定時に内部リサンプリングのバグが疑われる」との記述があり、**事前メモの記述は方向性として裏付けられた**(ただし出典が2021年の一次情報に近いメーリングリスト投稿であり、現行バージョンでの再現性は未確認。confidence: 有力)。対応OS: Windows/Linux(apt/snap)/Mac/スマホ。
- **暗号化**: essej/aoo READMEおよび`aoo.h`に暗号化処理の記述を確認できず(未確認、おそらく無し)。
- **クロックドリフト対策**: README/ヘッダーレベルでは明記箇所を発見できず(未確認)。AOOのsink側バッファでジッタを吸収する設計は確認(ping/resendの仕組みから推測)だが、適応リサンプルの有無は未確認。
- **保守状況**: essej/aoo sonoブランチはSonoBus開発に追従して活発に更新されている(確認済み、コミット履歴は未確認の数値だが存在は確認)。SonoBusアプリ自体の最新版は1.7.2(2023-12-11公開、出典: GitHub Releases API) — **2023年末以降目立った新リリースが無い**点は保守状況として明記すべき事実。

## 3. Roc Toolkit

- **最新版**: v0.4.0(2024-06-14公開)。それ以降の新タグなし(出典: GitHub Releases API、2026-12-16時点で確認)。**2年半リリースが止まっている**。
- **サンプルフォーマット(裏取り済み)**: 公開C API(`roc/config.h`、roc-streaming/roc-toolkit mainブランチ)で確認。

  ```c
  typedef enum roc_format {
      /** PCM floats. Uncompressed samples coded as 32-bit native-endian floats in range [-1; 1]. */
      ROC_FORMAT_PCM_FLOAT32 = 1
  } roc_format;
  ```
  公開APIのフレームレベルでは**float32が唯一かつネイティブの形式**(ビット一致、範囲[-1,1]のネイティブエンディアン32bit float)。
- **最大サンプルレート**: `roc_media_encoding`構造体に`sample_rate`フィールド(型は確認できたが上限記載は見つからず、未確認)。ワイヤ上のプロトコル`ROC_PROTO_RTP`はビルトインエンコーディングとして`ROC_PACKET_ENCODING_AVP_L16_MONO/STEREO`(16bit PCM、RFC 3551由来)のみを持ち、float32を使うには`roc_context_register_encoding()`でカスタムエンコーディングを登録する必要がある(ソース確認済み)。768kHzでの動作実績は検索結果に無し(未確認)。
- **チャンネル数**: `ROC_CHANNEL_LAYOUT_MULTITRACK`で任意トラック数(`tracks`フィールドは1〜1024の範囲、ソース確認済み)。モノ/ステレオの定義もあり。
- **ロス回復(裏取り済み)**: Reed-Solomon(RS8M, m=8)とLDPC-Staircaseの2種のFECをプロトコルレベルでサポート(`roc/config.h`の`ROC_PROTO_RTP_RS8M_SOURCE`/`ROC_PROTO_RTP_LDPC_SOURCE`等、ソース確認済み)。再送(ARQ)は無く、FECのみ。
- **暗号化**: 公式ドキュメントのTOCに暗号化に関する専用ページは見当たらず(未確認、おそらく標準では無し、別途SRTP等の統合が必要な可能性)。
- **ライブラリ/API**: C公開API(`roc/`ヘッダー群)、`roc-send`/`roc-recv`のCLIツール、Go/他言語バインディング(roc-go等)も存在。部品として最も組み込みやすい設計(用途別にモジュール化されたヘッダー)。
- **ライセンス**: Mozilla Public License 2.0(ソースファイルヘッダーで確認済み)。
- **対応OS**: ドキュメントTOCに「Supported platforms」の専用ページがあり、Linux/macOS/Androidが機能一覧ページに明記(確認済み)。Windowsサポートの有無は本調査では未確認(別途確認要)。

## 4. zita-njbridge

- **概要**: Fons Adriaensen作、JACK2台間をネットワーク越しに繋ぐペアツール(`zita-j2n`送信側/`zita-n2j`受信側)。
- **サンプルレート**: 送受で異なるレートを許容し、フィルタ長は両者の低い方のレートから選ばれる(Arch Linuxマンページ確認済み、出典: https://man.archlinux.org/man/extra/zita-njbridge/zita-njbridge.1.en )。具体的な数値上限の記載はマンページに無し(未確認)。
- **ビット深度/フォーマット(裏取り済み)**: 3モード — 16bit整数、24bit整数(既定)、**32bit float(「Jack's internal format」と明記)**。32bit floatモードは無変換でJACKの内部表現をそのまま送るためビット一致の可能性が高い(ただし明示的な「ビット一致を保証する」という文言は無く、適応リサンプルが挟まる受信側では結局レート変換されるため、**クロック差がある限りビット一致は崩れる**、下記参照)。
- **チャンネル数**: 最大64チャンネル(マンページ確認済み)。
- **ロス回復**: 再送・FECなし。順序外到着パケットは破棄。「occasional lost packets will not impact synchronisation」と許容設計だが、ロスしたサンプルの補完は無い(マンページ確認済み)。
- **クロックドリフト対策(裏取り済み)**: 受信側が**適応リサンプルで自分のローカルサンプルレートへ変換する**(「The receiver uses adaptive resampling to convert the audio stream(s) to its local sample rate」、マンページ確認済み)。**この適応リサンプルが常時動作するため、送受のクロックが完全に同期していない限りビット一致は構造的に成立しない**。独立クロックの2台のPC間で使う前提のツールである以上、これは常態である。
- **暗号化**: マンページに記載なし(無し、未確認だが実質無しと判断してよい)。
- **ライセンス**: 本調査では一次確認できず(未確認。GPL系が一般的だが要再確認)。
- **対応OS**: Linux(JACK依存、ALSA/JACKエコシステム前提)。Windows/Mac対応は未確認。
- **保守状況**: パッケージ記録ではv0.4.8などの記載があるが、公式の活発な開発の形跡は薄い(本調査では最新リリース日未確認)。

## 5. VBAN(VB-Audio)

- **仕様書**: 公式PDF(revision 13、2025年9月付、出典: https://vb-audio.com/Voicemeeter/VBANProtocol_Specifications.pdf )。本調査ではPDFバイナリの直接テキスト抽出に失敗し、**サンプルレート表・フォーマットフィールドの一次確認はできなかった(未確認)**。
- **間接情報**: VB-Audio公式サイトの説明文は「based on UDP and made to transport multichannel audio in native PCM format, with all sampling rates supported」(全サンプルレート対応をうたう、出典: https://www.vb-audio.com/Voicemeeter/vban.htm )。コミュニティのリファレンス実装(gist)では、ヘッダーのサンプルレートバイトは生のHz値ではなく`VBAN_SR_LIST`という固定テーブルへのインデックスとして読まれており、**「全サンプルレート対応」という宣伝文句と裏腹に、実装上は離散的な固定テーブルの範囲に限定される可能性が高い**(確度: 有力、テーブルの具体的な最大値は未確認)。
- **float32対応**: 同gistでは`VBAN_BIT_FMTS`というビットフォーマットのルックアップテーブルも使われており、float32のコードが存在するかは未確認。ユーザー事前メモは「VBANは無圧縮だが実質LAN向け」としており、本調査ではこれを覆す新情報は得られなかった(確度: 未確認、メモの記述を否定も肯定もできていない)。
- **総評**: 公式仕様書PDFの直接確認ができなかったため、本項目は**確証度が低い**。再調査が必要な場合はPDFをテキスト抽出するか、quiniouben/vban(GitHub参照実装、本調査では該当パスのファイル取得に失敗)のヘッダーファイルを直接読む必要がある。

## 6. FarPlay

- **サンプルレート/ビット深度(裏取り済み)**: 公式サイトに「uncompressed, full-duplex 48kHz/16bit PCM audio」と明記(出典: https://farplay.io )。**48kHz/16bit固定で、ユーザー事前メモの記載と一致**。768kHzはおろか、ハイレゾ全般が対象外。
- **ロス回復**: レイテンシスライダーで遅延とグリッチのトレードオフを調整する機構はあるが、FEC/再送の明記なし(未確認)。
- **暗号化**: 公式ページに記載なし(未確認)。
- **対応OS**: Mac/Windows/Linux。無料版は機能制限あり、Standard/Standard+のサブスクリプションティアが存在(価格は別ページ、未確認)。
- **結論**: 768kHz/32bit floatの要求には構造的に全く届かない。対象から除外してよい水準。

## 7. Audiomovers LISTENTO(商用の比較基準)

- **現行仕様(裏取り、確度「有力」)**: Audiomovers公式サイトの現行マーケティング文言は「32-bit PCM / 384kHz」のストリーミングを謳っている。業界誌(Sound On Sound等)も「アップデートで最大384kHzに対応(従来は192kHz)」と報じている。
- **旧マニュアルとの矛盾**: 2023年付のLISTENTO Application User Manual V3.99は非圧縮フォーマット表の上限を「PCM 32BIT 192kHz STEREO」としており、384kHzの記載が無い。これは**2023年マニュアルが2025年以降のアップデート前の情報であるため**と考えられ、現行の384kHz対応は公式サイト記載と業界誌報道の双方で裏付けられるが、**公式の最新スペックシートPDFそのものは本調査では直接確認できなかった**(確度: 有力、未確認ではないが最上位の一次資料未読了)。
- **OS**: Windows/Macのみ(Linux非対応、ユーザー事前メモの記述を覆す情報は得られず)。
- **ライセンス/価格**: 商用、年額課金制($99/年〜、ユーザー事前メモの記載を覆す新情報なし)。
- **総評**: 384kHzが上限であり、768kHzには届かない。商用の比較基準として「現状の業界最高水準が384kHzである」ことの裏付けとして使える。

## 8. 業務規格: Dante / AES67 / RAVENNA / SMPTE ST 2110-30

4つとも放送・ライブサウンド業界の規格であり、**最大196kHz級で頭打ち**という共通の天井がある。

| 規格 | 最大サンプルレート(裏取り済み) | ビット深度 | 出典確度 |
|---|---|---|---|
| AES67 (AES67-2018/2023) | 48kHz既定、44.1kHz/96kHzがオプション(L16/L24 RTPペイロード前提) | 16bit(L16)/24bit(L24)のみ、整数PCM固定。バイト境界の都合で16/24bit以外は規格上扱えないとの解説あり | 有力(Wikipedia等の二次情報中心、一次PDF未読了) |
| SMPTE ST 2110-30 | 48kHz必須対応、96kHzも規定(Conformance Level次第でチャンネル数が変動: 48kHzで64ch、96kHzで32ch等) | AES67同様16/24bit PCM | 有力 |
| RAVENNA | PCM系で192kHzが上限(ALC NetworX資料)。DSD/DXDモードのみ384kHz表記がWikipediaにあるが通常運用のPCM経路ではない | 24bit (PCM)。DSD/DXDは別経路 | 有力(WikipediaとベンダーPDFスニペット、PDF本文未読了) |
| Dante | プロトコル上は192kHzまで(Audinate公式データシート、16/24/32bit)。ただしAES67モードでは48kHz固定に制限される | 16/24/32bit | 有力(ベンダー公式データシートのスニペット、PDF本文未読了) |

**共通の結論**: いずれも**192kHz級が実質的な天井**であり、768kHzは仕様上届かない。RAVENNAのDSD/DXD 384kHzは别フォーマット(PCM float32ではない)なので本プロジェクトの目的(float32 PCM)には直接使えない。暗号化はいずれもAES67/ST2110系には標準装備されておらず、別途ネットワーク層(VPN/VLAN分離)で対応するのが業界慣行(本調査では個別の一次文書確認までは至らず、未確認)。

## 9. NDI(音声)

- **サンプルレート**: 公式ドキュメントに「any sample rate」対応と明記、ライブ制作の標準は48kHz(出典: https://docs.ndi.video/all/using-ndi/ndi-for-audio/technical-facts-about-ndi-for-audio )。768kHzが通るかは未検証だが、仕様上の固定上限は見当たらない。
- **フォーマット**: NDIの内部音声処理は**32-bit floatネイティブ**(公式ドキュメントで確認済み)。送信側が他フォーマットで渡しても内部でfloatに変換される。この変換により、**入力が元からfloat32でない限りビット一致は保証されない**(16bit PCM等を入れた場合は変換が入る)。レベル管理に20dBのオフセットがある既知の癖も報告あり(cyndilib ドキュメント、二次情報)。
- **チャンネル数**: PCMコーデックでは上限記載なし、AAC使用時は2ch、Opus使用時は255chまでという制限(コーデック依存)。
- **ロス回復/暗号化**: NDIはTCP/UDPベースで独自のプロプライエタリプロトコルであり、本調査では一次ドキュメントでのFEC/暗号化の明記は確認できなかった(未確認)。
- **ライセンス**: NDI SDKは無償配布だが、**ソース非公開のプロプライエタリ**(オープンソースではない)。「OSSの部品」という本プロジェクトの目的には原則適合しない。
- **結論**: float32ネイティブ・サンプルレート制限なしという点ではAOO/Rocと並ぶ候補になり得るが、**OSSではない**ため対象から除外するのが妥当。

## 10. GStreamer / FFmpeg による生PCMのRTP/SRT伝送

- **GStreamer rtpL16pay/rtpL24pay(裏取り済み)**: RFC 3551(L16)/RFC 3190(L24)準拠のRTPペイロード化エレメント。**どちらも整数PCMのみを対象とし、float32用の標準ペイロード型(rtpLfloatpay等)は存在しない**(ソース確認済み、`gstrtpL24pay.c`等にfloat対応の記載なし)。サンプルレートの明示的な上限はコード上見当たらず、MTUによるパケットサイズ制約のみ(ソース確認済み)。
- **float32を運ぶ場合の回避策**: GStreamerでraw float32 PCMを運ぶには、標準RTPペイロード化を使わず「生キャップス(`audio/x-raw, format=F32LE`)をそのままUDP送信し、両端で同一キャップスを決め打ちする」か、GDP(GStreamer Data Protocol)/Matroska等の自己記述コンテナで包む必要がある(自己記述ヘッダーを使えば任意フォーマットをビット一致で運べるが、標準規格ではなく独自運用になる。本調査では一次ドキュメントでの確証は得られず、GStreamer公式ドキュメントの一般知識からの推測であり確度「有力」止まり)。
- **FFmpeg(裏取り部分あり)**: `rtpenc.c`のPCMコーデック対応リストに`pcm_s16be`/`pcm_s16le`/`pcm_s24be`等は確認できたが、本調査で取得できた抜粋には`pcm_f32le`の記載を確認できなかった(未確認。FFmpeg RTP出力は標準では整数PCM中心である可能性が高い)。SDPでダイナミックペイロードタイプを明示すれば任意コーデックを運べる余地はあるが、float32 RTPの標準化された運用は一次資料で確認できていない。
- **SRT(裏取り済み)**: トランスポート層であり、ペイロードの中身(float32かどうか)には関与しない。**AES-128/192/256暗号化を標準装備**(公式ドキュメント確認済み、AES-CTRモード)。既定レイテンシ120ms、設定可能範囲120〜8000ms(公式ドキュメント確認済み)。最大ビットレートは`maxbw`パラメータで設定可能、プロトコル自体に固定上限は無い(未確認、プロトコル仕様書の精読は未了)。
- **結論**: GStreamer/FFmpegは「部品」としての柔軟性は高いが、**float32 PCMをRTPで運ぶ標準化されたペイロード形式が存在しない**ため、768kHz/32bit floatを標準プロトコルの範囲内でビット一致のまま運ぶには自己記述コンテナ(GDP/Matroska)かカスタムペイロードが必須になる。SRTと組み合わせれば暗号化とFEC風の再送制御(ARQベース)は得られるが、768kHzでの実績は検索範囲内で見つからなかった(未確認)。

---

## 11. ユーザー事前メモ(audio-software.md)の検証結果

| 記述 | 検証結果 |
|---|---|
| SonoBus: 48kHzより上はPCMのみ、192kHzで不具合報告 | **裏付けられた**(2021年のSonoBusユーザーメーリングリストの投稿内容と整合。確度: 有力) |
| JackTrip: レートは指定可(上限の記載なし) | **一部補強**。自プロジェクトの既存調査(requirements.md)で列挙型`SR192`打ち止め・384kHzはUNDEF扱いという詳細が既に判明しており、本メモの「上限の記載なし」は実装レベルではより複雑な実情(UNDEFの抜け道)がある |
| FarPlay: 無圧縮、48kHz | **裏付けられた**(公式サイト「48kHz/16bit PCM」と明記、本調査で確認) |
| Audiomovers LISTENTO: 2025年の更新で384kHzまで | **裏付けられた**(公式サイト現行表記+業界誌報道。確度: 有力) |
| VBANは無圧縮だが実質LAN向け | **覆す情報は得られず**(本調査ではVBANの仕様書PDF直接確認に失敗したため、肯定も否定もできない。未確認のまま) |
| Icecast+FLAC: FLACは32bit整数・約1MHzまで(floatは不可) | 本調査の対象外だが、自プロジェクトの既存文書(requirements.md §4.1)がRFC 9639を根拠に同じ結論(FLAC整数のみ)を既に確認済みであり、整合している |

---

## 12. 768kHz/32bit float/データロスなしへの示唆(自由記述)

- **float32をビット一致で運べる設計を持つのはJackTrip・AOO・Roc Toolkit・zita-njbridge(ただし適応リサンプル時を除く)・NDIの5つ**。このうちOSSでライブラリ化・部品化しやすいのは**AOOとRoc Toolkit**。
- **サンプルレートの仕様上の天井が768kHzを明確に超えて設計されている**のは実質**AOO(int32フィールド、固定列挙型なし)のみ**。JackTripは列挙型の抜け道(UNDEF)頼み、Rocは未確認、業務規格勢は192kHz前後で天井。
- 768kHzに到達するには、**どのソフトを選んでも「実機検証ゼロの領域」に自ら踏み込む**ことになる。本プロジェクトがこれまでJackTripで384kHzを実証してきたのと同じ道筋(列挙型/フィールドの型が受理するかをまず机上確認し、次に実機で帯域・XRUNを検証する)を、AOOまたはRocに対しても踏む必要がある。
- ロス回復(再送・FEC)を最初から持つのはAOO(resend)とRoc(FEC)のみ。JackTripは現状ゼロ(自プロジェクトのゲートウェイもFEC/再送は未実装、§8参照)。768kHzのような超高帯域(ステレオで片方向約49Mbps、32bit float想定)ではパケロス時の音切れがより目立ちやすくなるため、ロス回復の有無は段階的引き上げの判断材料になり得る。

---

## 13. 未確認・要再調査事項(一覧)

- VBAN公式仕様書PDFのサンプルレート表・ビットフォーマット表の実テキスト(本調査はPDFバイナリの直接抽出に失敗)
- Roc Toolkitの最大サンプルレートの仕様上限(ドキュメント上どこにも明記箇所を発見できず)
- Roc ToolkitのWindows対応有無
- zita-njbridgeのライセンス、最新リリース日
- AOO上流(git.iem.at/cm/aoo、essej/aoo sonoブランチではない本家)の最新バージョン・リリース日
- FFmpeg rtpenc.cが`pcm_f32le`を正式サポートするか(取得できた抜粋に記載なし)
- AES67/SMPTE ST 2110-30/RAVENNA/Danteの一次PDF仕様書本文(本調査は二次情報・ベンダー資料のスニペットに依拠)
- NDIのFEC/暗号化の有無(一次ドキュメント未確認)

---

## 出典一覧(主要なもの)

- JackTrip GitHub Releases: https://github.com/jacktrip/jacktrip/releases (API: https://api.github.com/repos/jacktrip/jacktrip/releases)
- JackTrip LICENSE: https://raw.githubusercontent.com/jacktrip/jacktrip/main/LICENSE.md
- JackTrip ソース(ライセンスヘッダー確認): https://raw.githubusercontent.com/jacktrip/jacktrip/main/src/JackTrip.cpp
- AOO (essej/sonoブランチ) README/ヘッダー: https://github.com/essej/aoo , https://raw.githubusercontent.com/essej/aoo/sono/lib/aoo/aoo_pcm.h , https://raw.githubusercontent.com/essej/aoo/sono/lib/aoo/aoo.h
- SonoBus Releases: https://api.github.com/repos/essej/sonobus/releases/latest
- Roc Toolkit Releases: https://api.github.com/repos/roc-streaming/roc-toolkit/releases
- Roc Toolkit 公開API: https://raw.githubusercontent.com/roc-streaming/roc-toolkit/master/src/public_api/include/roc/config.h
- Roc Toolkit features: https://roc-streaming.org/toolkit/docs/about_project/features.html
- zita-njbridge マンページ: https://man.archlinux.org/man/extra/zita-njbridge/zita-njbridge.1.en
- VBAN 公式仕様書: https://vb-audio.com/Voicemeeter/VBANProtocol_Specifications.pdf , https://www.vb-audio.com/Voicemeeter/vban.htm
- FarPlay 公式サイト: https://farplay.io
- Audiomovers / LISTENTO: 公式サイトおよびSound On Sound等の報道(検索結果経由、URL個別未確定)
- AES67 / SMPTE ST 2110-30 / RAVENNA / Dante: Wikipedia、ALC NetworX・Audinate公式資料(検索結果スニペット経由)
- NDI Audio: https://docs.ndi.video/all/using-ndi/ndi-for-audio/technical-facts-about-ndi-for-audio
- GStreamer RTP L16/L24: https://gstreamer.freedesktop.org/documentation/rtp/rtpL24pay.html , https://gstreamer.freedesktop.org/documentation/rtp/rtpL16pay.html
- SRT 暗号化: https://sources.debian.org/src/srt/1.5.4-3/docs/features/encryption.md

本リポジトリの既存一次資料(参照): `docs/requirements.md`、`docs/stage2-compression-gateway.md`
ユーザー事前メモ: `audio-software.md`
