# TwinCAT XAR & HMI Dockerコンテナサンプル

Beckhoff RT Linuxにdocker-ceをインストールし、次のようにTF5000 NC PTPがインストールされたTwinCAT XARコンテナとTwinCAT HMIサーバがインストールされたコンテナを起動するdocekr composeによるコンテナオーケストレーションのボイラープレートです。

![](./assets/setup-overview.drawio.svg)

## 特徴

次のコンテナを備えます

### MQTTブローカ

従来のADS通信は、「インバウンド通信の許可」「双方向の静的ルート管理」「暗号化の欠如」といった管理上の煩わしさがありました。分かりやすく言うと、双方が互いにIPアドレスとADSルータのAMS Net IDのペアを保持しておき、通信相手のAMS Net ID への通信経路を確定させるため、対応するIPアドレスのテーブルを保持しておく **テーブルベースのルーティング** が必要です。また、ADSプロトコル自体はバイナリ形式で変数の値が簡単に読み取ったり、書き換えができてしまうもので、これを秘匿化、改ざん防止機能を果たすため、TwinCAT内部にTLSのセキュアプロトコルを自前で実装する必要がありました。

クラウドやコンテナ環境・NAT配下ではIPアドレスやホスト名といった通信ノードが動的に変化し、必要なときだけ立ち上げ、柔軟に通信に参加、退出するような柔軟性が求められます。また、オープンなセキュア通信レイヤを利用することでソフトウェア構成管理の容易性も求められるようになりました。

この課題解決としての代替通信手段がADS-over-MQTTです。ADSプロトコルそのものはADSルータ同士の通信に専念し、ルーティングおよびTLSによるセキュア通信はMQTTプロトコルに依存できるようになります。また、各IPCやXAEなどの通信ノード個々にルーティングテーブルを保持することなく、MQTTの中継サーバである **メッセージブローカ** を指定するだけで全てのIPCへの接続が可能になり、運用が容易になります。

ここでは、この **メッセージブローカ** のオープンソース実装である[Eclipse Mosquitto](https://mosquitto.org/) をコンテナで起動し、外部とコンテナ内のTwinCATとの通信に利用します。

Mosquitto自体 TLSでセキュア通信する機能を備えていますが、本コンテナでは基本的にセキュア通信は行いません。このため、本コンテナについてはデフォルトのまま利用し、設定等は変更しません。

### TwinCAT XAR

* docker compose build によって Beckhoff社のaptリポジトリからXARのパッケージをダウンロードしてコンテナイメージを自動生成します。
  (本家のサンプルのように、別途 make コマンドは必要ありません)
* ADS-over-MQTTでADS通信を行うためのMosquitto MQTTブローカのコンテナを別途起動し、こちらを使ってADS接続します。
* イメージビルド時に任意のTFパッケージを指定して同梱させることができます。
* ライセンス認証はIPC、ドングル、ライセンスターミナルの機体依存ですが、一度XAEを通して認証させたライセンスファイルはコンテナを再作成しても保持されます。
* 運用データを規定のディレクトリに保持でき、別環境のコンテナ上でビルド・デプロイしたテスト済みのイメージの移植も可能です。
  
### TwinCAT HMI

* TwinCAT XARコンテナのネットワーク空間を借用しているため、XARにTF2000ライセンスを登録しておくことでライセンス認証が解決できます。
* 管理者パスワードを docker compose で定義できます。
* 運用データを規定のディレクトリに保持でき、別環境のコンテナ上でビルド・デプロイしたテスト済みのイメージの移植も可能です。

## 導入手順

### IPCへのDockerのインストール

Dockerがインストールされていない場合は、次のドキュメントを見てDockerのインストールを行ってください。

[https://beckhoff-jp.github.io/TwinCATHowTo/linux/twincat_container/install_docker.html](https://beckhoff-jp.github.io/TwinCATHowTo/linux/twincat_container/install_docker.html)

### ホスト側のサービス停止

コンテナ側でサービスするため、ホスト側のTwinCAT XARと、TwinCAT HMIサーバのサービスはあらかじめ停止しておきます。

**XARサービスの停止**  
```bash
sudo systemctl disable --now TcSystemServiceUm
```

**HMIサービスの停止**  
```bash
sudo systemctl disable --now TcHmiSrv
```



### Docker関連ファイルの配置と初期設定  

Beckhoff RT LinuxがインストールされたIPCの `/opt` 以下にGithubの本リポジトリをクローンします。

```
cd /opt
sudo git clone https://github.com/Beckhoff-JP/TC_XAR_HMI_Container_Sample.git
cd  TC_XAR_HMI_Container_Sample
```

`/opt/TC_XAR_HMI_Container_Sample` 以下にある次のファイルを編集して環境に合わせた値を設定します。

**apt-config/bhf.conf**  
My Beckhoffのメールアドレスとパスワードを定義します。

```toml
machine deb.beckhoff.com
login MyBeckhoff ユーザ名（メールアドレス）
password MyBeckhoff パスワード

machine deb-mirror.beckhoff.com
login MyBeckhoff ユーザ名（メールアドレス）
password MyBeckhoff パスワード
```
    
**docker-compose.yaml**  
***services::tc31-xar::build::EXTRA_PACKAGES***  
EXTRA_PACAGESでインストールしたいTwinCATパッケージを空白区切りで定義します。どのようなパッケージがあるかは、`sudo apt-cache search TwinCAT` で調べてください。なお、`tc31-xar-um`と`adstool`と `libtcrte` は必須です。
```yaml
services:
  tc31-xar:
    build:
      args:
        EXTRA_PACKAGES: "tc31-xar-um libtcrte adstool tf5000-nc-ptp-xar"
```
***services::tc31-xar::environment***  
ADS通信に関する設定を行います。
```yaml
services:
  tc31-xar:
    environment:
      # ADS route settings (for dynamic StaticRoutes.xml generation)
      # 1. AMS Net ID of this container
      - AMS_NET_ID=15.15.15.15.1.1　# 自分のADSルータのAMS Net IDを設定 
      # Mosquitto broker IP address or service name (use IPv4 if DNS resolution fails in ADS router)
      - MQTT_BROKER=mosquitto # MQTTブローカのホストアドレスを定義（hostname=mosquitto)を参照
      - MQTT_PORT=1883 # MQTTのTCPポート番号
      - MQTT_TOPIC=AdsOverMqtt # トピック
      - MQTT_ROUTE_NAME=MQTT_Route # 自分のADSルータ名
```
***services::tc31-hmi::environment***  
HMIサーバに関する設定を行います。
```yaml
services:
  tc31-hmi:
    environment:
      # TF2000 initial administrator password
      - HMI_ADMIN_PASSWORD=1 # 管理者パスワード
      - ALLOWED_ORIGINS=["^http://.+:2010", "^https://.+:2020"] # 宛先となるIPCのURLホスト名を定義。クライアントからの接続要求のURLに対して、正規表現でマッチしたものだけを受け付ける。
```

### コンテナイメージのビルドとコンテナの実行

```bash
cd /opt/TC_XAR_HMI_Container_Sample
sudo docker compose up -d --build 
```

### nftablesの設定でサーバへの外部アクセスを許可

***/etc/nftables.conf.d/20-hmi.conf***  
TwinCAT HMIが使うTCP port 2020へのアクセスとコンテナからの転送を許可します。このファイルが無ければ新規で作成し、下記の定義を書き込みます。  
```nftables
table inet filter {
    chain input {
        # accept TcHmi Server
        tcp dport 2020 accept
    }
  chain forward {
    type filter hook forward priority 0; policy drop;
    tcp sport 2020 accept
    tcp dport 2020 accept
  }
}
```

***/etc/nftables.conf.d/60-mosquitto-container.conf***  
ADS-over-MQTTが使うTCP port 1883へのアクセスとコンテナからの転送を許可します。このファイルが無ければ新規で作成し、下記の定義を書き込みます。  
```nftables
table inet filter {
  chain input {
    tcp dport 1883 accept
  }
  chain forward {
    type filter hook forward priority 0; policy drop;
    tcp sport 1883 accept
    tcp dport 1883 accept
  }
}
```

これらの設定が終わったら、次のコマンドを発行したらシステムへ反映して設定が有効となります。

```bash
sudo systemctl reload nftables
```

### TwinCAT XAEの接続設定

TwinCAT XAE上からADS-over-MQTTを設定する設定手順は以下をご参照ください。

[https://beckhoff-jp.github.io/TwinCATHowTo/ads/ads_over_mqtt_xae.html#xae-ads-over-mqtt-gui-setting](https://beckhoff-jp.github.io/TwinCATHowTo/ads/ads_over_mqtt_xae.html#xae-ads-over-mqtt-gui-setting)

### プロジェクトのデプロイ

**TwinCAT XAR**  
1. ターゲットを `Um- tc-xar` へ変更します。
2. ライセンスアクティベートを行って下さい。
3. TwinCATプロジェクトのアクティブコンフィギュレーションを行ってください。

**TwinCAT HMI**  
1. 上部メニューバーの `TwinCAT HMI` から、 `Publish to TwinCAT HMI Server` を選択します。
  ![publish hmi](assets/publish_hmi.png)
2. `New` を押して接続プロファイル名を指定してOKボタンを押します。
  ![alt text](assets/hmi_publish_profilename.png)
3.  接続設定項目を入力  
   ![alt text](assets/hmi_publish_window.png)
    * Server: TwinCAT HMIサーバが稼働しているIPCのIPアドレスまたはホスト名
    * Password: docker-compose.yaml の `HMI_ADMIN_PASSWORD` で指定したパスワード
    * Certificate(Opt): SSL/TLSで接続する（https）のため、自己署名証明書または、認証局から得た証明書をアップロードしたものを選択  
4. `Validate Connection` ボタンを押して接続確認  
   接続に成功すると、`Connection attempt successful.` と表示されます。
5. `Publish` を押してデプロイ

### tc31-hmi サービスの再起動

TwinCAT HMIコンテナは、コンテナの停止処理時に初期状態からユーザプロジェクトを書き込んだことで発生した差分のファイルをバックアップする動作が働きます。このバックアップを取っておくことで、イメージのアップグレード時にコンテナボリュームを初期化してもプロジェクトデータを復活させることができます。

このため、プロジェクトデータ書き込み後は、必ずいちどコンテナを停止、再開させる必要があります。次のコマンドを実行してください。

```bash
cd /opt/TC_XAR_HMI_Container_Sample
sudo docker compose restart tc31-hmi
```

## プロジェクトのアップグレード手順

コンテナ稼働後もプロジェクトデータの改変は発生します。これらは次の2つのレベルに分けられます。

**コンテナイメージ**  
コンテナの中に含まれるtc31-xar-umやTF2000サーバ等のパッケージアップデート、debianのパッケージのアップデートなどセキュリティ脆弱性を含むバージョンアップなどが不定期に発生します。これらを反映するためにはコンテナイメージから更新する必要があります。

**TwinCATプロジェクトデータ**  
TwinCAT XARのプロジェクトデータや、HMIの作画データなど、TwinCAT XAE上で生成したデータの更新です。

### コンテナのイメージのアップグレード

コンテナイメージには、TwinCAT XAE本体、追加パッケージ、TwinCAT HMI サーバなどのaptパッケージが含まれ、ベースとなる debian trixie などのイメージ環境もDcokerのイメージレジストリに登録されるものがあり、これらは不定期でバージョンアップされます。まずは、次のコマンドで現在インストールされているバージョンと、アップグレード可能なバージョンを一覧してください。

```bash
sudo ./list-upgradable.sh tc31-xar # xarの一覧
sudo ./list-upgradable.sh tc31-hmi # hmiの一覧
```

次のように一覧されます。

```bash
sudo ./list-upgradable.sh tc31-xar
=== Upgradable Packages (tc31-xar / image: tc31-xar-motion:latest) ===
adstool                             113.0.35-1 -> 113.0.39-1
libadscomm                          4026.30.35-1 -> 4026.31.13-1
tc31-xar-um                         4026.30.35-1 -> 4026.31.13-1
tcsysconf                           4026.30.35-1 -> 4026.31.13-1
tf5000-nc-ptp-xar                   3.1.5056-1 -> 3.1.5057-1
$ sudo ./list-upgradable.sh tc31-xar
=== Upgradable Packages (tc31-xar / image: tc31-xar-motion:latest) ===
# アップグレードするものが無ければ何も表示されません
```

もし、インストールされている全てを一覧したい場合は、次のとおり `-a` オプションをコンテナ名の前に付加します。

```bash
sudo ./list-upgradable.sh -a tc31-xar
```

このバージョンでよければ次のコマンドでアップグレードを行います。

```bash
cd /opt/TC_XAR_HMI_Container_Sample
sudo docker compose build --no-cache 
```

続いてすべてのコンテナを停止します。

```bash
sudo docker compose down
```

そのあと、一度 docker サービスを再起動します。

```bash
sudo systemctl restart docker
```

再度コンテナを起動します。

```bash
sudo docker compose down
sudo docker compose up -d
```

> [!note]
> `build` を行うとインターネットに接続してDockerレジストリやaptリポジトリへ接続した上でイメージを作成します。作成したコンテナイメージをファイル化して展開する場合は、`docker save` や `docker load` を使用してください。 

### TwinCATプロジェクトデータのアップグレード

他のコンテナ環境で十分にテストしたプロジェクトデータを配布してIPC上でアップグレードするには、`config/tc31-xar/Boot` および、 `config/tc31-hmi/conf` をそのまま移植してください。そのあと、

```bash
sudo docker compose down
sudo docker compose up -d
```

とすることで新しいプロジェクトで稼働します。
下図は、他の編集可能なファイルと併せて、配置する場所の関係をツリーで表しました。**ここに記載のあるもの以外のファイルは決して変更しないでください** 

また、同ディレクトリには、`persist/tc31-hmi/data` や、`persist/tc31-xar/License` などのコンテナそのものの削除、コンテナボリュームの削除などの操作を行っても消滅しないように敢えて個別のディレクトリにバインドしているものがありますが、この中身についても改変を行わないでください。これらは個々のIPC固有のデータとなりますので、ファイル操作等での移植は行うことができません。

```tree
/opt/TC_XAR_HMI_Container_Sample
|-- config              # 改変可能なデータを配置するディレクトリ
|   |-- tc31-hmi　　　　 # コンテナインスタンス名　　　　　　　　
|   |  `-- conf                   <移植可 プロジェクトデータ。検証済みの開発マシンのconfディレクトリをそのまま移植
|   `-- tc31-xar        # コンテナインスタンス名
|       |-- Boot                  <移植可 プロジェクトデータ。検証済みの開発マシンのBootディレクトリをそのまま移植
|       `-- SysStartupState.reg   < 編集可能 HeapメモリサイズなどTwinCATの環境変数定義
|-- persist             # 改変不可能な永続化データを配置するディレクトリ
|   |-- tc31-hmi　　　　 # コンテナインスタンス名
|   |  `-- data          <改変不可：暗号化証明書などサーバ固有のデータがあるため移植・編集不可
|   `-- tc31-xar        # コンテナインスタンス名
|      `-- License       <改変不可：IPC固有のシステムIDに基づくライセンスファイル。変更しないでください。
|-- apt-config
|   `-- bhf.conf         <編集要 My beckhoff の設定
`-- docker-compose.yaml  <編集要 Ads-over-MQTTやTwinCATのAmsIdなどの設定
```

> [!warning]
> プロジェクトが構築された開発環境のTwinCATライブラリ関連のコンポーネントバージョンと、コンテナイメージで構成するバージョンと合致させてください。前述する `list-upgradable -a <コンテナ名>` によって現場のIPCで稼働しているコンテナバージョンが一覧されます。移植しようとしているプロジェクトデータは、開発用のコンテナでテスト済みですので、このコンテナのバージョン一覧と一致させる必要があります。
