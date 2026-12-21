# R1: 機材・OS・オーディオ API の上限 (768kHz/32bit float を実機で入出力できるか)

調査日: 2026-12-16 (Web 検索ベース。一次情報優先、取れない箇所は「有力」「未確認」と明記)

---

## 1. 768kHz (705.6kHz) で録音 (ADC) できる市販機器 / 768kHz 超の PCM 対応機器

### 1.1 録音 (ADC) まで 768kHz に対応する市販インターフェース

| 型番 | 最大サンプルレート | ビット深度 | 接続 | 概算価格 | confidence |
|---|---|---|---|---|---|
| RME ADI-2 Pro FS R (Black Edition) | 768 kHz (PCM, ADC 2ch/DAC 4ch) | 32bit (内部) | USB2.0 (UAC2 Class Compliant), AES/EBU, SPDIF, ADAT光 | 米国実勢 $2,000台後半〜 (要確認) | 有力 (メーカー公式サイト記載) |
| RME ADI-2/4 Pro SE | 768 kHz (2in/4out) | 24/32bit表記混在 (販売ページは「24 Bit/768 kHz」表記あり) | USB, AES/EBU, SPDIF | 実勢 $1,999〜2,999 (小売によりばらつき大) | 有力 |
| RME ADI-2/4 Pro EX | 768 kHz (PCM) | — | USB, AES/EBU, SPDIF | 要確認 | 有力 |

- RME 公式サイト (rme-audio.de) の ADI-2 Pro FS BE 製品ページを WebFetch で確認し、「The 4-channel AD-converter, supporting 768 kHz sample rate and DSD recording」との記載を確認した (確定、一次情報)。DAC 側は PCM 768kHz に加え、ダイレクト DSD256 (11.2MHz) 再生にも対応。
- 価格は小売店(B&H、Thomann、Vintage King、Bloom Audio、Moon Audio等)でブレが大きく、セール有無・地域(USD/AUD混在)で $1,999〜$4,199 相当まで分散しているため、確定値としては示せない(未確認、要メーカー公式価格確認)。

### 1.2 「再生(DAC)だけ768kHz」で、録音(ADC)は768kHz未満の製品の区別

- 一般的な民生オーディオ機器 (単体DAC) では「PCM 768kHz, DSD512対応」を謳う製品が多数あるが、それらの多くは**DAC専用**(ADCを持たない)。今回の検索では具体的な型番までは特定できなかった(未確認)。ユーザー側の目的(通信/配信での入出力)では、ADC側の768kHz対応が律速になる点に注意。
- RME ADI-2 Pro FS 系は ADC/DAC 双方が768kHz対応する数少ない「録音まで768kHz」の実例として確認できた。

### 1.3 768kHzを超えるPCM (1.536MHzなど) に対応する機器

- **Amanero Combo768**: USB-I2S/DSDブリッジ基板(DIY DAC向け)で、公式スペックに「PCM sampling frequencies range from 44.1kHz to 1536kHz」との記載があることを検索結果から確認(有力、製品ページ記載。一次情報は未フェッチ)。ただしこれは **USB→I2S変換基板**であり、ADC(録音)ではない。また「最大サンプルレートを192/384/768kHzに制限できる」設定もあるとのこと。
- チップレベルでは AK4137 (AKM製サンプルレートコンバータ) が入力レンジ 8kHz〜768kHz 対応。768kHzを超えるPCM ADC/DACチップは今回の検索では確認できなかった。
- 結論: **768kHzを超えるPCM (1.536MHz等) に対応する「録音可能な」市販ADC/オーディオインターフェースは、今回の調査では確認できなかった**(未確認)。1.536MHzはUSB-I2Sブリッジチップレベルでの対応例はあるが、録音用途のマイクロホン/ライン入力ADCとして市販されている実例は見つからず。

---

## 2. 32bit float ネイティブ出力の ADC/レコーダー/IF の最大サンプルレート

| 機種 | 最大サンプルレート (SDカード録音) | 最大サンプルレート (USBオーディオIF モード) | 32bit float | confidence |
|---|---|---|---|---|
| Zoom F8n Pro | 192 kHz | 44.1/48/88.2/96 kHz (USB UAC) | 対応 (SD録音・USBとも) | 有力 (B&H/Zoom公式スペックシート) |
| Zoom UAC-232 | — (USBオーディオIF専用機) | 44.1/48/88.2/96/176.4/192 kHz | 対応 (32bit float / 24bit整数選択式) | 有力 (Zoom公式・B&H) |
| Sound Devices MixPre-3 II/6 II/10 II | 192 kHz (SD録音) | 44.1〜96 kHz (USB) | 対応 | 有力 (Sound Devices公式スペックシート) |

- **「768kHzかつ32bit float」を機器単体で満たす市販品は、今回の調査では確認できなかった**。32bit float録音機器(Zoom Fシリーズ、UAC-232、Sound Devices MixPre系)は軒並り最大192kHzどまりで、768kHz対応機器(RME ADI-2 Pro系)は32bit float出力を前面に謳っていない(内部処理ビット幅は32bit相当だが「32bit float WAV書き出し」を特徴とする製品ではない)。
- 両条件 (768kHz ∧ 32bit float) を同時に満たす機器が市場にない状況は、調査時点(2026-12)でも変わっていないと見られる(有力)。

### 2.1 768kHz/32bit整数 → float32 変換で情報が欠ける条件

- IEEE754 単精度 float (float32) の仮数部は23bit明示 + 隠れビット1bit = 実質24bit精度。整数値は **2^24 (16,777,216) まで誤差なく正確に表現可能**。
- 多くの768kHz対応ADC (RME ADI-2 Pro FS等) の実効分解能(SNR/ダイナミックレンジ)は24bit前後 (120dB程度) であり、**量子化された整数値が24bit以内に収まっている限りはfloat32への変換で情報欠落は生じない**。
- 情報が欠けるのは、ADCが「32bit整数」として出力され、かつ下位ビットに意味のある情報(真の32bit分解能、約192dB相当のダイナミックレンジ)が乗っている場合。現実のアナログADCでそこまでの実効分解能を持つものは存在しない(自己雑音・アナログ回路の限界から実効値はせいぜい20〜24bit相当)ため、**実務上は「32bit整数→float32」変換での実害はほぼ無い**と考えられる(有力な推測。ただし32bit float録音方式(Zoom Fシリーズ等)は複数のADCを異なるゲインで並列動作させてリニアに合成する手法のため、整数32bitとは成立過程が異なる点に注意)。

---

## 3. USB Audio Class 2 / 3 のサンプルレート上限

- **USB Audio Class 2.0 (UAC2)**: 仕様書自体に「このサンプルレートまで」という単一の数値上限は規定されていない。制約は **USB High-Speedのアイソクロナス転送帯域** (高帯域アイソクロナスエンドポイントで最大 3072 bytes / 125µs マイクロフレーム, Apple Technical Note TN3190参照) から導かれる。チャンネル数・ビット深度との兼ね合いでレート上限が決まる実装依存の値。
  - 例: 32bit, 2ch (8 bytes/frame) の場合、3072/8 = 384フレーム/125µs → 384×8000 = 3,072,000 Hzまで理論上可能だが、実装上はASIC/XMOS等のクロック・DSP制約で 384kHz〜768kHz程度に収まる製品が多い。
  - 実例として、XMOSのFAQでは 192kHz/32bit/非同期で1024byteパケット中10ch分しか入らない計算例が示されており、チャンネル数×ビット深度×レートの積がボトルネックになることが分かる(有力)。
- **USB Audio Class 3.0 (UAC3)**: 仕様書 (usb.org, IEC 62680-1-5/1-7) のサンプルレート上限を直接確認できなかった(未確認)。UAC3はUAC2よりも高帯域・低レイテンシ設計(SuperSpeed/SuperSpeed+対応)だが、具体的な「Hz上限」の明文規定は検索結果からは特定できず。USB-IF公式のAudio3.0仕様書本体を直接読む必要がある(次段階の調査候補)。
- 実務上は「USB Audio Classの規格上限」よりも、**個々のチップ(XMOS, Amanero, Realtek等)の実装上限**がボトルネックになるケースが大半(有力)。

---

## 4. Windows: WASAPI / ASIO の768kHz対応

- **WASAPI共有モード**: 既定フォーマットは「コントロールパネル > サウンド > デバイスのプロパティ > 詳細設定」で選択するデバイスごとの既定値(レジストリにドライバのINFが書き込む)。共有モードは全アプリ間でAudio Engineが1つのフォーマットにミキシングするため、**デバイスの既定フォーマットとして768kHzを設定できるかはドライバ次第**。Windows Audio Engineは内部的にfloat変換を行う(Microsoft公式ドキュメント "Device Formats" に記載)。
- **WASAPI排他モード**: ミキサーをバイパスしてアプリが直接デバイスを掴む。デバイスとドライバが768kHzを公開していれば理論上可能。ただしフォーラム報告(Roon Community)では「ベンダー専用ドライバを使わず標準UAC2ドライバの場合は384kHzが上限になった」という実例があり(有力、ユーザー報告ベース)、**汎用USBオーディオドライバでは768kHz未満に制限されるケースがある**。
- **ASIO**: ドライバが768kHzを公開していれば対応可能。ただし Audacity公式フォーラムの報告(未確認、ユーザー投稿)では「RME ADI-2 Pro FS (768kHz対応機種) でもASIOコントロールパネルとAudacity双方で設定すると384kHzに落ちる」という既知の制限が報告されている。これはアプリ側(Audacity)のASIO実装の制約である可能性が高く、デバイス自体の768kHz対応とは別問題(有力)。
- 結論: **Windows上で768kHz入出力を行うには、ベンダー専用ドライバ(ASIOまたは専用WDM)経由が前提で、かつアプリケーション側(DAW等)が768kHzをサポートしている必要がある**。標準UAC2クラスドライバやアプリの実装次第で384kHzに制限される既知の事例が複数ある。

---

## 5. Linux: ALSA / snd-usb-audio / PipeWire / JACK2 の768kHz対応

- **ALSA**: カーネルのPCMレート定義に `705600`/`768000` (ビットフラグ) が追加されたのは比較的新しい変更。
  - 2021年4月、Shengjiu Wang (NXP) が「ALSA: pcm: Add support for 705.6KHz and 768KHz sample rate」パッチを投稿(lkml記録で確認)。
  - 2024年4月、Pavel Hofmanが再提案し、aloop(ループバックドライバ)の上限も768kHzへ引き上げるパッチ、Jaroslav Kysela (ALSAメンテナ)が「for-nextブランチに取り込んだ」旨返信(有力、マージされたと見られるが、具体的なマージ先カーネルバージョンの確定には至らず)。
  - 2024年6月〜9月、Jerome Brunetによる「ALSA: pcm: add more sample rate definitions」でレート定義のビット配置が再編され、Takashi Iwaiがコミット(090624b7dc83)。Takashi Iwaiによる追加のFixesパッチも存在。
  - **結論: 705.6kHz/768kHzのレート定義自体は2021年のパッチ以降、段階的にALSAコアへ追加・整理されてきており、2024年時点のLinuxカーネルでは定義が存在する(有力)。ただし「何年の何バージョンから」の確定(マージコミットの正確なタグ)は今回の検索だけでは特定できなかった(未確認)。実運用では `cat /proc/asound/cardX/streamX` やハードウェアのUSB記述子に依存する。**
- **snd-usb-audio**: USBオーディオクラスドライバ。デバイスが公開するレート記述子に従う。ALSAコア側にレート定義がないと、デバイスが768kHzを公開していても上位層で扱えない制約があったため、上記パッチ群の意義が大きい。
- **PipeWire**: ハードな上限についての公式記述は見つからず。`pipewire.conf`の`default.clock.rate`/`default.clock.allowed-rates`で768000を設定している実例(KDE Bugzilla #498198、WirePlumberのissue)が複数確認でき、**デバイスが対応していれば768kHzの指定は可能**(有力)。ただしUIバグ(アイコン表示)や、allowed-ratesが効かずdefault.clock.rateしか反映されない等の不具合報告が複数ある(有力、既知の不安定要素)。
- **JACK2**: JACK自体に明文化されたレート上限はなく、ALSAバックエンド経由でハードウェアが対応する最も近いレートを使う。「JACKがALSAに要求したレートと実際のレートが異なっても警告を出さない」という既知の挙動報告あり(有力、ユーザー報告ベース。公式ドキュメントでの明記は未確認)。

---

## 6. macOS CoreAudioの768kHz対応

- Appleの公式サポート文書では「Mac内蔵DACは最大96kHzまで」「光出力で176.4/192kHzまで(旧機種)」との記載のみで、768kHzに関する公式な明記は見つからなかった。
- CoreAudioのAPI自体(AudioStreamBasicDescription等)はサンプルレートをDouble型で保持するため、**数値としての768kHz自体に技術的な上限はAPIレベルでは存在しない**(有力な推測)。実際にどのレートが使えるかはオーディオデバイスドライバが`kAudioStreamPropertyAvailablePhysicalFormats`等で公開する範囲に依存する。
- Audirvanaコミュニティのユーザー投稿で「Macは USB 経由で768kHzまでPCM送出している」との報告があるが、これはユーザー体験談であり、Apple公式の仕様文書での裏付けは取れなかった(未確認)。
- 結論: **macOS/CoreAudio自体に768kHzを禁止するハードリミットがあるという一次情報は見つからなかった。対応可否は接続する外部オーディオIFのドライバ(多くはUAC2クラスコンプライアントまたはベンダードライバ)次第**(有力)。

---

## 7. ビットパーフェクトな入出力に必要な条件

- **Windows**: WASAPI**排他モード** または **ASIO** を使い、Windowsのミキサー(共有モードのオーディオエンジン、リサンプラー込み)を経由しないこと。共有モードはデバイスの既定フォーマットに関わらずAudio Engineが内部的にfloat変換・ミキシングを行うため、ビットパーフェクトは保証されない(Microsoft公式ドキュメントで共有モードの内部float変換に言及あり)。
- **Linux/ALSA**: `hw:` デバイス直指定でアプリのフォーマット/レートをハードウェアと完全一致させる。`dmix`(ソフトウェアミキサー)や`plughw`(自動フォーマット変換)を経由するとリサンプリング・ビット変換が入りビットパーフェクトではなくなる(Kevin Boone氏の技術解説記事、複数のフォーラム情報から確認。有力)。
- **macOS**: Audio MIDI Setup でデバイス側のネイティブレート/ビット深度に一致させ、CoreAudioのミキサー(複数アプリ混合)を避ける必要がある。多くの場合、単一アプリの排他的ストリームか、専用ドライバのダイレクトモードが必要(有力)。
- 共通して言えるのは「OSの共有ミキサー層(リサンプラー、フォーマット変換)をバイパスする経路を選ぶこと」が条件。

---

## 8. 参考: Realtek ALC4082 (ユーザーPCのオンボード) の最大レート

- ALC4082そのもののデータシートは今回の検索では見つからず(未確認)。
- 近縁チップの情報から類推: ALC4042のデータシート記載では「USB経由で最大32bit/384kHzまで対応」。MSI公式FAQでは「Z690マザーボードで32bit/384kHzはフロントパネル接続時のみ選択可能、リアパネル接続では32bit/192kHzが上限」との記載(有力、メーカーFAQ)。
- ALC4082はALC4080系(USB内蔵コントローラ付きマルチチャンネルUSBオーディオコーデック)の後継/同世代チップと見られ、**最大384kHz程度が現実的な上限であり、768kHzには到達しない**と推測される(有力な推測。正確な型番のデータシートでの裏取りはできていないため確定ではない)。
- **結論**: ユーザーPCのオンボードRealtek ALC4082は、768kHz入出力の要件を満たさない可能性が高い(有力)。768kHz検証には外部ADC/IF (RME ADI-2 Pro系等) が別途必要になる。

---

## まとめ・段階ごとの実機検証可能性 (implications)

| 目標レート | 実機で検証するために最低限必要なもの | 根拠・備考 |
|---|---|---|
| 192kHz | ALC4082オンボード(未確認だが有力に対応)、または市販USBオーディオIF全般(Zoom F8n Pro, MixPre II, UAC-232等)で容易に到達可能 | 民生機器のデファクト上限帯 |
| 384kHz | ALC4042系データシートの実例で確認(384kHzまでUSB対応)。ALC4082も同程度と推測 | オンボードで検証できる可能性あり(要実機確認) |
| 768kHz | RME ADI-2 Pro FS / ADI-2/4 Pro SE・EX 等、768kHz対応を明記した専用オーディオIFが必須。かつWindowsはASIOまたはWASAPI排他モード、LinuxはALSA hw直指定、macOSはCoreAudio直結で、OSのミキサー層をバイパスする設定が必要 | オンボードコーデックでは到達不可と推測される |
| 768kHz超 (1.536MHz等) | 録音用途としての市販ADC製品は確認できず。USB-I2Sブリッジ(Amanero Combo768)はDIY DAC向けで受信側(再生)の対応例のみ | 現状、実機検証の対象外と考えるのが妥当 |

- 768kHz/32bit floatを「機器単体」で満たす製品は見当たらず、768kHz対応ADC(RME等、内部32bit処理だが"32bit float WAV書き出し"を謳う製品ではない)と、32bit floatネイティブ記録機(Zoom F/UAC-232、Sound Devices、いずれも最大192kHz)の両方を揃えても、実際の入出力経路では**整数/float変換やOS層での制約**を別途検証する必要がある。
- JackTrip(現行プロジェクトで実績のある384kHz)がサンプルレートを列挙型で送る実装である点を踏まえると、768kHzへ対応を広げる場合はJackTrip側のプロトコル拡張(列挙型の拡張、または別のトランスポート層採用)が前提になる。これは本調査の範囲外(トランスポート層は別テーマ)。

## open_questions (未確認のまま残った点)

1. USB Audio Class 3.0仕様書本体 (usb.org公式PDF) でのサンプルレート上限の明文規定は未確認(usb.orgの該当PDFを直接読む必要あり)。
2. ALSAの705600/768000レート定義が正式にどのカーネルバージョンでマージされ、安定版として配布されたかの正確なバージョン番号は未確認。
3. Realtek ALC4082単体の公式データシート上の最大サンプルレート・ビット深度(ADC/DAC別)は未確認。近縁チップ(ALC4042/4080)からの類推に留まる。
4. macOS CoreAudioが768kHzをAPIレベルで正式サポートしていると明記したApple公式ドキュメントは見つからず(間接証拠のみ)。
5. 768kHzを超えるPCM (1.536MHzなど) に対応する「録音可能な」市販ADC製品の有無は、今回の検索範囲では確認できなかった(存在しない可能性が高いが、悉皆的な調査はできていない)。

## 主要出典 (URL)

- RME ADI-2 Pro FS BE 製品ページ: https://rme-audio.de/adi-2-pro-fs-be.html
- RME ADI-2/4 Pro SE: https://rme-audio.de/adi-2-4-pro-se.html
- Zoom F8n Pro 仕様書: https://zoomcorp.com/documents/3173/E_F8nPro_Specifications.pdf
- Zoom UAC-232 製品ページ: https://zoomcorp.com/uac232 , 公式マニュアル https://zoomcorp.com/manuals/uac-232-ja/
- Sound Devices MixPre-3 II / 6 II 仕様書: https://www.sounddevices.com/mixpre-3-ii-specifications/ , https://store.sounddevices.com/?p=81566
- Apple TN3190 (USB Audio Device Design Considerations): https://developer.apple.com/tutorials/data/documentation/technotes/tn3190-usb-audio-device-design-considerations.md
- Apple サポート記事 (Mac内蔵DAC最大96kHz): https://support.apple.com/kb/HT212854
- Microsoft Learn: Device Formats (WASAPI共有モードのfloat変換): https://learn.microsoft.com/en-us/windows/win32/coreaudio/device-formats
- Microsoft Learn: Exclusive-Mode Streams: https://learn.microsoft.com/en-us/windows/win32/CoreAudio/exclusive-mode-streams
- Audacity フォーラム (RME ADI-2 Pro FS + ASIOで384kHzに落ちる報告): https://forum.audacityteam.org/t/unable-to-record-at-768-khz-on-windows-via-asio/54675
- Roon Community (UAC2標準ドライバで384kHz上限の報告): https://community.roonlabs.com/t/chord-mojo-downsampling-to-352-8/188357
- Linux Kernel Mailing List: ALSA pcm 705.6kHz/768kHz レート追加パッチ (2021): https://lkml.iu.edu/hypermail/linux/kernel/2104.3/02438.html
- 同 (2024年再提案, Pavel Hofman): https://lore.kernel.org/r/20240416121726.628679-3-pavel.hofman@ivitera.com
- ALSA: pcm: add more sample rate definitions (2024, Jerome Brunet / Takashi Iwai): https://lkml.indiana.edu/hypermail/linux/kernel/2409.0/07169.html
- PipeWire 768000設定関連: KDE Bugzilla #498198 https://bugs.kde.org/show_bug.cgi?id=498198 、WirePlumber issue https://gitlab.freedesktop.org/pipewire/wireplumber/-/issues/325
- Kevin Boone, ALSA bit-perfect解説: https://kevinboone.me/alsa_bitperfect.html
- AKM AK5538 データシート (768kHz ADC): https://www.mouser.com/datasheet/2/1431/ak5538vn_en_datasheet-3010155.pdf
- Amanero Combo768 製品ページ (1536kHz対応USB-I2Sブリッジ): https://www.audiophonics.fr/en/interface-modules/amanero-combo768-p-19078.html
- MSI FAQ (ALC4042系 32bit/384kHz、フロント/リア制限): https://us.msi.com/faq/faq-7566
- Wikipedia: Single-precision floating-point format (float32仮数部24bit): https://en.wikipedia.org/wiki/Single-precision_floating-point_format
