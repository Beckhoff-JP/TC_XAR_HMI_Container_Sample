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
## アップグレード

コンテナ稼働後もプロジェクトデータの改変は発生します。コンテナの運用のメリットとしては、次の2つのレベルで完全に同じ環境を再現できる点にあります。つまり、開発環境において十分にテストした環境が、本番環境において複雑なインストール手順を経ることなく再現することができます。

**コンテナイメージ**  
同じコンテナイメージを使う限り、コンテナの基本パッケージ集や、TwinCATのコンポーネント（tc31-xar-umやTF2000サーバ等）のパッケージのバージョンが完全に同一であることが保証されます。セキュリティ脆弱性を含むバージョンアップなどが発生した場合、反映するためにはコンテナイメージの書き換えを行うことで対応できます。

**TwinCATプロジェクトデータ**  
TwinCAT XARのプロジェクトデータや、HMIの作画データなど、TwinCAT XAE上で生成したデータの更新は、ディレクトリの差し替えで対応できるようにします。ただし、 **コンテナイメージのバージョンとの組み合わせは一致させる必要があります**。開発環境で十分にテストしたコンテナイメージと同じイメージを使用した上で、プロジェクトデータの更新を実施してください。

### 現在稼働中のコンテナイメージにアップグレード可能なパッケージが含まれるか確認する方法

開発環境において配布する前には、コンテナイメージの改変の必要性について調べる必要があります。前回作成したコンテナイメージが現在稼働している状態において、インターネットに接続された環境であれば、どのパッケージが更新可能か調べることができます。

本リポジトリに含まれるlist-upgrable.sh は、これらの更新可能なパッケージを一覧するを次の通り実行可能にするスクリプトです。まずは初回、次のコマンドを発行し、このスクリプトを実行可能な状態にパーミッションを変更してください。

```{code} bash
cd /opt/TC_XAR_HMI_Container_Sample
sudo chmod +x list-upgradable.sh
```

現在稼働中のコンテナ一覧は次のコマンドで確認できます。

```bash
sudo docker ps
[sudo] password for Administrator:
CONTAINER ID   IMAGE                      COMMAND                  CREATED      STATUS                 PORTS                                                                                                                      NAMES
f89baf002570   tc31-hmi:latest            "/bin/sh /app/entryp…"   3 days ago   Up 8 hours (healthy)                                                                                                                              tc31-hmi
353ef2e49ae7   tc31-xar-motion:latest     "/bin/sh /app/entryp…"   3 days ago   Up 8 hours (healthy)   0.0.0.0:2010->2010/tcp, [::]:2010->2010/tcp, 8016/tcp, 0.0.0.0:2020->2020/tcp, [::]:2020->2020/tcp, 48898/tcp, 48899/udp   tc31-xar
ec31b0305fbd   eclipse-mosquitto:latest   "/docker-entrypoint.…"   3 days ago   Up 8 hours (healthy)   0.0.0.0:1883->1883/tcp, [::]:1883->1883/tcp                                                                                mosquitto
633243bce5d5   louislam/dockge:1          "/usr/bin/dumb-init …"   3 days ago   Up 8 hours (healthy)   0.0.0.0:5001->5001/tcp, [::]:5001->5001/tcp                                                                                dockage-dockge-1
```

この **一番右端のNAMES列がコンテナ名** となります。次の通り`list-upgradable.sh <コンテナ名>` でスクリプトを実行してください。

```bash
sudo ./list-upgradable.sh tc31-xar # xarの一覧
sudo ./list-upgradable.sh tc31-hmi # hmiの一覧
```

次のように一覧されます。

```bash
$ sudo ./list-upgradable.sh tc31-xar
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

つまり、これらのバージョンが全て一致したコンテナイメージを本番環境にも配布する必要があります。

### コンテナイメージのアップグレード

まず、開発用のDocker環境においてコンテナのイメージをアップグレードします。インターネットが接続されている環境で次のコマンドを入力してください。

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

### コンテナイメージの配布方法

開発用のDocker環境でビルドしたコンテナイメージを配布するには、この節で示す手順のとおりイメージをアーカイブファイルとしてエクスポートし、本番となるDocker環境においてインポートします。

コンテナイメージのエクスポート、インポートは、個々のイメージ毎に独立して行う必要がありますので、ここではXARイメージである `tc31-xar-motion:latest` を例としてとりあげます。

#### 開発用Docker環境での操作（イメージエクスポート）

`docker save` コマンドと `gzip` を組み合わせて、コンテナイメージを圧縮ファイル（`tc31-xar-motion.tar.gz`）として保存します。

```bash
docker save tc31-xar-motion:latest | gzip > tc31-xar-motion.tar.gz
```

出力された `tc31-xar-motion.tar.gz` と、起動に必要な `docker-compose.yml`（必要に応じて `.env` などの関連ファイル）を、任意の手段で拠点のコンピュータ環境へ転送します。

#### 本番のDocker環境での操作（インポートと起動）

転送した `tc31-xar-motion.tar.gz` と `docker-compose.yml` を配置したディレクトリへ移動し、以下の手順でイメージの読み込みとコンテナの起動を行います。

1. イメージの読み込み

    `docker load` コマンドを実行し、圧縮ファイルからDocker環境へイメージを取り込みます。

    ```bash
    docker load -i tc31-xar-motion.tar.gz
    ```

    > [!note]
    > 近年のDockerでは `.tar.gz` 形式を `-i` オプションで直接解凍しながら読み込むことができます。もし環境によって解凍エラーが発生する場合は、`gunzip -c tc31-xar-motion.tar.gz | docker load` を実行してください。

2. 読み込み結果の確認

    `docker images` コマンドで、イメージが正しく登録されたか確認します。

    ```bash
    docker images
    ```

    一覧に `REPOSITORY` が `tc31-xar-motion`、`TAG` が `latest` として表示されていれば読み込みは完了です。

3. コンテナの起動と状態確認

    `docker compose` を使用してコンテナをバックグラウンドで起動します。

    ```bash
    docker compose up -d
    ```

    起動後、`docker compose ps` コマンドを実行してコンテナの稼働状態を確認します。

    ```bash
    docker compose ps
    ```

    対象サービスのステータスが `Up`（または `running`）となっていれば、移行および起動は完了です。

### TwinCATプロジェクトデータの配布方法

他のコンテナ環境で十分にテストしたプロジェクトデータを配布してIPC上でアップグレードするには次の手順を踏んでください。

1. `docker compose down` でコンテナを停止する。
2. `config/tc31-xar/Boot/Plc/Port_851.bootdata` ファイルをバックアップ
3. `config` ディレクトリ以下を十分にテストされた開発用Docker環境で生成した同フォルダに差し替えます。
4. 2.でバックアップした `config/tc31-xar/Boot/Plc/Port_851.bootdata` を元の場所へ配置します。
5. `sudo docker compose up -d` でコンテナを起動します。

> [!warning]
> PLCインスタンスが複数ある場合、`Port_851.bootdata` だけではなく、`Port_852.bootdata` など、Portに続く番号が異なるものが複数存在する可能性があります。拡張子が `bootdata` の全てをバックアップしておいてください。


```
/opt/TC_XAR_HMI_Container_Sample
|-- config              # 改変可能なデータを配置するディレクトリ
|   |-- tc31-hmi　　　　 # コンテナインスタンス名　　　　　　　　
|   |  `-- conf                   <移植可 プロジェクトデータ。検証済みの開発マシンのconfディレクトリをそのまま移植
|   `-- tc31-xar        # コンテナインスタンス名
|       |-- Boot                  <移植可 プロジェクトデータ。検証済みの開発マシンのBootディレクトリをそのまま移植
|       |   `-- Plc
|       |       `-- Port_851.bootdata  <保護必要 PERSISTENT変数のデータが保存されているため、移植後のBootフォルダにコピーしておく必要がある。
|       `-- SysStartupState.reg   < 編集可能 HeapメモリサイズなどTwinCATの環境変数定義
```

> [!warning]
> * `persist`以下にも類似のディレクトリ構成がありますが、こちらは一切の変更行わないでください。
> * 開発用のDocker環境のプロジェクトを移植する際には、コンテナイメージも同一でなければなりません。コンテナイメージの移植もセットで行うように運用してください。
> 