# R3: ロスなし到達の手段（低遅延の再送とFEC）とクロックドリフト

調査日: 2026-12-16。selfmatrix-hires（旧 DiscordHDAudio）の新目的（通信音質の最大値対応、配信/通話に使える OSS 部品）および現在の目標最大値（768kHz/32bit float・データロスなし＝可逆・ビット一致）を前提に、低遅延ロスなし到達の手段とクロックドリフト対処を一次情報ベースで整理する。

参照済み: `docs/requirements.md`（2026-07-06 版、384kHz/32bit float を SHOULD・JackTrip ヘッダ enum 問題を確定済みとして記載）、`docs/stage2-compression-gateway.md`（透過トンネル型圧縮プロキシの設計）。

---

## 1. 低遅延・欠落ゼロの方式比較

前提として、音声ストリーム自体は固定レートの生 PCM（または可逆圧縮後の可変長ブロック）であり、「欠落ゼロ」を実現する手段は大きく (a) 選択的再送（ARQ系）、(b) FEC（前方誤り訂正）、(c) 多重送信（複製）の3系統に分かれる。いずれも「遅延を払ってロスを消す」トレードオフである点は共通。

### 1.1 選択的再送（ARQ系）

| 方式 | 再送の仕組み | 追加遅延 | 帯域上乗せ | 実装/ライブラリ | ライセンス |
|---|---|---|---|---|---|
| **SRT** | 受信側が欠落シーケンス番号を検出し NAK、送信側が再送。TSBPD（タイムスタンプベース配信）で再送分を含めて並べ替えてから一定遅延後に出力。`SRTO_TLPKTDROP` が有効だと間に合わない再送は破棄（レイテンシ優先）、無効にすれば再送を待ち続ける方向に倒せる（§2 で検証） | 設定した `latency`（既定 120ms、Live 用途では RTT の 4 倍程度を推奨するベンダーブログあり）に概ね比例。再送が ACK/NAK 往復（概ね1 RTT）で間に合う範囲でのみロスレス化 | 再送分のみ増加。ACK/NAK 自体は軽量 | libsrt（Haivision、C++）。CLI: `srt-live-transmit`。仕様は IETF Internet-Draft `draft-sharabayko-srt`（進行中） | MPL-2.0 |
| **RIST**（Simple Profile） | NACK ベースの選択的 ARQ。送信側は RT 秒分のバッファを保持し、要求された区間だけ再送 | 「RT（再送バッファの秒数）」に比例。Cobalt Digital の性能評価論文はレイテンシと信頼性のトレードオフを R（再送可能回数）で調整するとする | 再送要求分のみ | librist（VideoLAN 主導の実装）。仕様は VSF TR-06-1（Simple Profile） | BSD-2-Clause（librist） |
| **KCP** | 独自 ARQ。UNA（TCP的な累積確認）＋ACK（個別確認）のハイブリッド、かつ重複 ACK 2回で即時再送（fast retransmit、タイムアウト待ちなし） | 作者の自己申告ベンチマークで平均レイテンシ 30〜40% 削減、最大遅延は最大 1/3 に | 同じく自己申告で帯域 10〜20% 増 | `skywind3000/kcp`（C、ヘッダオンリーの ARQ アルゴリズムのみでソケット層は自前実装が必要） | MIT |
| **AOO (audio over OSC) の resend** | sink（受信側）が欠落パケットの再送を source（送信側）へ要求できる。設定は可変（具体的な遅延・帯域の数値は公式ドキュメントに未記載） | 未確認（ドキュメントに具体的数値なし） | 未確認 | `github.com/essej/aoo`（SonoBus が内部で使用） | BSD系（essej/aoo README記載、ライセンス全文は未照合） |
| **QUIC のストリーム** | QUIC ストリームは TCP 同様に信頼配送（再送・順序保証）。音声のような遅延厳格用途には通常使わない | TCP的なヘッドオブラインブロッキングの影響を受け、再送完了まで後続データが止まる | 再送分＋ストリーム制御のオーバーヘッド | quiche、msquic、quinn 等 | 各実装依存 |

### 1.2 FEC（前方誤り訂正）

| 符号 | 特徴 | 追加遅延 | 帯域上乗せ | 実装 | ライセンス |
|---|---|---|---|---|---|
| **Reed-Solomon** | ブロック符号。k個のソースシンボルに対しn-k個の冗長シンボルを生成、ブロック内のロスをn-k個まで訂正可能 | ブロック全体を受信してからでないと復号できないため、ブロック長（≒シンボル数×シンボルサイズ分の送信時間）分の遅延が原理的に乗る | n/k倍（例: k=10,n=12なら+20%） | OpenFEC（研究用ライブラリ、Luigi Rizzo実装のRS符号を内包）。Roc ToolkitがOpenFEC経由で採用 | OpenFEC本体は**CeCILL-C**（LGPL類似）。LDPC-Staircase部分は**CeCILL**。「研究目的の実装であり自己責任で使用」と公式に明記 |
| **LDPC-Staircase** | ブロック符号だが疎行列構造で大きいブロックでも高速復号。RFC 6816で規格化 | Reed-Solomon同様ブロック遅延が発生するが、ブロックサイズを大きくできるため大規模配信向け。小ブロック・低遅延用途ではRSより有利とは言えない | 符号化率に依存 | OpenFEC（Radford NealのLDPCシミュレータ由来コード、ライセンスはCeCILL-C＋Neal氏の条件が混在） | 上記と同じ混在ライセンス |
| **RaptorQ** | レートレス（fountain）符号。RFC 6330で規格化。本来はファイル/オブジェクト配信向けで、ブロック（1つの"ソースブロック"）単位の符号化が基本 | ソースブロック全体の送信時間に比例した遅延が生じやすく、ブロック符号と同様の制約。連続音声ストリームへのそのままの適用はFECFRAMEのオブジェクト配信モデルとは相性が良くない（**この点は一次情報に明記がなく推測**） | ブロックサイズと冗長シンボル数に依存、柔軟 | OpenRQ（Java、RFC6330準拠を標榜）、libRaptorQ（C++11、Eigen依存、安定リリース未確認） | 各実装のLICENSEファイル確認が必要（未照合） |
| **スライディングウィンドウ型RLC FEC** | RFC 8681。ブロック符号と異なり固定ブロックに縛られず、ウィンドウをスライドさせながら符号化するため「FEC関連の遅延を削減できる」とRFC自身が明記 | ブロック符号より小さい（RFC本文が利点として明記） | 符号化率次第 | 実装例は限定的（主に研究/一部RTP実装） | 実装依存 |

### 1.3 多重送信（複製）

| 方式 | 仕組み | 追加遅延 | 帯域上乗せ | 出典 |
|---|---|---|---|---|
| **JackTrip `-r`（redundancy）** | 冗長係数Rで、1つのUDPデータグラムに直近R個の完全パケット（最新が先頭）を連結して送る。受信側は先頭のSeqNumberを見て期待値でなければ後続の古いパケットを走査して復元 | ゼロに近い（同時送信のため待ち時間は増えない。ジッタバッファ側の遅延とは独立） | **ほぼ R 倍**（RFC 7198が一般論として指摘する通り、複製は帯域コストが高い） | JackTrip公式 `NetworkProtocol.md`（2026-12-16時点のmainブランチで確認）／RFC 7198 |
| **RTP複製送信一般** | 同一ストリームを2系統（別経路/別時刻）で送る | 複製系統の経路遅延差に依存 | ほぼ2倍 | RFC 7198 |

### 1.4 毎秒6000パケット・約50Mbps級での現実性

768kHz/32bit float ステレオの生PCMは 768000×2ch×4B×8 = **約49.15Mbps**（task記載の約49.2Mbpsとほぼ一致）。この帯域・パケットレート自体はSRT/RIST/KCPいずれも実運用例（放送業界のSRT/RISTは数百Mbps級のTS配信で稼働)が一次資料で裏取りできる範囲にあり、ユーザー空間UDPプロトコルとして「毎秒6000パケット」は特段のボトルネックにはならない（一般的な動画配信でも1316B TSパケットで50Mbpsなら約4750pps相当）。制約になるのはCPU/pps処理ではなく、WAN区間の実ロス率・RTT・ジッタに対して再送/FECの遅延予算が足りるかどうかである。

---

## 2. SRTで生PCM（768kHz/32bit float ステレオ、約49.2Mbps）を運ぶ

### 2.1 設定パラメータ（Haivision公式 `API-socket-options.md` 直接確認）

| オプション | 既定値 | 備考 |
|---|---|---|
| `SRTO_LATENCY` | Live: 120ms | `SRTO_RCVLATENCY`と`SRTO_PEERLATENCY`を同値にするショートカット |
| `SRTO_TLPKTDROP` | Live: true | 間に合わない欠落パケットをスキップして後続を配信する機能。**false にすれば無効化可能**（接続前のpreオプション） |
| `SRTO_MAXBW` | -1（無制限、Liveは1Gbps上限） | 0にすると入力レート基準の自動算出 |
| `SRTO_PAYLOADSIZE` | Live: 1316B（最大1456Bまで拡張可） | AES-GCM暗号化やパケットフィルタ使用時は実効値が減る |
| `SRTO_MESSAGEAPI` | Live: true（メッセージAPI固定） | ストリームAPIはFileモードの既定 |
| `SRTO_TSBPDMODE` | Live: true | タイムスタンプベース配信、パケット間隔を復元 |

**ドロップを無効化して完全到達寄りにする設定**: `SRTO_TLPKTDROP=false` を接続前に設定し、送信側では `SRTO_SNDDROPDELAY=-1` を指定すると「再送要求に常に応じ、ドロップを一切行わない」と公式ドキュメントに明記されている。ただし同ドキュメントは「完全到達を保証する」とは述べておらず、`SRTO_LATENCY` のバッファ内で再送が収まらなければ結果的に欠落し得る（**仕様上の確認事実と、運用上の保証の有無は別**であることに注意）。

### 2.2 ffmpeg / srt-live-transmit / GStreamer での実現方法

- **ffmpeg**: `libavformat/libsrt.c`（ffmpeg公式ソース、7.1時点で直接確認）が `pkt_size`（別名`payload_size`、上限1456B）、`tlpktdrop`（真偽値、既定-1=未設定）、`latency`を露出。生PCMをそのまま運ぶには、コンテナなしの raw PCM を `-f f32le` 等でSRT URLへ出力する形が技術的に可能（SRTはペイロード非依存のトランスポートであり、MPEG-TS限定ではない）。
- **srt-live-transmit**: 公式ツールは `input-uri output-uri` 形式で、`file://con`（標準入出力）を使ったパイプ運用がsrt-cookbook（srtlab.github.io）で明示されている。つまり任意のraw PCMストリームを標準入力から読んでSRTへ流す運用が可能。
- **GStreamer**: `srtsink`/`srtclientsink`/`srtsrc`要素が公式ドキュメントに存在。`srtsrc`の`latency`プロパティ（既定125ms）等が確認できる。`audio/x-raw`キャップ付きのrawオーディオをSRTで送る構成は、既存のSRTプラグインの枠内で組める（専用の「rawオーディオ向けSRTモード」は無く、コンテナなしでペイロードをそのまま流す形になる）。

### 2.3 768kHz/32bit生PCMをSRTで運ぶ際の懸念（一次資料から確認できる範囲）

- `SRTO_PAYLOADSIZE`の上限1456Bに対し、768kHz/32bit/stereoは1サンプルフレームが8B。1456B ÷ 8B ≈ 182フレームが1パケットの上限目安になる。
- メッセージモード（既定でLiveはtrue固定）はメッセージ境界を保持するため、固定長PCMフレームをメッセージ境界に揃えて送出側で区切る設計が要る（公式ドキュメントはメッセージAPIの境界保持機能を明記するのみで、PCM特化の推奨値は示していない＝**ここは設計判断が必要**）。

---

## 3. クロックドリフト

### 3.1 定量計算

50ppm（= 0.00005）のクロックずれが768kHz系で毎秒何サンプルになるか：

**768000 Hz × 0.00005 = 38.4 サンプル/秒**

これは純粋な算術計算であり、一次資料への依存はない。10msのジッタバッファ（768kHzで7680サンプル相当）がこのドリフトだけで枯渇/溢れするまでの時間は 7680 ÷ 38.4 ≈ **200秒（3分20秒）**。384kHzなら同じ50ppmで19.2サンプル/秒、同じ7680サンプル相当バッファ（10ms分のサンプル数は半分の3840になる点に注意、384kHzでの10msは3840サンプル）なら 3840 ÷ 19.2 = 200秒と、ppm一定ならサンプルレートに依らずバッファ枯渇までの「時間」は変わらない（サンプル数で見た許容量とサンプルレートが比例するため）。リサンプルなしのビット一致再生を長時間（分〜時間オーダー）続けるには、このオーダーの周期で明示的な補正（サンプル挿入/間引き、または再同期）が避けられない。

### 3.2 既存実装の対処方法

| 実装 | 方式 | 一次情報の確認内容 |
|---|---|---|
| **JackTrip JitterBuffer**（`bufstrategy`） | リングバッファ＋自動キュー補正（`mAutoQueueCorr`/`mAutoQFactor`等）。strategy 0（既定）/1/2の3種をソースで直接確認（`JitterBuffer.cpp`switch文）。strategy 1はオーバーフロー時のドロップ幅を1スロットに抑制、strategy 2はアンダーラン/オーバーフローの許容幅を狭めて素早く補正する設定。レベル（バッファ占有量）を目標値に向けて徐々に補正するロジックで、**リサンプリングではなくサンプル単位の挿入/破棄（スキュー補正）で吸収**している（コード上の`mSkewRaw`等から読み取れる挙動。ドキュメントに明示的な解説文は見当たらず、ソース読解に基づく）。CLIヘルプやマニュアルページには`--bufstrategy # (0,1,2,3,4)`という記述も見られたが、2026-12-16時点のmainブランチソースには0/1/2の分岐のみ実装されており、**ドキュメントとソースの間に差異がある**（3/4は未実装か別ブランチの可能性。要継続確認） |
| **AOO / SonoBus** | AOOがresendとricing（？要継続確認）を提供し、SonoBusはこれを用いた「ジッタバッファ」のチューニングUIを持つ。コミュニティ報告（Google Groupsのsonobus-users）では自動モードのバッファが上振れしたまま戻らない事例が報告され、対処として両端のバッファリセットが案内されている。公式ドキュメント上の具体的なクロックドリフト補正アルゴリズムの記述は確認できなかった（**未確認**） |
| **Roc Toolkit** | 公式リポジトリ記載で「送受信のクロックドメイン間の変換（converting between the sender and receiver clock domains）」を明記。ドキュメントサイトの`timestamps`系ページ（RTP関連の章と推測される内容を取得、Roc固有のfrequency estimator/resamplerページの中身は今回未取得）では、end-to-endレイテンシを測定してlatency tuning engineを駆動し、ジッタより高くレイテンシを保つ記述がある。Roc自体はFEC（Reed-Solomon/LDPC-Staircase、OpenFEC経由）とクロック変換の両方を持つ、数少ない「リサンプリングでドリフト吸収する」立場の実装 |
| **zita-njbridge**（Fons Adriaensen） | 公式メーリングリスト投稿（linux-audio-dev）で、ワードクロック共有がない限りサンプルレートが名目上同じでもリサンプリングが必要と明言。PLLでSRC（サンプルレート変換）の変換比を駆動する方式。JackTripを置き換える設計意図（マスター/スレーブ関係を持たない）と明記 | 
| **Dante（PTP）** | Audinate公式ドキュメントで全Dante機器がIEEE1588 PTPでリーダークロックに同期し「サンプル精度の時刻整合」を実現すると明記。PTPバージョンはv1（IEEE1588-2002）がDante既定（Shure社技術記事で確認、Audinate側一次資料での明示的バージョン番号は今回未取得のため**有力**止まり）。PTP同期に失敗すると機器がミュートする設計（getdante.com技術資料） |

### 3.3 「トランスポート出口でのビット一致」と「DACでのビット一致」の区別

一次資料からの直接の定義は見当たらなかったため、これは本調査の論理的整理（提案）である。

- **トランスポート出口（受信側がネットワークから受け取ったバイト列）でのビット一致**: パケロス・再送・FECの正しさだけで決まる。クロックドリフトの影響を受けない。録音・ファイル書き出し・中継（他拠点への転送）など、「受け取ったサンプル列をそのまま保存/転送する」用途ではこの定義で十分であり、ドリフトは問題にならない（送信側クロックで刻まれたサンプル列がそのまま保存されるため、サンプル数も内容も変わらない）。
- **DAC（実際のアナログ出力）でのビット一致**: 受信側のDAC/オーディオインターフェースのクロックで再生する場合、送信側クロックとの差（ppm）を必ずどこかで吸収する必要がある（リサンプリング、サンプル挿入/間引き、または共有クロック化）。リアルタイム再生が必要な通話・配信本番でのモニタリングはこちらに該当し、長時間運用では無圧縮・無補正のビット一致は原理的に維持できない（§3.1の算出通り）。

---

## 4. ロスの黙示的補間を防ぐ検出・報告と、ビット一致の検証手法

### 4.1 検出・報告

- **シーケンス番号**: JackTrip（`DefaultHeaderStruct`の`SeqNumber`、16bit、1周期ごとに増分）、RTP系全般、SRT（内部シーケンス管理）など、調査対象のほぼ全プロトコルが欠落検出にシーケンス番号を使っている。JackTripのredundancy受信ロジックは「期待と異なるSeqNumberなら後続パケットを走査」という形で、欠落そのものをログ化する仕組みは標準では確認できなかった（**ロス検出はできるが、ロスを明示的にアプリ層へ報告する一次資料記載の機能は未確認**）。
- **ブロックごとのハッシュ**: 本調査で確認した対象プロトコル（SRT/RIST/KCP/AOO/JackTrip/Roc）のいずれも、ペイロード内容そのものの暗号学的ハッシュを運ぶ仕組みは公式ドキュメント上で確認できなかった。UDP自体のチェックサムは「転送エラー検出」であり「欠落の黙示補間防止」とは別問題。したがって、黙示的補間（PLC/concealment）を明示的に検知・報告する仕組みは、**既存の汎用トランスポートには基本的に無く、アプリケーション層で別途実装する必要がある**、というのが一次資料から導ける結論。

### 4.2 エンドツーエンドのビット一致検証

既存の「音声ストリーミング専用」のPRBS/ハッシュ照合ツールは、今回のWeb調査では見つからなかった（**未確認**）。隣接領域の一次資料としては：

- PRBS（疑似乱数系列）ループバックによるBER測定は、ネットワーク/ハードウェア試験の標準的手法として特許文献・業界一般で広く説明されている（既知の生成多項式に基づく系列を送信し、受信側で同じ生成器を走らせて突き合わせる）。この考え方自体はオーディオにもそのまま転用可能。
- ただし、同じ特許文献群の中に「ビット単位の比較はオーディオの知覚品質評価には不適切な場合がある」という指摘があり、ビット一致検証（本調査のロスレス要件）と聴感評価は別軸であることが確認できる。

**本調査からの提案（既存ツールの追認ではなく設計提案であることを明記）**: 768kHz/32bit floatの固定レート既知系列（例: 長周期LFSRで生成した疑似乱数、または既知のシードを持つPRNG出力をサンプル値としてそのまま流す）を送信し、受信側で同じ生成器の出力と突き合わせてサンプル単位の一致を見る、または一定ブロック（例: 1秒分）ごとにCRC32/xxHash等の軽量ハッシュを計算して両端で突き合わせるのが現実的。CPU負荷の小さいCRC32/xxHashは768kHz級のリアルタイム計算でも成立しやすい（一般的な計算量の知識に基づく判断であり、audio特化の一次資料裏付けは無し）。

---

## 示唆（通話向け・配信向けの「データロスなし」定義案と測定方法）

- **通話向け（双方向・低遅延が最優先）**:
  - 定義案: 「片道遅延予算（例150ms、`docs/requirements.md`の既存目標）内で到達したパケットについてはトランスポート出口でビット一致、予算を超えて再送/FEC復元が間に合わなかった分のみ欠落として明示的にカウントし、黙示的な補間（無音/波形繰り返し）に差し替えない」。
  - 測定方法: 送信側でシーケンス番号＋ブロックハッシュを付与し、受信側で(a)遅延予算内に正しいハッシュで揃った率、(b)予算超過で破棄した率、(c)最終的に欠落として報告した率を分けて集計する。
- **配信向け（片方向・遅延に余裕を持たせやすい）**:
  - 定義案: 「遅延を伸ばしてでも最終的にすべてのサンプルがビット一致で届くこと」。SRTなら`TLPKTDROP=false`＋`SNDDROPDELAY=-1`、JackTripなら`-r`（redundancy）や外部FECの併用で、再送/FECが間に合う範囲まで許容遅延を広げる。
  - 測定方法: PRBS/ハッシュ照合によるエンドツーエンド比較（§4.2）で「受信ファイル全体が送信元とビット一致するか」を事後検証する。配信はリアルタイム性よりアーカイブの完全性が優先されるため、トランスポート出口でのビット一致（§3.3）で十分であり、DAC側のドリフト吸収は録音用途では問題にならないことを明記する。

---

## 出典一覧

### SRT
- [SRT API Socket Options (Haivision公式)](https://raw.githubusercontent.com/Haivision/srt/master/docs/API/API-socket-options.md)
- [IETF Internet-Draft: draft-sharabayko-srt](https://datatracker.ietf.org/doc/html/draft-sharabayko-srt)
- [ffmpeg libsrt.c (公式ソース, Debianミラー)](https://sources.debian.org/src/ffmpeg/7%3A8.1-3/libavformat/libsrt.c)
- [SRT cookbook: ffmpeg/srt-live-transmit連携例](https://srtlab.github.io/srt-cookbook/apps/ffmpeg.html)
- [srt-live-transmit manpage (Debian)](https://manpages.debian.org/testing/srt-tools/srt-live-transmit.1)
- [GStreamer srtsink](https://gstreamer.freedesktop.org/documentation/srt/srtsink.html) / [srtsrc](https://gstreamer.freedesktop.org/documentation/srt/srtsrc.html)
- [SRT latency 設定の実務解説 (wmspanel blog)](https://blog.wmspanel.com/2019/06/srt-latency-maxbw-efficient-usage.html)（二次情報、参考値のみ）

### RIST / FEC規格
- [RIST性能評価論文 (Cobalt Digital)](https://www.cobaltdigital.com/sites/default/files/A%20Performance%20Measurement%20Study%20of%20the%20RIST%20Protocol.pdf)
- [VSF TR-06-1 (RIST Simple Profile, 2020)](https://potato.vsf.tv/download/technical_recommendations/VSF_TR-06-1_2020_06_25.pdf)
- [RFC 8627: RTP Payload Format for Flexible FEC](https://www.rfc-editor.org/rfc/rfc8627)
- [RFC 8681: Sliding Window RLC FEC Schemes](https://www.rfc-editor.org/rfc/rfc8681)
- [RFC 6816: LDPC-Staircase FEC for FECFRAME](https://www.rfc-editor.org/rfc/rfc6816)
- [RFC 6330: RaptorQ FEC Scheme](https://www.rfc-editor.org/rfc/rfc6330)

### QUIC
- [RFC 9221: An Unreliable Datagram Extension to QUIC](https://www.rfc-editor.org/rfc/rfc9221)

### Roc Toolkit / OpenFEC
- [roc-streaming/roc-toolkit (GitHub, MPL-2.0)](https://github.com/roc-streaming/roc-toolkit)
- [OpenFEC: Patent and licence considerations](https://openfec.inrialpes.fr/patents.html)
- [OpenFEC FAQ](https://openfec.inrialpes.fr/faq.html)
- [Debian openfec copyright file](https://tracker.debian.org/media/packages/o/openfec/copyright-1.4.2.12dfsg-1)

### KCP / AOO
- [skywind3000/kcp README](https://github.com/skywind3000/kcp/blob/1.7/README.en.md)
- [essej/aoo (GitHub)](https://github.com/essej/aoo)

### RaptorQ実装
- [OpenRQ (GitHub)](https://github.com/hwbehrens/OpenRQ)
- [libRaptorQ (GitHub)](https://github.com/PhyllisH/libRaptorQ)

### JackTrip（2026-12-16時点、mainブランチ直接確認）
- [JackTrip NetworkProtocol.md](https://raw.githubusercontent.com/jacktrip/jacktrip/main/docs/Documentation/NetworkProtocol.md)
- [AudioInterface.h（samplingRateT enum、SR22〜SR192+UNDEF、384kHz未対応を再確認）](https://raw.githubusercontent.com/jacktrip/jacktrip/main/src/AudioInterface.h)
- [AudioInterface.cpp（getSampleRateType、`19200`タイポが2026-12-16時点でも未修正であることを確認）](https://raw.githubusercontent.com/jacktrip/jacktrip/main/src/AudioInterface.cpp)
- [JitterBuffer.cpp（bufstrategy 0/1/2の実装を直接確認。ドキュメント記載の3/4は現main未実装）](https://raw.githubusercontent.com/jacktrip/jacktrip/main/src/JitterBuffer.cpp)
- [JackTrip GitHub Releases API（最新 v3.0.1、2026-08-30公開）](https://api.github.com/repos/jacktrip/jacktrip/releases)
- [RFC 7198: Duplicating RTP Streams](https://www.rfc-editor.org/info/rfc7198/)

### クロックドリフト（Dante / zita-njbridge / SonoBus）
- [Audinate: Clock Synchronization (Dante Controller User Guide)](https://dev.audinate.com/GA/dante-controller/userguide/webhelp/content/clock_synchronization.htm)
- [Audinate: How does Dante clocking work?](https://www.audinate.com/learning/faqs/how-does-dante-clocking-work)
- [Shure: Dante and AES clocking in depth](https://service.shure.com/articles/en_US/Knowledge/dante-and-aes-clocking-in-depth)（二次情報、PTPバージョンの裏取りに使用）
- [zita-njbridge 公開アナウンス (linux-audio-dev ML, Fons Adriaensen)](https://lists.linuxaudio.org/pipermail/linux-audio-dev/2014-August/035098.html)
- [essej/sonobus (GitHub)](https://github.com/essej/sonobus)
- [SonoBus ユーザーフォーラム（ジッタバッファのドリフト報告、二次情報）](https://groups.google.com/g/sonobus-users/c/OhQzEqFomT8)

---

## 未確認・要継続調査

- JackTripの`--bufstrategy`が3/4をどのバージョン/ブランチで実装しているか（mainとCLIヘルプ記載の不整合）
- AOOのresend機構の具体的な追加遅延・帯域上乗せの数値
- RaptorQを連続音声ストリームにリアルタイム適用した先行事例・実測値
- OpenFEC/OpenRQ/libRaptorQの正式ライセンス全文を自プロジェクトへ組み込む際の法務確認（CeCILL-C/CeCILL/研究用途限定の注記がある）
- 既存の「音声ビット一致エンドツーエンド検証ツール」の有無（本調査では確認できず、提案ベースにとどまる）
