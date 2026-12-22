# R8: ライセンスの事実確認、SRT で 3 人以上をつなぐ手段、受信側の足し合わせ (2026-12-22)

調査日: 2026-12-22。ライセンスの本文、公式の文書、ソースコードを開いて確かめた内容です。きっかけは 3 つ。ライセンスを決めること、「データロスなし」を保ったまま 3 人以上で話す組み方を決めること、受信側で複数の流れを 1 つの機器に出す手段を探すこと。

- 判定の意味: 「確認」は出典を開いて確かめた。「一部」は確かめたが、条件つきか、確かめていない部分が残る。「未確認」は出典を開けなかった
- この調査では、何も動かしていない。動かして確かめた結果は P1 の結果 8 にある
- ライセンスの節は、調べたあとに、出典を開き直して裏取りした。表はその結果を反映してある
- 法律の助言ではない

## 1. ライセンス

| # | 内容 | 判定 | 出典 |
|---|---|---|---|
| L1 | AGPL-3.0 は、取り込んで作った改変版を配るとき、作品の全体を同じライセンスで渡すことを求める (§5(c))。対象は取り込んだ部分だけではない。GPL-3.0 の §5(c) も同じ | 確認 | https://www.gnu.org/licenses/agpl-3.0.txt |
| L2 | AGPL-3.0 §13 は、改変版をネットワーク越しに使わせる場合にも、その利用者がソースを入手できるようにすることを求める。対象は、改変版がネットワーク越しの対話に対応している場合。GPL-3.0 に同じ条項が無いことは、本文の全体では照合していない | 一部 | 同上 |
| L3 | 別のプログラムとして同じ媒体に入れるだけの場合や、パイプ・ソケット・コマンドライン引数で別プロセスとして呼ぶだけの場合は、通常は 1 つのプログラムとは扱われず、呼ぶ側に AGPL や GPL は及ばない。複雑な内部データ構造をやり取りするほど密に結びつく場合は、1 つのプログラムと見なされうる | 一部 | https://www.gnu.org/licenses/gpl-faq.html (AGPL-3.0 §5 の aggregate の文も確認) |
| L4 | MPL-2.0 はファイル単位のコピーレフト。MPL のファイルと、その改変 (MPL のコードを含む新しいファイルも) を配るときは、そのソースを MPL で渡す。同じ製品のほかのファイルは、別の条件にできる (§3.3) | 確認 | https://www.mozilla.org/en-US/MPL/2.0/ |
| L5 | MPL-2.0 に、ネットワーク越しに使わせるだけで公開の義務が生じる条項は無い。義務は配ったときに生じる (FAQ Q17)。本文の全体を逐語で照合してはいない | 一部 | https://www.mozilla.org/en-US/MPL/2.0/FAQ/ |
| L6 | LGPL-3.0 は、ライブラリ本体とその改変の公開を求める。ライブラリを使うだけの側は別の条件で配れるが、利用の告知、ライセンス本文の添付、利用者がライブラリを差し替えて結合し直せる手段の提供が要る。ライブラリ部分の改変や、そのためのリバースエンジニアリングを禁じる条件は付けられない (§4) | 一部 | https://www.gnu.org/licenses/lgpl-3.0.html |
| L7 | Apache-2.0 は、改変したソースの公開を求めない。求めるのは、変更したことの明示と、表示の保持。特許の許諾があり、特許訴訟を起こすと許諾が終わる。FSF の見解では、GPLv3 とは両立し、GPLv2 のみのソフトとは両立しない。MIT の本文は開けなかった | 一部 (MIT は未確認) | https://www.apache.org/licenses/GPL-compatibility.html |
| L8 | 確かめた範囲 (GPL、AGPL、MPL、Apache) では、どのライセンスも、変更を元のプロジェクトへ送ることまでは義務にしていない。コピーレフトが求めるのは、受け取った人にソースを渡すこと。GPL と MPL では、配らない自分用の改変は公開しなくてよい。AGPL は §13 があるので、ネットワーク越しに使わせる場合は公開が要る | 一部 | https://www.gnu.org/licenses/gpl-faq.html |
| L9 | 著作権者は、今後の版を別のライセンスで出せる (複数のライセンスを並べて出すこともできる)。すでに AGPL で渡した版の許諾は、条件が守られる限り取り消せない (§2)。「外部の貢献を受けたあとは、貢献者の同意が要る」は一般論で、今回の出典では確かめていない | 確認 | https://www.gnu.org/licenses/agpl-3.0.txt |
| L10 | MPL-2.0 の標準の当て方は、LICENSE に本文を置き、各ソースファイルの先頭に Exhibit A の告知文を入れること。入れにくいファイルは、同じディレクトリの LICENSE などに置いてもよい (FAQ Q22) | 確認 | https://www.mozilla.org/en-US/MPL/2.0/FAQ/ |
| L11 | 依存するソフトのライセンス: SRT は MPL-2.0、JackTrip は MIT (Classic モードの GUI は GPL)、FFmpeg は LGPL-2.1 以降 (GPL の部品を有効にすると全体が GPL)、WavPack は BSD-3-Clause | 確認 | 各プロジェクトの LICENSE、https://ffmpeg.org/legal.html |
| L12 | MPL-2.0 のコードは、GPL-2.0・LGPL-2.1・AGPL-3.0 (とそれ以降) のコードと 1 つの製品にまとめられ、その条件でも配れる (§3.3)。Exhibit B の告知を付けたファイルは、この扱いの対象外 | 確認 | https://www.mozilla.org/en-US/MPL/2.0/ |

読み取れること:

- 「取り込んだ部分と、その改良だけを公開してもらう」に当たるのは MPL-2.0 (ファイル単位)。AGPL-3.0 と GPL-3.0 は、取り込んで作った作品の全体に及ぶ
- 改良を元のプロジェクトへ送ることを義務にできるライセンスは、確かめた範囲には無い。コピーレフトは「配るなら (AGPL は、ネットワーク越しに使わせる場合も) ソースを渡す」ことを求めるので、改良が公開され、元のプロジェクトが取り込める状態になる。送ってもらうことそのものは、お願いとして書く
- このリポジトリの道具は、SRT・JackTrip・FFmpeg を別プロセスとして呼び出すだけなので、そのあいだは、それらのライセンスが、このリポジトリのライセンスの選び方を縛ることは通常ない (L3)。GPL の部品 (たとえば §3 の jack-stdio) のコードを取り込んで使うことになれば、話が変わる
- このリポジトリの中身は Python と bash のスクリプトなので、配ることとソースを渡すことが同時に起きる
- ライセンスを変えるなら、外部の貢献を受ける前のほうが手間が小さい (L9 の一般論)

## 2. SRT で 3 人以上をつなぐ

| # | 内容 | 判定 | 出典 |
|---|---|---|---|
| S1 | SRT の接続は 1 対 1。listener は複数の caller を受けられるが、相手ごとに別の接続になる | 確認 | https://github.com/Haivision/srt/blob/master/docs/API/API.md 、同 docs/apps/srt-live-transmit.md |
| S2 | srt-live-transmit は入力 1 つ・出力 1 つ。1 つの入力を複数の相手へ配る指定は文書に無い。listener は、最初の接続のあと新しい接続を受けない | 確認 (文書) | https://github.com/Haivision/srt/blob/master/docs/apps/srt-live-transmit.md |
| S3 | ffmpeg の tee は、1 つの入力を複数の出力へ同時に流せる。`onfail=ignore` で 1 つの出力の失敗を無視して続けられ、`use_fifo=1` で出力ごとに別スレッドになる。失敗ではなく遅れた出力があるときに、ほかが止まらないかは、文書からは分からない | 確認 (文書) | https://ffmpeg.org/ffmpeg-formats.html |
| S4 | ffmpeg の SRT の listener は、接続を 1 つ受けたら待ち受けを閉じる。1 つの ffmpeg に複数の caller はつなげない | 確認 (ソース) | https://github.com/FFmpeg/FFmpeg/blob/master/libavformat/libsrt.c |
| S5 | 中継サーバーの MediaMTX は、SRT の入出力とも MPEG-TS が前提で、中身を解析して組み立て直す。PCM をそのまま通せない。MIT で、更新は続いている | 確認 (ソース) | https://github.com/bluenviron/mediamtx |
| S6 | 中継サーバーの srtrelay (voc) は、受け取ったデータを、中身を見ずに購読者へ転送する作りに見える。MPEG-TS の検査は、同期の機能を有効にしたときだけ。MIT。PCM がパケットの区切りごと通るかは、動かしていない | 一部 | https://github.com/voc/srtrelay |
| S7 | SRT Live Server は MPEG-TS のみで、更新は 2020 年で止まっている。SRS は、文書も例も MPEG-TS で、PCM を通せるかはソースで確かめていない | 確認 / 一部 | https://github.com/Edward-Wu/srt-live-server 、https://ossrs.io/ |
| S8 | datarhei/gosrt は Go の SRT ライブラリ (MIT)。小さな中継を自作するときの土台になりうる。rendezvous と bonding は未実装 | 一部 | https://github.com/datarhei/gosrt |
| S9 | rendezvous は、両者が同時に、同じ番号のポートどうしでつなぐ方式。1 対 1 のみ。NAT が外向きのポートを書き換えないことが前提になる。ポートを書き換える NAT (対称 NAT) でつなぐ仕組みは、文書に見当たらない。Haivision の該当ページは開けなかった | 一部 | https://github.com/Haivision/srt/blob/master/docs/features/handshake.md |
| S10 | streamid を使うと、1 つの待ち受けポートに複数の流れを集め、受ける側が見分けられる (最大 512 文字)。振り分けるかどうかは受ける側のソフトしだいで、srt-live-transmit と ffmpeg は振り分けない | 確認 | https://github.com/Haivision/srt/blob/master/docs/features/access-control.md |
| S11 | SRT のグループ (bonding) は、同じ相手への複数の回線を束ねるためのもの。別々の相手へ配る用途には使えない | 確認 | https://github.com/Haivision/srt/blob/master/docs/features/socket-groups.md |
| S12 | SRT のライブモードの 1 パケットの中身は、既定で 1316 バイト、最大 1456 バイト。ffmpeg の `payload_size` は、MPEG-TS 以外なら 1456 まで指定できる | 確認 | https://github.com/Haivision/srt/blob/master/docs/API/API.md |
| S13 | 非圧縮の PCM を、複数人で SRT 越しにやり取りする既製のソフトは見つからなかった (検索 1 回の範囲)。低遅延の多人数の PCM は、JackTrip などが UDP で行っている | 一部 | — |

読み取れること:

- 3 人以上は、接続を人数ぶん張ることになる。全員が直接つなぐ形では、参加者ごとに、送る接続が「人数 − 1」本、受ける接続が「人数 − 1」本。受ける側は、相手ごとにポート (とプロセス) を分ける
- 1 人の音を複数の相手へ同時に出す道具の候補は、ffmpeg の tee。相手ごとに送信のプロセスを分ける手もある (P1 の結果 8 のリグはこの形)
- 中継をはさむ形で、PCM をそのまま通せそうな既存の候補は srtrelay だけ。MPEG-TS が前提の中継は使えない
- WAV のヘッダは流れの先頭にしか無いので、途中から参加する人は受け取れない。途中参加のある場面では、ヘッダの無い PCM を流し、レートなどは事前に合わせておくほうが扱いやすい (推測)

## 3. 受信側の足し合わせと、機器の入出力

| # | 内容 | 判定 | 出典 |
|---|---|---|---|
| M1 | mpv は、`--external-files` と `--lavfi-complex` で、複数の音声を amix に入れて同時に再生できる (公式の文書に例がある)。srt:// も ffmpeg 経由で開ける。ライブの srt:// を 3 本以上開いて、1 本が途切れても再生が続くかは、確かめていない | 確認 (文書とソース) | https://github.com/mpv-player/mpv/blob/master/DOCS/man/options.rst |
| M2 | mpv の排他出力 (`--audio-exclusive`) は、Windows の WASAPI などで効く。ASIO の出力は無い。機器が受け付けないレートのときは、mpv がレートを変換して鳴らす。WASAPI 排他で順に試すレートの一覧は 384000 までで、768kHz は、機器が要求どおりに受け付けたときだけ、変換なしで出る。実際の出力レートは `-v` のログで確かめる | 確認 (文書とソース) | 同上、https://github.com/mpv-player/mpv/blob/master/audio/out/ao_wasapi_utils.c |
| M3 | ffmpeg の amix は、`normalize=0` を指定すると、音量を下げずに足すだけにできる。扱うのは float。入力が終了ではなく止まったとき (ネットワークの途切れ) の動きは、文書に無い | 確認 / 一部 | https://ffmpeg.org/ffmpeg-filters.html |
| M4 | ffmpeg の音声の出力デバイスは、Linux の alsa と pulse など。Windows 向けの音声出力と、WASAPI の入出力は無い。JACK は入力だけ | 確認 (ソース) | https://github.com/FFmpeg/FFmpeg/blob/master/libavdevice/alldevices.c |
| M5 | jack-stdio (jack-stdin、jack-stdout) は、パイプと JACK のポートをつなぐ。float32 を選べ、レートは JACK のサーバーに従う。GPL-2.0 で、最終更新は 2020 年。Windows で動くかは確かめていない | 確認 (ソース) / 未確認 | https://github.com/x42/jack-stdio |
| M6 | JACK2 は、Windows では PortAudio 経由で ASIO を使える。768kHz を通せるか、配布物で ASIO が有効かは確かめていない | 一部 | https://github.com/jackaudio/jack2 |
| M7 | Windows で、機器の音を共有ミキサーを通さずにパイプへ出す既存の道具は、調べた範囲 (FFmpeg、SoX、JACK) では確認できなかった。ffmpeg の dshow がどの経路を使うかは不明。SoX の文書は開けなかった | 未確認 | — |
| M8 | mpv にも jack-stdio にも、送る側の時計に合わせてレートを調整する仕組みは見当たらない。mpv は、バッファが尽きると再生を止めてためなおす。jack-stdin は、足りなければ無音を出し、あふれれば読み込みを止める | 一部 (文書とソースを読んだ範囲) | 同上 |

読み取れること:

- 受信側で複数の流れを足し合わせる手堅い案は、流れごとに受信のプロセスを分けて JACK に流し込み、足し合わせを JACK に任せる形。1 人の流れが途切れても、ほかに影響しにくい。JACK が、同じポートにつないだ複数の音を足し合わせることは、今回は出典で確かめていない。mpv 1 つで amix を使う形は、流れが途切れたときの動きが分かっていない
- Windows の取り込みの側が、いちばん手段が乏しい。候補は、JACK2 と ASIO の組み合わせか、小さな専用の道具
- 足し合わせと再生は、トランスポートの出口のあとの話で、ビット一致の対象ではない (要件 §2.1)。人ごとに機器の時計が違うので、長く話すあいだのずれを吸収する手段が、足し合わせの側に要る

## 4. 確かめられなかったこと

- MIT の本文で、改変したソースの公開を求めないこと (配布元のページを開けなかった)
- 外部の貢献を受けたあとにライセンスを変えるとき、貢献者の同意が要るか
- srtrelay が、PCM をパケットの区切りごと通すか。受信バッファの大きさの設定 (1456 バイト以上が要るか) と合わせて、動かして確かめる必要がある
- ffmpeg の tee で、1 つの SRT の出力が遅れたときに、ほかの出力が止まらないか
- SRT のライブモードが、送る側の 1 回ぶんの区切りを、受ける側でも保つことの明記 (文書に見当たらなかった。手元のリグでは、欠落はいつも送った 1024 バイトのブロック単位で起きていて、区切りは保たれているように見える。P1)
- rendezvous が、どの種類の NAT で使えるか (Haivision の該当ページを開けなかった)
- mpv で、ライブの srt:// を 3 本以上足し合わせたとき、1 本が途切れても続くか
- 768kHz を、WASAPI 排他・ALSA の hw 直指定・JACK (ASIO) が、機器の側で実際に受け付けるか
- Windows で、機器の音を共有ミキサーを通さずにパイプへ出す既存の道具があるか (PortAudio を使う小さな道具は調べていない)
