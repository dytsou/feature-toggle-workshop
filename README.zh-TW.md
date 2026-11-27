[English](README.md)

# Feature Toggle Workshop

這是一個在本機用 Docker Compose 進行的工作坊，學員會走過一個 release toggle
的完整生命週期：評估、安全的 fallback、依情境鎖定對象、canary 漸進發布、
kill switch，以及最後的清理。

事前準備：學員需要裝好附 Compose 的 Docker Desktop 或 OrbStack、一個瀏覽器，
以及主機上的 `curl` 與 `jq`（verifier 用它們讀取 OpenFlagr 的 JSON）。主機上
不需要安裝 Go。127.0.0.1 的 8080 連接埠必須空著。

學員以這份 README 和 verifier 的輸出為指引：每支 verifier 都會印出它預期什麼、
實際看到什麼，以及下一步該做什麼。verifier 的提示與下一步說明都是英文。

## 系統怎麼串在一起

- **Traefik** 對外開放 `127.0.0.1:${WORKSHOP_PORT:-8080}`。Traefik 把 `flagr.localhost` 轉給 OpenFlagr。
- **`health.localhost`** 會轉到 Uptime Kuma，但 Traefik 會先透過 ForwardAuth 詢問 **Gate**（`gate`）。
- **Gate**（預設是 FastAPI，也可以用 Go）向 OpenFlagr 查詢 `service_health_center` 的決策。結果是 `health_center` 時，Gate 回傳 204，請求就會到達儀表板。結果是 `control` 時，Gate 回傳 403 和 Early Access 頁面。如果 OpenFlagr 出錯，Gate 會改用 `control`，並設定 `X-Feature-Fallback: true`。
- **Uptime Kuma** 監控 Gate 的 `/health` 和 OpenFlagr 的健康檢查端點。

## 快速開始

學員要在 repository 根目錄執行每一個命令：

```sh
./scripts/init.sh                 # FastAPI Gate; first run builds images; ends with: doctor: checkpoint0 ready
./scripts/doctor.sh               # re-check until Checkpoint 6 removes the Gate; after that use --cleanup
open http://flagr.localhost:8080  # OpenFlagr: no flag yet
open 'http://health.localhost:8080/?as=alice'  # 403 with a TODO message until Checkpoint 1 is filled; then 403 Early Access until Alice is enabled; then the Kuma dashboard
```

`./scripts/init.sh` 會啟動 FastAPI Gate，`./scripts/init.sh go` 會啟動 Go Gate。
包含 `make` 目標在內的細節，請看 [選擇 Gate 實作](#選擇-gate-實作)。

工作坊不會預先建立教學用的 flag `service_health_center`。學員要在 Checkpoint 1
自己建立它，可以用現成的輔助程式
`uv run --directory app python -m feature_gate.create_flag` 或
`go run -C app-go ./cmd/createflag`，也可以在 OpenFlagr UI 裡建立。Python 輔助程式
需要主機上有 [uv](https://docs.astral.sh/uv/)，Go 輔助程式需要 Go。
當這些工具和 Gate 原始碼都在時，`./scripts/init.sh` 會執行 `uv sync --directory app`
和 `go mod download -C app-go`。缺少某個工具並不會擋住 init。

## 關卡

學員每完成一個關卡，就執行該關卡的 verifier，並確認輸出有 `CHECKPOINT N CORE PASS`。

| 關卡 | 學員要做什麼 | Verifier 命令 | 通過時的輸出 |
| --- | --- | --- | --- |
| 0 | `./scripts/init.sh` 把 stack 啟動起來；Gate 回 403 和 TODO 訊息 | `./scripts/doctor.sh` | `doctor: checkpoint0 ready` |
| 1 | 填好 `evaluate_flag` 和 `route_variant`；建立 `service_health_center`；只有 Alice 能看到儀表板 | `./scripts/verify/checkpoint-1.sh` | `CHECKPOINT 1 CORE PASS` |
| 2 | 填好 `fallback_decision`。verifier 會短暫停掉 OpenFlagr，Alice 會拿到 fallback 的 403 | `./scripts/verify/checkpoint-2.sh` | `CHECKPOINT 2 CORE PASS` |
| 3 | 讓 SRE 和 Beta 排在 `general` 之前，並加上 Beta，讓 Bob 拿到 `health_center`。Carol 維持 `control` | `./scripts/verify/checkpoint-3.sh` | 先 `CHECKPOINT 3A PASS (Alice only)`，再 `CHECKPOINT 3 CORE PASS` |
| 4 | Canary：把 `general` 的 distribution 設成 90/10，再改成 50/50（`control` / `health_center`）。SRE 和 Beta 維持 100% `health_center` | `./scripts/verify/checkpoint-4.sh` | 90/10 時 `CHECKPOINT 4A PASS`，50/50 時 `CHECKPOINT 4 CORE PASS` |
| 5 | Kill switch：先讓 flag 保持 Live，再把它切成 Off | `./scripts/verify/checkpoint-5.sh` | 先 `CHECKPOINT 5A PASS`，再 `CHECKPOINT 5B PASS`（緩解），最後 `CHECKPOINT 5 CORE PASS` |
| 6 | 移除 toggle：拿掉 Gate、ForwardAuth、flag 和 Gate 原始碼 | `./scripts/verify/checkpoint-6.sh` | 先 `CHECKPOINT 6A PASS`，再 `CHECKPOINT 6 CORE PASS` |
| Bonus 5.1（選做） | Live；`general` 為 100% `control`；SRE 和 Beta 維持 `health_center` | `./scripts/verify/checkpoint-5.sh --bonus 5.1` | `BONUS 5.1 PASS` |

Checkpoint 1 和 2 的填空都在 Gate 原始碼裡，每個填空檔旁邊都有一個解答檔：

- Checkpoint 1：學員要填 `app/feature_gate/evaluate.py` 的 `evaluate_flag` 和 `route_variant`，或 `app-go/evaluate.go` 的 `evaluateFlag` 和 `routeVariant`。程式裡的英文註解會指出要呼叫哪個 Flagr API。解答檔是 `evaluate.py.ans` 和 `evaluate.go.ans`。
- Checkpoint 2：學員要填 `app/feature_gate/fallback.py` 的 `fallback_decision`，或 `app-go/fallback.go` 的 `fallbackDecision`。解答檔是 `fallback.py.ans` 和 `fallback.go.ans`。
- 填空還沒填時，Gate 仍然會正常運作，並回傳帶有 TODO 文字的 HTTP 403。初始化不會幫學員填任何一個填空。
- `./scripts/apply-solution.sh 1` 或 `2` 會把解答複製到學員的填空檔上。這支腳本不會建立 flag。

Checkpoint 4 附了一個練習，會對 flag 打 100 次來顯示分流比例。Go 版是
`./exercises/checkpoint4-split/run.sh`，Python 版是
`./exercises/checkpoint4-split-py/run.sh`。兩個版本使用相同的符號和顏色，
也都接受 `NO_COLOR`、`-n`、`-flag`、`-url` 和 `FLAGR_URL`。

Checkpoint 5 用同一個 `./scripts/verify/checkpoint-5.sh` 命令判斷三種結果。
當 flag 是 Live、general segment 是 100% `control` / 0% `health_center` 時，
verifier 會印出 `CHECKPOINT 5A PASS`。當 flag 切成 Off、而且 Uptime Kuma 已停止或
不健康時，verifier 會印出 `CHECKPOINT 5B PASS`（這是緩解，不算核心通過）。當 Kuma
恢復健康、flag 仍然是 Off 時，verifier 會印出 `CHECKPOINT 5 CORE PASS`。

Checkpoint 6 要移除 toggle，學員要依照下面的順序進行：

1. 在 Gate 還在運作時，學員把 flag 設成 Live，並把每個 segment 設成 rollout 100、distribution 100% `health_center` / 0% `control`。接著執行 `./scripts/verify/checkpoint-6.sh`。verifier 會印出 `CHECKPOINT 6A PASS`，但不會記錄核心通過。
2. 學員編輯 `compose.yaml`，刪掉 `gate` 服務。在 `traefik/dynamic.yml` 裡，學員刪掉 `gate-auth` middleware：也就是 `health` router 上對它的引用，以及 `forwardAuth` 區塊。然後執行 `docker compose up -d --remove-orphans`。
3. 學員用 `git rm -r -f --ignore-unmatch app app-go && rm -rf app app-go` 刪掉 Gate 原始碼。`--ignore-unmatch` 讓這個命令在 `app/` 或 `app-go/` 還沒被 git 追蹤時也不會失敗。學員要保留 `fixtures/starter/` 和 `exercises/`。
4. 學員在 OpenFlagr 裡刪掉 `service_health_center` flag。
5. 學員執行 `./scripts/verify/checkpoint-6.sh`，verifier 會印出 `CHECKPOINT 6 CORE PASS`。接著執行 `./scripts/doctor.sh --cleanup`，它會印出 `doctor: cleanup ready`。

如果學員進度落後，可以用 `./scripts/apply-solution.sh 6` 補上。這支腳本會從
`solutions/checkpoint-6/` 複製三個 Checkpoint 6 的檔案、執行 Compose 命令，
並刪除 `app/` 和 `app-go/`。這支腳本不會刪除 flag。

重置選項：

- `./scripts/reset.sh` 會清除 runtime data（包含 OpenFlagr 的 flag），但保留學員
  對原始碼的修改。完成 Checkpoint 6 之後，這個命令會拒絕執行。
- `./scripts/reset.sh --restore-source` 除此之外還會覆寫
  `fixtures/starter/manifest.txt` 列出的檔案，包含 `app/` 和 `app-go/`，讓空白的
  填空檔回來，並回到 Checkpoint 0（完成 Checkpoint 6 之後請用這個）。
- `./scripts/reset.sh --kuma` 只會重新整理 Kuma 的 runtime data。

`WORKSHOP_PORT` 用來改變對外開放的 loopback 連接埠（預設 `8080`）。
`FLAGR_URL` 和 `HEALTH_URL` 會覆蓋腳本呼叫的 OpenFlagr 與儀表板網址。
`COMPOSE_PROJECT_NAME` 會覆蓋 Compose 專案名稱，Kuma volume 和 Checkpoint 4
練習用的網路都會用到這個名稱。學員不設定這些變數時，腳本會使用預設值
（`http://flagr.localhost:8080`、`http://health.localhost:8080`、專案
`feature-toggle-workshop`）。

本機 fixture 關掉了 Uptime Kuma 的身分驗證。這是工作坊為了方便所做的簡化，
不是正式環境的安全設計。Kuma 固定的監控項目是 Feature Gate 的 `/health`
和 OpenFlagr 的健康檢查。

## 選擇 Gate 實作

預設實作是 FastAPI，原始碼在 `app/`。Go 實作在 `app-go/`。兩個實作使用同一個
Compose 服務名稱 `gate`、同一個連接埠 `8080`、同一組路由、同樣的 ForwardAuth
標頭和同一個 Early Access 頁面，所以 Traefik 和 `scripts/verify/` 都不用改。
後執行的啟動命令會取代正在運作的 Gate 容器。

### 啟動

```sh
make up                  # FastAPI
make up go               # Go
make up fastapi          # FastAPI, named explicitly
make up IMPL=go          # Go, chosen with a variable

./scripts/start.sh       # FastAPI
./scripts/start.sh go    # Go
./scripts/start.sh fastapi

./scripts/init.sh        # FastAPI, then runs doctor
./scripts/init.sh go     # Go, then runs doctor
```

沒有給參數時，`./scripts/start.sh` 和 `./scripts/init.sh` 都會啟動 FastAPI。
如果給了不認得的參數，腳本會印出 usage，並以 exit 2 結束。

### 停止、重置與檢查

```sh
make down                # stop the stack; may be followed by go or fastapi
make down-go
make down-fastapi
make reset               # clear runtime data, then init again with FastAPI
make reset go            # clear runtime data, then start with Go
make verify              # run Checkpoints 1-5 and Bonus 5.1 against the current stack; stops at the first failure
make verify go

./scripts/down.sh
./scripts/down.sh go
```

`make verify` 不會更改 OpenFlagr 的 flag，也不會執行 Checkpoint 6。

## Gate 的程式結構

預設的 FastAPI Gate 在 `app/`。`app-go/` 裡的 Go Gate 仍然可以使用，並採用相同的
composition-root 架構：

- `app-go/internal/config` 依固定順序載入預設值、環境變數和命令列 flag，然後
  驗證執行時的約定。
- `app-go/main.go` 負責接收 `SIGTERM`；`app-go/server.go` 把 evaluator 接到 HTTP
  handler、集中處理安全的錯誤回應，並在結束前讓伺服器把進行中的請求處理完。
- `app-go/flagr.go` 存放 Flagr 用戶端。`evaluate.go` 和 `fallback.go` 是
  Checkpoint 1 和 2 的填空，`app-go/users.go` 則是工作坊用的本機示範身分規則。

容器對外仍然提供同一套工作坊約定。做本機實驗時，gate 接受 `PORT`、`HOST`、
`FLAGR_URL`、`EVALUATION_TIMEOUT`、`REQUEST_TIMEOUT` 和 `SHUTDOWN_TIMEOUT`；
對應的命令列 flag 使用 kebab-case（`--flagr-url`、`--evaluation-timeout` 等）。

## 授權

本專案以 [MIT License](LICENSE) 授權。
