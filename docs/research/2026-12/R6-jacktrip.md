# JackTrip 深掘り調査 — 768kHz/32bit float ロスなし伝送は可能か

調査日: 2026-12-16 (JST) / 一次情報優先、取得できなかった部分は「未確認」と明記。

## 0. 要約

- JackTrip の最新リリースは **v3.0.1** (2026-08-30 公開)。手元の `jacktrip-win\jacktrip.exe` は **3.0.0** で、1 パッチ版古い。差分は TCP 接続エラー処理のみで、サンプルレート周りの変更はない。
- 2.2.2 以降、**samplingRateT 列挙型は一度も拡張されていない**。現行 main (= v3.0.1 相当) のソースでも `SR22〜SR192 + UNDEF` のままで、**192kHz 超は今も UNDEF 扱い**。
- **「19200」タイポは現行バージョンでも修正されていない。** `AudioInterface::getSampleRateType()` は `qAbs(rate - 19200)` と比較しているため、実レート 192000 Hz を渡しても一致せず、常に `UNDEF` に落ちる。これは 2026-07 時点の調査結果と変わっていない。GitHub Issue/PR 検索でもこのタイポを指摘した報告は見つからなかった(0 件)。
- RtAudio (JackTrip が同梱/参照するのは **RtAudio 6.0.1**、meson wrap 経由。Git submodule 側も同じ系列のコミット) の静的テーブル `SAMPLE_RATES[]` は **14 個・192000 Hz が上限**。`--listdevices` の列挙や ASIO/ALSA/DirectSound の `getDeviceInfo()` はこの表に従うため、384000/768000 Hz は基本的に一覧に出ない。ただし **実際にストリームを開く経路 (`probeDeviceOpen`) はこの表を経由しない** バックエンドがある (後述)。
- **WASAPI バックエンドは「内蔵リサンプラーがあるので全レートに対応する」と明記したコードで、実際には Windows Media Foundation の `CResamplerMediaObject` でサンプルレート変換している。** つまり 2026-07 の実測で `-T 384000` が WASAPI 経由で通ったのは、JackTrip/RtAudio API 上は 384000 Hz を受理したが、デバイス自体は `GetMixFormat()` が返すネイティブレート (多くの場合 44.1/48/96/192kHz のいずれか、または共有モードの既定レート) で動作し、そこへ **リサンプル(非可逆)** していた可能性が高い。ビット一致・ロスレスの要件には反する。
- ASIO と ALSA の実オープン経路は RtAudio の静的テーブルを使わず、**ドライバ/カーネルに直接希望レートを問い合わせる** (`ASIOCanSampleRate`, `snd_pcm_hw_params_set_rate_near`)。理論上は ASIO ドライバや ALSA デバイスが 384k/768k に対応していれば通る可能性があるが、実機検証はしていない(「接続テストはしないこと」の指示により未実施)。
- JitterBuffer / Regulator 自体はサンプルレートをパラメータとして持つ一般的な実装で、レート固有の上限はコード上は見当たらない。ただし 768kHz かつ 128 フレーム周期では毎秒約 6000 パケットになり、OS タイマー精度・UDP ソケットバッファ・Burg 法 PLC (bufstrategy 3/4) の処理時間がボトルネックになり得る。
- ライセンスは **MIT (コア) / GPL (Classic GUI) の二層構造**。LGPL はコード本体のライセンスではなく、Qt ライブラリ(LGPL)を使うビルドの告知文言。

---

## 1. 最新版バージョンと 2.2.2 以降の変更

### 1.1 バージョンと公開日

| 項目 | 値 | 出典 |
|---|---|---|
| 最新 GitHub Release | **v3.0.1** (2026-08-30T22:35:18Z 公開) | https://api.github.com/repos/jacktrip/jacktrip/releases/latest , https://github.com/jacktrip/jacktrip/releases/tag/v3.0.1 |
| 直前のリリース | v3.0.0 (タグコミット 6b47162f) | https://github.com/jacktrip/jacktrip/releases/tag/v3.0.0 |
| main ブランチの先端 | v3.0.1 と同一コミット (df585b0) | https://api.github.com/repos/jacktrip/jacktrip/commits?sha=main |
| dev ブランチ (未リリース) | main より新しい。CI 署名基盤変更 (SignPath)、macOS ランナー更新、WebTransport (QUIC) のバグ修正 (送信バッファ解放タイミング、Safari 向け設定) が積まれている。サンプルレート関連の変更は含まれていない。 | https://api.github.com/repos/jacktrip/jacktrip/compare/main...dev |
| 手元の Windows バイナリ | `jacktrip-win\jacktrip.exe` → `--version` で `VERSION: 3.0.0`, `Build Info: v3.0.0-6b47162f` | ローカル実行 (`--version` のみ、接続テストは実施せず) |
| Ubuntu 26.04 apt | タスク記載では 2.7.1 (未検証、二次情報) | ユーザー提供情報、未確認 |

v3.0.0→v3.0.1 の差分は `QAbstractSocket::NetworkError` を一時的なエラーとして扱う TCP 接続修正のみで、オーディオ/サンプルレート関連の変更はない。

### 1.2 2.2.2 以降のサンプルレート関連変更の有無

- `src/jacktrip_types.h` には、かつて見られたような `samplingRateT` 列挙は**現在存在しない**(単なる固定幅整数型の typedef 集合に縮小されている)。
- 実際の `samplingRateT` は **`src/AudioInterface.h`** に移動しており、定義は:

```cpp
enum samplingRateT {
    SR22,   ///<  22050 Hz
    SR32,   ///<  32000 Hz
    SR44,   ///<  44100 Hz
    SR48,   ///<  48000 Hz
    SR88,   ///<  88200 Hz
    SR96,   ///<  96000 Hz
    SR192,  ///< 192000 Hz
    UNDEF   ///< Undefined
};
```
(出典: https://raw.githubusercontent.com/jacktrip/jacktrip/main/src/AudioInterface.h )

- 192kHz 超を表すメンバは存在しない。**2.2.2 時代から変わっていない。**
- タイポも現存:

```cpp
AudioInterface::samplingRateT AudioInterface::getSampleRateType() const
{
    int32_t rate = getSampleRate();
    if (100 > qAbs(rate - 22050)) { return AudioInterface::SR22; }
    else if (100 > qAbs(rate - 32000)) { return AudioInterface::SR32; }
    else if (100 > qAbs(rate - 44100)) { return AudioInterface::SR44; }
    else if (100 > qAbs(rate - 48000)) { return AudioInterface::SR48; }
    else if (100 > qAbs(rate - 88200)) { return AudioInterface::SR88; }
    else if (100 > qAbs(rate - 96000)) { return AudioInterface::SR96; }
    else if (100 > qAbs(rate - 19200)) { return AudioInterface::SR192; }  // ← 192000 ではなく 19200 と比較 (タイポ)
    return AudioInterface::UNDEF;
}
```
(出典: https://raw.githubusercontent.com/jacktrip/jacktrip/main/src/AudioInterface.cpp , L825-845 付近)

  実レート 192000 Hz を渡すと `qAbs(192000-19200)=172800` となり 100 を超えるため **SR192 には絶対に一致せず、常に UNDEF になる**。つまり「192kHz を SR192 として正しく符号化できるケースは、ソース上は存在しない」。192kHz 運用が外形上動いて見えるのは、両端とも UNDEF (=7) になって `checkPeerSettings` の一致判定(後述)をすり抜けているだけと考えられる。
- GitHub の Issue/PR 検索 (`samplingRateT`, `19200`, `384000`, `768000` で `in:body,title`) はいずれも 0 件。アップストリームでこの不具合や高レート対応が議論された形跡は見つからなかった。(確認方法: `api.github.com/search/issues?q=repo:jacktrip/jacktrip+<keyword>`)
- **結論 (確定):** 2.2.2→3.0.1 の間、samplingRateT 列挙型の拡張も 19200 タイポの修正も行われていない。192kHz 超のネイティブ・シグナリング対応はまだ無い。

---

## 2. レート依存の上限 (JitterBuffer / Regulator / RingBuffer / -q / 768kHz×128fpp)

- **RingBuffer** (`src/RingBuffer.cpp`): サイズはサンプルレートに依存せず `SlotSize × NumSlots` (バイト数ベース)。`-q` はこの `NumSlots` (キュー段数、既定 4) を決める。レート自体への固定上限はコード上見当たらない。
- **JitterBuffer / bufstrategy 0〜2** (`src/JitterBuffer.cpp`, `src/Settings.cpp`): `--bufstrategy` は `-1〜4` の整数チェックのみ (`Settings.cpp` L548)。`-z` 未指定時はアンダーラン時に直前バッファを使った wavetable (ループ再生) で穴埋め、`-z` 指定で無音 (ゼロ) 埋め。いずれもレートに依存しないロジック。
- **Regulator / bufstrategy 3,4** (`src/Regulator.cpp`): `JackTrip.cpp` で `mBufferStrategy==3 or 4` のときに `Regulator` を生成し、コンストラクタに `mSampleRate` を渡す。内部では **Burg 法 (線形予測) による PLC (Packet Loss Concealment)** を実装しており (`BurgAlgorithm::train`/`predict`)、`HISTFPP=128` を基準に予測ウィンドウを較正する。計算自体はフレーム数 (FPP) ベースで、サンプルレートを直接の上限条件としては使っていない。ただしコード中のコメントに
  > `// large FPP, for example 512, should not be run with --udprt as PLC audio callback`
  とあり、**FPP (周期サイズ) が大きい場合は `--udprt` (リアルタイム優先スレッド) との併用に注意が必要**、という運用上の注意点がある。768kHz で低遅延を維持するには FPP をむしろ小さく保ちたくなるため、「周期時間が短くなるほどパケット数が増える」方向の負荷が支配的になる。
  (出典: https://raw.githubusercontent.com/jacktrip/jacktrip/main/src/Regulator.cpp )
- **`-q` の意味**: `--help` より「Queue Buffer Length, in Packet Size (default: 4)」。bufstrategy 0〜2 ではパケット単位の段数、bufstrategy 3/4 (Regulator) では**ミリ秒単位**に意味が変わる (`JackTrip.cpp` コメント: `// bufStrategy 3 or 4, mBufferQueueLength is in integer msec not packets`)。
- **768kHz・128フレーム周期で毎秒約6000パケットになる問題**: ソース上に 768kHz を直接拒否するガードは無いが、以下がボトルネック候補になる (いずれもコード確認に基づく推測であり実測はしていない=未確認):
  - UDP 送受信は 1 パケット = 1 システムコール相当のループで処理されており (`UdpDataProtocol.cpp`)、毎秒 6000 回のタイマー精度・スケジューリング精度が Windows/Linux の既定タイマー分解能 (概ね 1ms オーダー) に対して要求レベルが上がる。
  - `-r` (redundancy) は `full_packet_size × redundancy` で UDP データグラム長を決め、**0x10000 (65536) バイトを超えると例外を投げて拒否する** (`UdpDataProtocol.cpp` L561-566)。768kHz・32bit float・2ch・128フレームなら 1 パケット 1040 バイト程度なので、redundancy はまだ 63 倍程度まで許容されるが、チャンネル数や FPP を増やすと上限に早く達する。
  - `--broadcast` はネットワーク送信ではなく **ローカル側に追加の出力キュー (遅延バッファ) を複製する機能**で、追加の CPU/メモリコストはあるがネットワーク帯域は直接には倍加しない (`JackTrip.cpp` L228-336)。

---

## 3. RtAudio バックエンド (-R) のサンプルレート上限

- **同梱 RtAudio のバージョン**: meson wrap (`subprojects/rtaudio.wrap`) は **RtAudio 6.0.1** を直接指定 (`source_url=.../refs/tags/6.0.1.tar.gz`)。Git submodule `externals/rtaudio` はコミット `46b01b5b...` (2021-11-16, thestk/rtaudio) を指しており、同じ 6.x 系列。
  (出典: https://raw.githubusercontent.com/jacktrip/jacktrip/main/subprojects/rtaudio.wrap , https://github.com/thestk/rtaudio/tree/46b01b5b134f33d8ddc3dab76829d4b1350e0522 )
- **`SAMPLE_RATES[]` テーブルは 192000 Hz 止まり**:
  ```cpp
  const unsigned int RtApi::MAX_SAMPLE_RATES = 14;
  const unsigned int RtApi::SAMPLE_RATES[] = {
    4000, 5512, 8000, 9600, 11025, 16000, 22050,
    32000, 44100, 48000, 88200, 96000, 176400, 192000
  };
  ```
  (出典: https://raw.githubusercontent.com/thestk/rtaudio/6.0.1/RtAudio.cpp L59-62)
  この表は **デバイス列挙 (`getDeviceInfo`) で ASIO・DirectSound・ALSA・PulseAudio が対応レート一覧を作るときに使われる**ため、`--listdevices` の表示や「対応レート一覧」には 384000/768000 Hz は出てこない。
- **ただし「実際にストリームを開く」経路はバックエンドごとに異なる**:
  - **WASAPI**: `probeDeviceInfo` のコメントに「Allow support for all sample rates as we have a built-in sample rate converter.」とあり、対応レート一覧自体はこの静的テーブルをそのまま返すだけだが(192kHz 止まり)、**実際のオープン (`probeDeviceOpen`) では `WasapiResampler` クラス (Windows Media Foundation の `CResamplerMediaObject` をラップ) が常時介在し、要求レート⇔デバイスのネイティブ Mix Format (`IAudioClient::GetMixFormat()`) 間でサンプルレート変換を行う**。つまり WASAPI は事実上「どんな要求レートでも受理してしまう」が、デバイスの実レートとは異なり、内部でリサンプル(非可逆・補間誤差あり)される。2026-07 の実測で `-T 384000` が WASAPI 経由で通ったのはこの機構によるものと考えるのが最も整合的。デバイス自体が実際に何 Hz で動作していたかはログを取っていないため未確認(ただし `GetMixFormat()` が返す値 = 共有モードの既定レート(多くの環境で 48000 Hz 前後)である可能性が高い)。
    (出典: https://raw.githubusercontent.com/thestk/rtaudio/6.0.1/RtAudio.cpp L4576-4650, L5140-5190, L5682-5801)
  - **ASIO**: `probeDeviceOpen` は静的テーブルを経由せず `ASIOCanSampleRate((ASIOSampleRate)sampleRate)` で**ドライバに直接希望レートを問い合わせ**、失敗すればエラーで弾く。384000/768000 Hz 対応は完全にドライバ実装依存。(出典: 同 L3599-3610)
  - **ALSA**: 同様に `snd_pcm_hw_params_set_rate_near(phandle, hw_params, &sampleRate, 0)` で**カーネル/ドライバに直接希望レートを問い合わせる** (`near` なので最近接値へのフォールバックがあり得る。JackTrip/RtAudio 側が要求値と実際値の一致を厳密検証しているかは未確認)。(出典: 同 L8399)
  - **CoreAudio**: 本調査では深掘りできておらず未確認。
- **まとめ**: 「RtAudio の `SAMPLE_RATES` 表が 192000 止まりか」→ **確定で Yes**。「表に無いレートを開けるか」→ **ASIO/ALSA はドライバ次第で理論上可、WASAPI は常に受理するが内部リサンプルを伴うため非可逆、CoreAudio は未確認**。

---

## 4. JACK バックエンドで 768kHz を通せるか

- JackTrip 側のコードには、JACK バックエンドのサンプルレートに関する上限チェックは見当たらない。`JackAudioInterface::getSampleRate()` は単に `jack_get_sample_rate(mClient)` を返すだけで (出典: https://raw.githubusercontent.com/jacktrip/jacktrip/main/src/JackAudioInterface.cpp L243-246)、JACK サーバー (jackd) 起動時に `-r` で設定されたレートをそのまま受け取る。つまり **JackTrip/JACK API レベルでは 768kHz を拒否する理由はない (確定)**。
- 一方で実際に 768kHz が通るかは jackd のバックエンドドライバ (Linux: ALSA, Windows: JACK2 の PortAudio/ASIO 経由または JackRouter 仮想 ASIO ドライバ) の対応状況に依存する。Web 検索では、Windows 版 JACK2 (JackRouter) について 96kHz ですら「本当にそのレートで動いているか疑わしい」という 2020年代前半のフォーラム投稿 (二次情報、未検証) しか見つからず、768kHz を公式にサポートすると明言した一次情報は見つからなかった。(出典: https://jackaudio.org/faq/jack_on_windows.html , 古いメーリングリスト投稿 — いずれも confidence「未確認」)
- **結論**: JackTrip 自体に上限はない (確定)。JACK2/ドライバ側が 768kHz を安定して扱えるかは**未確認** (実機検証が必要、本調査の範囲外)。

---

## 5. P2P (-s/-c) と hub (-S/-C) の違い、--broadcast と -r の帯域コスト

- **P2P モード (`-s`/`-c`)**: 1 対 1 接続。サーバー・クライアントの区別はあるが音声処理上は対等で、相手の音声をそのまま受信・出力する (明示的なミキシングコードは経由しない)。
- **Hub モード (`-S`/`-C`)**: 複数クライアントがハブサーバーに接続し、`-p/--hubpatch` で指定したパッチモード (0=server-to-clients, 1=client loopback, 2=fan out/in, 3=reserved, 4=full mix, 5=no auto patching) に従って **JACK のオーディオグラフ上でポート同士を接続** (`src/Patcher.cpp`)。`FULLMIX`/`SERVFULLMIX` 等のモードでは複数クライアントの信号が同じ入力ポートに接続されるため、JACK 自体の仕様 (複数ソースを同一入力に繋ぐと信号が加算合成される) により **ハブ経由では複数クライアント分の信号が加算 (ミックス) され、原音とのビット一致は成立しない**。1 クライアントのみが接続している状況、またはパッチモード 0 (server-to-clients) の単純ルーティングであれば加算は起きずビット一致を保てる可能性があるが、これはハブの本質的な使い方ではない。
  (出典: https://raw.githubusercontent.com/jacktrip/jacktrip/main/src/Patcher.cpp )
- **`--broadcast <queue>`**: 受信ポートを複製し、通常よりレイテンシに余裕を持たせた別の出力キューを追加するローカル機能。ネットワーク送信を複製するわけではないため、**帯域コストはゼロ**(追加の CPU/メモリコストのみ)。
- **`-r, --redundancy #`**: 同一オーディオパケットを指定回数分 UDP で重複送信する。帯域コストは**ほぼ線形倍**(`full_redundant_packet_size = full_packet_size × redundancy`)。合計パケットサイズが UDP データグラム上限 65536 バイトを超えるとエラーで起動が拒否される (`src/UdpDataProtocol.cpp` L561-566)。

---

## 6. パケットロス時の挙動とロス統計 (-I)

- **デフォルト (bufstrategy 0〜2, `-z` 未指定)**: アンダーラン時は **wavetable モード**で直前の有効バッファを使い回す(単純な繰り返し)。`-z` を付けると**ゼロ埋め (無音)** になる。
- **bufstrategy 3/4 (Regulator)**: **Burg 法による線形予測 (PLC)** で、欠落区間を過去のサンプルから予測生成する「予測補間」。ロスは統計上カウントされる (`plcUnderruns`, `plcOverruns` など) が、音声としては **黙って(ユーザーに提示せずに)補間された信号に差し替わる**— ユーザーの認識通り。
  (出典: https://raw.githubusercontent.com/jacktrip/jacktrip/main/src/Regulator.cpp )
- **ロス統計の取得**: `-I, --iostat <seconds>` で指定間隔ごとに I/O 統計 (アンダーラン/オーバーラン数等) を標準出力 (または `-G` でログファイル) に出力する (`--help` 記載)。

---

## 7. ライセンス

`LICENSE.md` (2026 時点、main) より (出典: https://raw.githubusercontent.com/jacktrip/jacktrip/main/LICENSE.md):

- **コア (JackTrip エンジン + Virtual Studio 連携)**: **MIT ライセンス**。
- **Classic モード GUI (旧 QJackTrip 由来)**: **GPL ライセンス**。
- Qt ライブラリを使用: GitHub Releases の無署名ビルドは OSS 版 Qt を使い Classic GUI を含むため **GPL 扱いで配布**。JackTrip Labs 提供の署名付き Windows/Mac ビルドは Classic GUI を含まず商用 Qt ライセンスを使うため **MIT 扱いで配布**。
- Windows ビルドの ASIO サポートは Steinberg の商標/ソフトウェアに言及 (ライセンス条項あり)。
- Virtual Studio 参加時の Windows 向け AVC(H.264) コーデックは別途 AVC Patent Portfolio License の対象。
- 個別ライセンス全文は `LICENSES/` フォルダに格納。

手元の `jacktrip.exe --version` では「This build of JackTrip is subject to LGPL license.」と表示される。これは LICENSE.md 本文には直接の記載がないが、**Qt を LGPL 条件で動的リンクしたビルドであることを示す告知文言**と考えられる(Qt 自体は LGPLv3/GPLv3 選択制)。コード本体のライセンス構造 (MIT/GPL) とは別レイヤーの告知である点に注意。確証となる一次ソース (ビルドスクリプト上でこの文言を出し分けている箇所) までは本調査では特定できておらず、この対応関係は「有力」止まり。

---

## 実施した検証範囲・できなかったこと

- 実施: GitHub API/raw ソースの一次情報確認 (releases, tags, commits, 複数 .cpp/.h ファイル)、ローカル `jacktrip.exe --version` / `--help` の実行。
- 実施しなかった: 実際のネットワーク接続テスト (指示により除外)、何もインストール/実行せず (配布バイナリの実行や依存関係のビルドはしていない)。
- 未確認のまま残った点: WASAPI 共有モードの実際のネイティブレート値 (ログ未取得)、ALSA の `rate_near` が要求値と異なる値を返したときに JackTrip 側が検知し失敗させるかどうかのコードパス、JACK2 (jackd) on Windows/Linux の実機での 384k/768k 対応可否、CoreAudio バックエンドの詳細、apt 版 jacktrip 2.7.1 (Ubuntu 26.04) のソース差分。

---

## Implications (通話向け土台としての不足点・上流パッチ案)

1. **samplingRateT 列挙型が 192kHz 止まりで、384k/768k を区別して伝送できない。** 現状は両端が同じ UNDEF 値になることで「たまたま繋がる」だけで、不一致検出が効かない。上流に出すべきパッチ: `samplingRateT` に `SR384`, `SR768` 等を追加し、`getSampleRateType()`/`getSampleRateFromType()` を拡張する。ヘッダの `SamplingRate` フィールドは `uint8_t` 1バイトなので列挙値を増やす分には容量の余裕がある。
2. **`qAbs(rate - 19200)` のタイポは独立した軽微な修正で直せるバグ。** 192kHz を明示的に SR192 として送出・検証できるようにする最小パッチ (`19200`→`192000`) を先に出すべき。ただし現状「両端 UNDEF なら接続できてしまう」挙動に依存した既存運用がある可能性があるため、修正時は `checkPeerSettings` が UNDEF 同士の一致で満足してしまう設計自体も合わせて見直す必要がある(本質的な「レート不一致を検出できない」問題の根本原因はこちら)。
3. **WASAPI バックエンドは「常に受理するが内部リサンプルする」ため、768kHz ロスレス/ビット一致の目標とは原理的に両立しない。** Windows で本当にビット一致を狙うなら ASIO 経由 (`ASIOCanSampleRate` でドライバに直接問い合わせる経路) が必須。RtAudio 側に「要求レートがデバイスのネイティブレートと一致しない場合は警告する/拒否するオプション」を追加提案する価値がある。
4. **RtAudio の `SAMPLE_RATES[]` が 192000 止まりなので、`--listdevices` 等の UI 上で 384k/768k が選択肢として見えない。** 実際にオープンできるかはバックエンド依存のため、テーブル自体を拡張する上流パッチ (RtAudio 本体) を検討する価値がある。
5. **768kHz・短周期 (128fpp) でパケットレートが毎秒 6000 に達する件は、UDP ソケットバッファやタイマー精度のチューニングが必要になる可能性が高いが、コード上のハードリミットはない。** 実運用前に高レートでの CPU/タイマー負荷の実測が必要。
6. **Hub モードは複数クライアントの信号を加算合成するため、「可逆圧縮・ビット一致」要件とは原理的に両立しない。** ビット一致が必要な区間は P2P モード (`-s`/`-c`) か、ハブでも 1 クライアントのみ接続/パッチモード0 の単純ルーティングに限定する設計が必要。
7. **ライセンス面は MIT コアを土台にする分には制約が少ない。** Classic GUI (GPL) や商用 Qt ビルドの条件分岐を混同しないよう、自プロジェクトが参照するのは「GUI を使わない MIT 部分のみ」であることをドキュメント上明確にしておくべき。
