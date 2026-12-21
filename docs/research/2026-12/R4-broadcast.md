# R4: 1対多配信で 768kHz/32bit float を可逆のまま届ける手段、および再生側の上限

調査日: 2026-12-16。各項目に一次情報(公式仕様・ソースコード・RFC)を優先して引用し、二次情報のみの場合は「有力」、裏が取れない場合は「未確認」と明記する。

---

## 要約(先に結論)

- **FLAC は 768kHz を正式には表現できない。** RFC 9639(FLAC, 2024年12月)の仕様上、フレームヘッダでエンコードできるサンプルレートの上限は **655,350 Hz** であり(16bit値×10のエンコード方式が上限)、768,000 Hz はこれを超える。STREAMINFO メタデータブロックには 1〜1,048,575 Hz まで格納できるが、フレームヘッダが STREAMINFO 参照(0b0000)になり、これは「ストリーマブルサブセット」の条件(セクション7)に反する。つまり **768kHz FLAC は非ストリーマブル** になり、Icecast 配信やマルチキャストのような「途中から合流する」配信方式とは原理的に相性が悪い。
- **FLAC は float 非対応。** RFC 9639 は「all numbers used in a FLAC bitstream are integers; there are no floating-point representations」と明記しており、32bit float PCM をそのまま FLAC にすることはできない(32bit 整数への変換が必要、かつその場合でも可逆性は保てるが「float のビット列そのまま」の可逆圧縮ではなくなる)。
- **Matroska(MKV/WebM系コンテナ)は 768kHz/32bit float をそのまま、かつ HTTP 上のライブ配信として正式にサポートしている。** RFC 9559(Matroska, 2024年12月)のコーデック `A_PCM/FLOAT/IEEE` はビット深度32bitの IEEE754 float をリトルエンディアンでそのまま格納する仕様であり、`SamplingFrequency` 要素は EBML の float 型で範囲は「> 0」のみ(上限の規定なし)。さらにセクション23.2 "Livestreaming" で HTTP/QUIC 上での生配信が正式に規定されている(Segment サイズを「不明(all bits = 1)」にする等)。**可逆かつビット一致の768kHz/32bit float を1対多で配る容器として、現状もっとも適合する一次仕様はMatroskaのAC_PCM/FLOAT/IEEEである。**
- **再生側(ブラウザ)では Chrome と Firefox の AudioContext が 768,000 Hz まで対応しているのに対し、Safari(WebKit)は 384,000 Hz が上限。** いずれも現行ソースで直接確認した(下記参照)。768kHz という目標値は、ブラウザ経由では事実上 Safari 非対応を意味する。
- **ブラウザ出力はいずれにせよ「ビット完全」ではない。** Web Audio/HTML の音声出力は OS の共有ミキサーを経由するのが通常であり、共有ミキサー段でのリサンプリングやミキシングが入る。ビット完全(bit-perfect)を狙うならブラウザではなく、WASAPI 排他モード等に対応したネイティブプレイヤー(mpv/foobar2000/VLC等)が必要。
- **OBS・YouTube・Twitch・Discord は、いずれも音声面では 48kHz 前後・AAC/Opus 圧縮が上限であり、768kHz可逆の入り口にはならない。** Discord は Opus 固定で48kHz、Opus(RFC 6716系)自体の上限が48kHz。したがって「高音質だけ別経路」は既存の配信ツールでは必須の構成になる。

---

## 1. 可逆のまま多数の聴取者へ配る手段

### 1.1 コンテナ別の整理

| コンテナ/手段 | 768kHz/32bit float を無改造で表現できるか | ライブ配信(非シーク)としての規定 | 備考 |
|---|---|---|---|
| WAV | 可(32bit float は WAVE_FORMAT_EXTENSIBLE で規定済み、サンプルレートは32bit整数フィールド) | 規定なし(ファイル形式。4GB上限、連続ストリームには本来不向き) | ユーザーメモ通り、768kHz/32bit float ステレオで4GB=約11.6分 |
| RF64 / W64 (BW64) | 可 | ファイル形式だが疑似ストリーミングで使われる例あり | 4GB制限を超える長時間向け。EBU TECH 3306 (RF64) |
| **Matroska (MKV)** | **可。`A_PCM/FLOAT/IEEE` が IEEE754 float をそのまま格納。`SamplingFrequency` は上限規定のない float 型** | **RFC 9559 §23.2 で HTTP/QUIC 上のライブ配信を正式規定** | 一次仕様で768kHzを明示的にサポートする数少ない容器 |
| NUT | 可(軽量な汎用コンテナ、サンプルレートフィールドに事実上の上限なし) | FFmpeg独自仕様に BROADCAST variant あり(送信側ウォールクロックつき) | 公式仕様が svn (`svn://svn.mplayerhq.hu/nut`) にあり取得できず未検証、実装は主にFFmpeg/libavがほぼ唯一 |
| Ogg (FLAC/Opus/Vorbis) | FLACを積む場合は655,350Hz上限の制約を継承(§1.2参照)。Opusは48kHz上限。Vorbisは192kHz程度が実用上限 | Icecastが正式対応 | コンテナとしてのOggに上限はないが、載せるコーデック側の制約が支配的 |
| WavPack | 可能性が高い(有力)。`sample_rate` フィールドは32bit整数で、表の15種の標準レート以外は `ID_SAMPLE_RATE` 拡張メタデータに任意値を格納できる構造。公式のWavPack5フォーマット仕様PDFの該当箇所は未確認のため「有力」 | 公式のライブ配信規定は見当たらず | stage2-compression-gateway.md の実測(JackTrip用途)でも384kHz/32bit floatを圧縮できている実績あり |
| FLAC | **不可(655,350Hzが絶対上限、かつfloat非対応)** | RFC 9639 §7 がストリーマブルサブセットを規定 | 詳細は §1.2 |

### 1.2 FLAC の制約(課題4と統合して回答)

一次情報: RFC 9639 (FLAC, IETF cellar WG, 2024年12月, Proposed Standard)。

- **float 不可**: 「All numbers used in a FLAC bitstream are integers; there are no floating-point representations.」(§5)。32bit float を扱うには 32bit 整数表現への変換が必要で、音の情報自体は可逆に保てても「float のビットパターンをそのまま運ぶ」ことはできない。
- **ビット深度**: 4〜32 bit(整数)。32bit 整数は対応。
- **サンプルレートの表現**:
  - STREAMINFO メタデータブロック: 1〜1,048,575 Hz を格納可能(20bitフィールド)。
  - フレームヘッダのサンプルレートビット(4bit, §9.1.2, Table 15): 0b0000=STREAMINFO参照、0b0001〜0b1011=固定テーブル(88.2k/176.4k/192k/8k/16k/22.05k/24k/32k/44.1k/48k/96kHzのみ)、**0b1100=8bit値のkHz単位(最大255kHz)、0b1101=16bit値のHz単位(最大65,535Hz)、0b1110=16bit値のHz÷10(最大655,350Hz)**。0b1111は禁止。
  - つまりフレームヘッダ単体でエンコードできる最大のサンプルレートは **655,350 Hz**。768,000 Hz はこれを超えるため、**STREAMINFO参照(0b0000)に頼るしかない**。
- **ストリーマブルサブセット(§7)**: 「サンプルレートビットは 0b0001〜0b1110でなければならない(0b0000=STREAMINFO参照であってはならない)」と明記。したがって **768kHz FLAC はストリーマブルサブセットに入れない**。非サブセットのFLACは、シーク不能な途中合流(Icecastのリスナーが途中から繋ぐ、マルチキャストで受信側がSTREAMINFOを取りこぼす等)に弱く、実際RFC9639 Appendix C.8 でも「マルチキャストを許すためにフレームヘッダへ情報を複製している」という設計意図が述べられており、0b0000でSTREAMINFO依存にするとこの利点が失われる。
- 結論: **768,000 Hz という目標値は FLAC の仕様限界(655,350Hz)を超えている。** FLAC を使う限り、可逆のまま届けられる上限はおよそ 655.35kHz(実務的には176.4k/192k/384kHzなど固定テーブル値や655,350Hz以下の値)であり、768kHzそのものをFLACの"ストリーマブル"な形で配ることは仕様上不可能。

### 1.3 Icecast

一次情報: icecast.org 公式FAQ(2026-12-16時点, WebFetch取得)。

- 公式にサポートされるフォーマット: **Ogg (Vorbis, Theora)、Opus、FLAC、WebM (VP8/VP9)**。それ以外(MP4/M4A/AAC/MP3等)は「動作することはあるが保証外」との記載。
- したがって **Icecastは「任意のコンテントタイプを無条件で通す」わけではない**。ソースクライアントが送るContent-Typeを基本的にそのままリスナーへ中継する仕組みではあるものの、公式に動作保証されるのは上記4系統のみ。
- FLACをIcecastで配る場合、前述655,350Hz制約を継承するため、768kHzはそのままでは不可。Ogg FLACとしてもFLACフレーム構造自体は変わらないため同じ制約を受ける。
- WavPackやMatroska、生PCM(WAV様の連続ストリーム)をIcecastの「公式サポート外」のコンテントタイプとして無理に通す構成は、クライアント側(VLC/mpv等メディアフレームワークが太いプレイヤー)が独自にストリームを解釈できれば動作しうるが、Icecast自体の保証対象外であり、再生側の実装依存になる。

### 1.4 SRT の1対多

一次/準一次: Haivision/各社ベンダー資料(SRTプロトコル自体の公式ドラフト `draft-sharabayko-srt` はIETF Internet-Draftで未確定)。

- SRTは本来 **Caller/Listener の1対1接続**が基本単位。1対多配信は以下のいずれかで実現する:
  - **Listenerモードでサーバーを立て、複数のCallerクライアントを受け付ける**(Nimble Streamer、Wowza、Larix等が対応。リファレンス実装の `srt-live-transmit` は最初の1接続までしか受けない制限がある=一次ツールとしては1対多非対応、サーバー製品側で拡張されている)。
  - 複数のCaller出力を送出元から個別に張る(1対Nの疑似配信、接続数分のアップリンク帯域が必要)。
- SRTはトランスポート層(誤り訂正付きUDP)であり、音声コーデックやビット深度・サンプルレートには関与しない。768kHz/32bit floatの生PCMやFLAC/WavPackをペイロードに載せる設計は可能だが、ペイロードフォーマットの規定はSRT自体にはなく、アプリケーション側(例: MPEG-TS、あるいは独自ラッパー)で定義する必要がある。
- 結論: 1対多配信のトランスポートとしては「技術的に可能(サーバー実装依存)」であり、768kHz可逆の実現可否はSRT自体の制約ではなく、その上に乗せるコンテナ/コーデック側の制約(§1.1〜1.2)に支配される。

### 1.5 HLS / DASH と可逆音声(fMP4のFLAC/ALAC)

- **HLS**: Appleは2020年のWWDCセッション(WWDC20 #10158)で「FLACとApple LosslessがHLSに新規対応した」と明言(すでにファイル再生では対応済みだった)。コンテナはfMP4で、`fLaC` という ISOBMFF サンプルエントリ(FLAC-in-ISOBMFF仕様、`FLACSpecificBox`を1個持つ)を使う。ただしこの**fMP4中のFLACも結局RFC 9639のFLACフレーム構造そのもの**であり、655,350Hzの制約をそのまま引き継ぐ。したがって **HLSで768kHz可逆というのは、コンテナ側ではなくFLAC自体の制約で不可能**。
- Appleの公式オーサリング仕様(HLS Authoring Specification for Apple devices)では可逆音声は高ビットレートになるためAACフォールバックとの併用が推奨されている、という記載がある(セッション内/文書の記述、詳細な原文は今回未取得のため「有力」)。
- **DASH**: DASH-IF IOP Part 8(音声運用ガイドライン、現行v5.1.0, 2024-03)はHE-AAC/MPEG-H 3D Audio/xHE-AAC(USAC)を主な対象としており、**FLACを標準プロファイルとして明記した記述は見当たらなかった**(未確認)。MP4コンテナ自体はFLACを格納できる(ISOBMFF仕様としては存在)ため、プレイヤー側(Shaka Player, ExoPlayer等)の実装依存でFLAC-in-fMP4 over DASHが動く余地はあるが、DASH-IFの正式プロファイルとしての裏付けは取れなかった。
- いずれにせよHLS/DASHの「レート上限」は主にFLAC自体の655,350Hz制約が支配的であり、768kHzの壁を越えられない。

---

## 2. 再生側の上限

### 2.1 ブラウザの AudioContext 最大サンプルレート(ソースコードで確認、2026-12-16時点のHEAD/mainブランチ)

| ブラウザ/エンジン | 最小 | 最大 | 根拠ファイル |
|---|---|---|---|
| **Chrome/Chromium** | 3,000 Hz | **768,000 Hz** | `third_party/blink/renderer/platform/audio/audio_utilities.cc` の `MaxAudioBufferSampleRate()`(コメント:「`<video>` タグが768kHzまで対応しているのでAudioContextも対応すべき」)。`media/base/limits.h` の `kMaxSampleRate = 768000` もこの値に追従する設計 |
| **Firefox (Gecko)** | 8,000 Hz | **768,000 Hz** | `dom/media/webaudio/WebAudioUtils.h` の `MaxSampleRate = 768000`(gecko-devのmasterブランチで確認) |
| **Safari (WebKit)** | 3,000 Hz | **384,000 Hz** | `Source/WebCore/Modules/webaudio/BaseAudioContext.cpp` の `isSupportedSampleRate()`: `sampleRate >= 3000 && sampleRate <= 384000`(WebKitのmainブランチで確認) |

- **Chrome と Firefox は現時点で 768,000 Hz ちょうどまでAudioContextの作成を許可している**(プロジェクトの目標値と完全に一致)。ただし「AudioContextを768kHzで作れる」ことと「実デバイスがその出力をビット完全に再生できる」ことは別問題(§2.2参照)。
- **Safariは384,000Hzが上限**。768kHzを扱う配信をブラウザ横断で成立させる場合、Safariは非対応になる(ダウンサンプルするか、Safariを対象外にする判断が必要)。
- audio要素(`<video>`/`<audio>`)のデコード上限はChromiumのコメントが示す通り768kHzが基準になっているとみられるが、実際のデコード可否はコーデックとOSのオーディオデバイス側の対応に依存するため、個別コーデック(FLAC等)の制約(§1.2)が先に効く。

### 2.2 ブラウザ出力がビットパーフェクトにならない理由

- **共有(シェアード)オーディオミキサーを経由する**: Windowsの通常のオーディオ出力はOSの共有ミキサーを通り、ミキサーが(デバイスのネイティブレートと異なる場合)リサンプリングや複数アプリの音声ミキシングを行う。これは機能の性質上ビットパーフェクトと両立しない(Fraunhofer/Spotifyコミュニティ等の説明。二次情報、有力)。
- ブラウザ自体にWASAPI**排他**モードで出力する標準APIはなく(Web Audio APIの仕様はサンプルレートの共有→出力デバイスのネイティブレートへの変換を前提とした設計)、ブラウザ側からOSミキサーをバイパスする手段が用意されていない。
- したがって「AudioContextが768kHzを受け付ける」ことと「スピーカー/DACに768kHzのビット列がそのまま届く」ことは別物であり、**ブラウザでのビットパーフェクト768kHz再生は原理上期待できない**。

### 2.3 WebCodecs / AudioWorklet + WebSocket/WebTransport で生float32を流す

一次情報: W3C "Linear PCM WebCodecs Registration"(2026-06-08 Draft Note)。

- WebCodecsの Linear PCM登録は「PCMはそもそもデコード不要の生データであり、AudioDecoderを通すのは実装上の簡略化にすぎない」という位置づけ。コーデック文字列は `pcm-` プレフィックス+サンプルフォーマット。**WebCodecsは24bit AudioSampleFormatを定義していない**ため、24bit系データはf32/s32として扱われる(32bit float/32bit整数は問題なく扱える)。
- 実装としては、**AudioDecoderを介さず、WebSocketまたはWebTransportで受信した生float32バイト列を直接AudioWorkletのリングバッファに書き込む**方式が最も単純。float32はAudioWorkletのネイティブフォーマットであるため変換コストがない。
- WebTransportのブラウザ対応状況(2026-12時点): Chrome(v97以降)、Firefox(v114以降)、Safari(v26.4以降、対応OSのみ)で「Baseline 2026 Newly available」とMDNが分類。3大エンジンすべてで利用可能になった(有力、caniuseの記載に基づく)。
- ただしこれは「ブラウザに768kHz/32bit floatの生データを届けて鳴らす」ことは技術的に可能、という話であり、§2.2の通り**OS側の共有ミキサーを経由する限りビットパーフェクトにはならない**。

### 2.4 ネイティブプレイヤー(mpv/VLC/foobar2000/ffplay)の排他出力

- **mpv**: 公式ドキュメントで`--audio-exclusive`オプションがWASAPI/CoreAudio/PipeWire/AudioUnitの各AOでサポートされていると明記。ただしサンプルレート上限はドキュメントに記載がなく、**デバイス・ドライバ側が768kHzを受け付けるか次第**(未確認、デバイス依存)。
- **foobar2000**: `foo_out_wasapi`コンポーネントの公式ページで「排他モードはビット完全(bit-exact)出力」と明記。Preferences > Playback > Outputで排他(Event)モードを選べばOS側のリサンプルを回避できる。768kHz対応はDAC/ドライバがWindowsのフォーマット一覧に768kHzを公開しているかに依存(フォーラム上では768kHz対応DACでの動作報告あり、ただし未検証)。
- **VLC**: WASAPI排他モード対応の議論・実装がVideoLANのissue/forumで継続的に行われている。排他モード自体はサポートされつつあるが、mpv/foobar2000ほど「標準機能として確立している」とは言い切れない(有力)。
- **ffplay**: FFmpegの汎用デコーダ/プレイヤーであり、ソフトウェア処理としての768kHz PCM再生自体には制約が少ないと考えられるが、出力バックエンド(SDL経由)がOSの排他モードに対応しているかは別問題で、公式に排他モードを謳った記載は見当たらなかった(未確認)。
- 共通して言えるのは、**排他モード対応プレイヤー + 768kHz対応DAC/ドライバの組み合わせが揃って初めてビットパーフェクト再生が成立する**、という点。ソフトウェア(プレイヤー)側だけでは決まらない。

---

## 3. OBS・YouTube・Twitch・Discordの音声上限

| サービス | 音声コーデック | サンプルレート | ビットレート | 出典 |
|---|---|---|---|---|
| OBS Studio | 設定UIの標準選択肢は44.1/48kHzのみ | 44.1 kHz / 48 kHz(UIの標準選択肢。設定ファイル直接編集で変更を試みた報告はあるが未検証・未サポート) | - | OBSフォーラムの複数スレッド(二次情報、有力) |
| YouTube Live | AAC(またはMP3。RTMP/RTMPSの5.1chはAACのみ) | ステレオ44.1kHz、5.1chは48kHz | ステレオ128kbps、5.1chは384kbps | support.google.com公式ヘルプ(一次、2026-12-16取得) |
| Twitch | - | - | - | 今回、公式ヘルプページの本文取得に失敗(JSレンダリングのため)。二次情報では「AAC 160kbps前後、MP3は128kbps」という記述が多いが未確認。要再確認 |
| Discord(音声通話) | **Opus固定**、48kHz・ステレオ | **48kHz**(公式Developer Docsに明記) | 既定64kbps、Nitro brostほかサーバーブーストで最大384kbpsまで引き上げ可(二次情報、有力) | docs.discord.com/developers/topics/voice-connections(一次) |

- **Opus自体の上限が48kHzであること**はRFC 6716系の仕様(Fullbandモードの内部サンプルレートが48kHz、RTPタイムスタンプも常に48kHzクロック: IANA audio/opusメディアタイプ登録, RFC 7587)から確定。Discordがその上の層で48kHzを超えられない根本理由はOpus自体の仕様にある。
- OBS・YouTube・Twitch・Discordのいずれも、**音声は圧縮(AAC/Opus/MP3)・48kHz前後が上限**であり、768kHz可逆音声を直接運ぶ経路にはなり得ない。ユーザーの事前メモ(`audio-software.md`)の「Discord・YouTube・Twitch・OBS配信は48kHz前後の圧縮のみ」という記述は今回の調査でも裏付けられた。
- **既存の「OBSと併用して高音質だけ別経路で配る」事例**: 明確な公開事例(ブログ記事やケーススタディ)は見つからなかった(未確認)。関連する近い事例として、Audiomovers社が自社製品OMNIBUSとOBSを組み合わせ「DAWの出力をモニター経由でOBSにキャプチャしつつ、別途高音質で配信する」チュートリアルを公開している。またOBSフォーラム上にはSonoBusの音声をOBSの音声ソースとして取り込もうとするユーザー投稿があるが、安定した解決策は確認できなかった。**「OBSで映像+低遅延用の低音質音声、別チャンネル(直接配布リンクや別プレイヤー)で高音質可逆音声」という構成を取っているという明確な先行事例は見つからず、仮に構築する場合は手探りになる可能性が高い。**

---

## 4. FLACの制約(まとめ、課題1と重複するため要点のみ再掲)

- float非対応(整数のみ、RFC 9639 §5)。
- ビット深度は4〜32bit整数まで対応(32bit整数は可)。
- フレームヘッダで表現できるサンプルレートの絶対上限は **655,350 Hz**(16bit値×10方式)。
- STREAMINFOには1〜1,048,575Hzまで格納できるが、フレームヘッダがSTREAMINFO参照になるためストリーマブルサブセット(§7)の条件(サンプルレートビットが0b0001〜0b1110であること)を満たせず、**768,000Hzはストリーマブルサブセットに入らない**。
- 結論として、**FLACでは768kHzという目標値そのものを表現できない**。768kHzを可逆で運ぶなら、FLAC以外(WavPack、あるいはMatroskaの`A_PCM/FLOAT/IEEE`、RF64/W64などの生PCM系)を使うしかない。

---

## 実装への示唆(implications): 既存ツールだけで今日組める最小の配信パイプライン案

以下はいずれも**未検証**(コマンド例は動作確認していない。設計の方向性のみ)。

1. **コンテナはMatroska(`A_PCM/FLOAT/IEEE`)を選ぶ**。768kHz/32bit floatをそのまま、かつHTTPライブ配信として一次仕様(RFC 9559 §23.2)が正式に許容する唯一に近い選択肢。FFmpegで`-f matroska`、`-c:a pcm_f32le`、`-ar 768000`として出力すれば生成はできるはず(未検証)。
2. **配信経路はHTTPの連続ストリーム(Icecast公式対応外だが、生MKVをHTTPチャンクとして配る自前の仕組み)**、または**SRTのListenerモードでMatroska/生PCMペイロードを配る自前サーバー**のどちらか。Icecastは公式にOgg/Opus/FLAC/WebMしか保証しないため、768kHz PCMをIcecast経由で配るのは非公式ルートになる。
3. **聴取側はブラウザではなくネイティブプレイヤー(mpv推奨)を前提にする**。`mpv --audio-exclusive=yes --ao=wasapi <URL>` のような形でWASAPI排他出力を試す(768kHz対応DAC/ドライバが前提、未検証)。ブラウザ対応をしたい場合はChrome/Firefoxに限定し(AudioContext上限768kHzで一致)、Safariは対象外にするか384kHzへダウンコンバートした別ストリームを用意する。
4. **帯域の見積り**: 768kHz/32bit/ステレオの無圧縮PCMは 768,000 × 32 × 2 ÷ 8 ≒ **49.2 Mbps**(片方向)。stage2文書で実測済みの384kHz/32bit floatの約24.6Mbpsのちょうど2倍。WavPackで圧縮すればこれまでの実測(384kHzで数十%の削減実績、stage2-compression-gateway.md参照)から類推して概ね半分前後に収まる可能性があるが、768kHzでの実測値は未取得(要検証)。
5. **段階的に上限を上げる方針との整合**: 現状384kHzで実証済み(requirements.md/stage2文書)であることを踏まえ、768kHzへの到達は「①コンテナをFLACからMatroska/WavPackに切り替える」「②配信サーバーをIcecast前提からSRT/自前HTTPサーバーへ広げる」「③再生検証をブラウザからmpv等ネイティブプレイヤー+対応DACへ広げる」の3点が必須の変更点になる。FLACに固執する場合、768kHzは仕様上到達不能な点に注意。

---

## 出典一覧

- RFC 9639 (FLAC): https://www.rfc-editor.org/rfc/rfc9639.html
- RFC 9559 (Matroska): https://www.rfc-editor.org/rfc/rfc9559.txt
- draft-ietf-cellar-codec-20 (Matroska Codec Mappings, 2026-08): https://www.ietf.org/archive/id/draft-ietf-cellar-codec-20.txt
- Chromium `media/base/limits.h`: https://chromium.googlesource.com/chromium/src/+/HEAD/media/base/limits.h
- Chromium `third_party/blink/renderer/platform/audio/audio_utilities.cc`: https://chromium.googlesource.com/chromium/src/+/HEAD/third_party/blink/renderer/platform/audio/audio_utilities.cc
- gecko-dev `dom/media/webaudio/WebAudioUtils.h`: https://raw.githubusercontent.com/mozilla/gecko-dev/master/dom/media/webaudio/WebAudioUtils.h
- WebKit `Source/WebCore/Modules/webaudio/BaseAudioContext.cpp`: https://raw.githubusercontent.com/WebKit/WebKit/main/Source/WebCore/Modules/webaudio/BaseAudioContext.cpp
- W3C Linear PCM WebCodecs Registration (2026-06-08 Draft Note): https://www.w3.org/TR/2026/DNOTE-webcodecs-pcm-codec-registration-20260608/
- Icecast FAQ: https://icecast.org/faq
- Apple WWDC20 #10158 (HLSへのFLAC/Apple Lossless対応): https://developer.apple.com/wwdc20/10158
- FLAC-in-ISOBMFF仕様 (isoflac.txt, AOSPミラー): https://android.googlesource.com/platform/external/flac/+/refs/heads/upstream-master/doc/isoflac.txt
- DASH-IF IOP Part8 v5.1.0: https://dashif.org/docs/IOP-Guidelines/DASH-IF-IOP-Part8-v5.1.0.pdf
- Discord Developer Docs, Voice Connections: https://docs.discord.com/developers/topics/voice-connections
- IANA audio/opus media type registration: https://www.iana.org/assignments/media-types/audio/opus
- RFC 7587 (Opus RTP payload): https://www.rfc-editor.org/rfc/rfc7587.html
- Google公式 YouTube Liveエンコーダ設定ヘルプ: https://support.google.com/youtube/answer/2853702
- mpv公式マニュアル (audio-exclusive): https://www.mintlify.com/mpv-player/mpv/av/audio-output
- foobar2000 `foo_out_wasapi` 公式コンポーネントページ: https://www.foobar2000.org/components/view/foo_out_wasapi
- WavPack `wavpack.h` (公式リポジトリ dbry/WavPack): https://raw.githubusercontent.com/dbry/WavPack/master/include/wavpack.h
- caniuse / MDN WebTransport対応状況: https://caniuse.com/mdn-api_webtransport
- 社内参考文書: `docs/requirements.md`、`docs/stage2-compression-gateway.md`
- ユーザー事前メモ: `audio-software.md`

## 未解決・要再確認

- Twitchの公式音声ビットレート/サンプルレート上限はヘルプページがJSレンダリング必須で本文取得に失敗。二次情報(AAC 160kbps/MP3 128kbps程度)のみで未確認。
- WavPackの公式フォーマット仕様PDF(WavPack5FileFormat.pdf)はダウンロードしたがテキスト抽出未実施のため、`ID_SAMPLE_RATE`拡張メタデータの正確なビット幅(768,000Hzを表現できるか)は「有力」止まり。
- NUTコンテナの公式仕様(svn://svn.mplayerhq.hu/nut)は取得できず、サンプルレート上限や768kHz PCMでの実例は未検証。
- VLCのWASAPI排他モード対応状況の成熟度(mpv/foobar2000と比べた安定性)は二次情報のみ。
- 「OBSと併用して高音質音声だけ別経路で配る」既存事例は明確なものが見つからず(未確認)。
- DASHでのFLAC-in-fMP4がDASH-IFの正式プロファイルとして存在するかは確認できず(未確認、プレイヤー実装依存の可能性)。
