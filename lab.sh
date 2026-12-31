#!/usr/bin/env bash
# DevOps Lab — тестовый стенд для проверки навыков (Linux, Docker, Kubernetes)
# Использование: ./lab.sh help

set -uo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="$HOME/.devops-lab"
SCORE_LOG="$STATE_DIR/score.log"
CLUSTER="lab"
NS="lab"
TOTAL=12
NS_NET="lab-net"
CTX_FILE="$HOME/.devops-lab/context"

mkdir -p "$STATE_DIR"

G='\033[0;32m'; R='\033[0;31m'; Y='\033[1;33m'; B='\033[1;34m'; N='\033[0m'
ok()   { echo -e "${G}✔ $*${N}"; }
fail() { echo -e "${R}✘ $*${N}"; }
info() { echo -e "${B}➜ $*${N}"; }
warn() { echo -e "${Y}! $*${N}"; }

need() { command -v "$1" >/dev/null 2>&1; }

arch() {
  case "$(uname -m)" in
    x86_64) echo amd64 ;;
    aarch64|arm64) echo arm64 ;;
    *) echo "unsupported" ;;
  esac
}

# Какой кластер использовать: kind-lab (локально) или текущий (iximiuz, kubeadm, любой другой)
lab_ctx() {
  if [ -f "$CTX_FILE" ]; then cat "$CTX_FILE"; else echo "kind-$CLUSTER"; fi
}

require_cluster() {
  local ctx; ctx="$(lab_ctx)"
  if ! need kubectl || ! kubectl cluster-info --context "$ctx" >/dev/null 2>&1; then
    fail "Кластер ($ctx) не найден. Запусти: ./lab.sh setup  (или ./lab.sh use-current)"
    exit 1
  fi
  kubectl config use-context "$ctx" >/dev/null
  kubectl get ns "$NS" >/dev/null 2>&1 || kubectl create ns "$NS" >/dev/null
}

cmd_use_current() {
  need kubectl || { fail "kubectl не найден"; exit 1; }
  local ctx; ctx="$(kubectl config current-context 2>/dev/null)"
  if [ -z "$ctx" ] || ! kubectl cluster-info >/dev/null 2>&1; then
    fail "Текущий кластер не отвечает"; exit 1
  fi
  echo "$ctx" > "$CTX_FILE"
  kubectl get ns "$NS" >/dev/null 2>&1 || kubectl create ns "$NS" >/dev/null
  kubectl get nodes
  ok "Использую текущий кластер: $ctx. Дальше: ./lab.sh list"
}

# ---------------------------------------------------------------- setup
cmd_setup() {
  local a; a="$(arch)"
  [ "$a" = "unsupported" ] && { fail "Архитектура $(uname -m) не поддерживается"; exit 1; }

  if ! need docker; then
    info "Устанавливаю Docker (официальный скрипт get.docker.com)..."
    curl -fsSL https://get.docker.com | sudo sh || { fail "Не удалось установить Docker"; exit 1; }
    sudo usermod -aG docker "$USER"
    warn "Добавил тебя в группу docker. Выполни 'newgrp docker' (или перелогинься) и запусти ./lab.sh setup ещё раз."
    exit 0
  fi
  ok "Docker есть: $(docker --version)"

  if ! docker info >/dev/null 2>&1; then
    fail "Docker не отвечает без sudo. Выполни: sudo usermod -aG docker \$USER && newgrp docker"
    exit 1
  fi

  if ! need kubectl; then
    info "Устанавливаю kubectl..."
    local ver; ver="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
    curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/${ver}/bin/linux/${a}/kubectl"
    sudo install -m 0755 /tmp/kubectl /usr/local/bin/kubectl && rm -f /tmp/kubectl
  fi
  ok "kubectl есть: $(kubectl version --client 2>/dev/null | head -1)"

  if ! need kind; then
    info "Устанавливаю kind..."
    local kver
    kver="$(curl -fsSL https://api.github.com/repos/kubernetes-sigs/kind/releases/latest | grep -m1 '"tag_name"' | cut -d'"' -f4)"
    [ -z "$kver" ] && kver="v0.27.0"
    curl -fsSLo /tmp/kind "https://kind.sigs.k8s.io/dl/${kver}/kind-linux-${a}"
    sudo install -m 0755 /tmp/kind /usr/local/bin/kind && rm -f /tmp/kind
  fi
  ok "kind есть: $(kind version)"

  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
    ok "Кластер $CLUSTER уже есть"
  else
    info "Создаю кластер $CLUSTER (1 control-plane + 2 worker), это 2–5 минут..."
    kind create cluster --name "$CLUSTER" --config "$LAB_DIR/kind-config.yaml" || { fail "Кластер не создался"; exit 1; }
  fi
  kubectl config use-context "kind-$CLUSTER" >/dev/null
  echo "kind-$CLUSTER" > "$CTX_FILE"
  kubectl get ns "$NS" >/dev/null 2>&1 || kubectl create ns "$NS" >/dev/null
  kubectl get nodes
  echo
  ok "Стенд готов. Дальше: ./lab.sh list"
}

# ---------------------------------------------------------------- tasks
task_title() {
  case "$1" in
    1) echo "Linux: порт 8080 занят — найди виновника и запусти nginx" ;;
    2) echo "Docker: уменьши образ приложения меньше 200 МБ" ;;
    3) echo "K8s: под в CrashLoopBackOff" ;;
    4) echo "K8s: ImagePullBackOff" ;;
    5) echo "K8s: Service не отвечает" ;;
    6) echo "K8s: под висит в Pending" ;;
    7) echo "K8s RBAC: доступ только на чтение подов" ;;
    8) echo "CKA: бэкап etcd (только kubeadm, например iximiuz)" ;;
    9) echo "Сеть Linux: два namespace не пингуют друг друга" ;;
    10) echo "Сеть Linux: маршрутизация через роутер" ;;
    11) echo "Сеть K8s: в поде не работает DNS" ;;
    12) echo "Сеть K8s: NetworkPolicy — пустить только frontend" ;;
    *) echo "" ;;
  esac
}

task_desc() {
  case "$1" in
    1) cat <<'EOF'
Кто-то занял порт 8080 на твоей машине.
Цель: найти процесс, остановить его и запустить Docker-контейнер
с именем lab-web (образ nginx), доступный на http://localhost:8080
EOF
    ;;
    2) cat <<'EOF'
В папке ~/.devops-lab/app лежит приложение и плохой Dockerfile (образ ~1 ГБ).
Цель: собрать образ lab-app:v1 размером меньше 200 МБ.
Контейнер из него должен отвечать "OK" на порту 3000.
EOF
    ;;
    3) cat <<'EOF'
Deployment lab-crash в namespace lab постоянно падает.
Цель: найти причину и починить, чтобы под был Running и Ready.
EOF
    ;;
    4) cat <<'EOF'
Deployment lab-web в namespace lab не может запуститься.
Цель: починить, чтобы под был Running и Ready.
EOF
    ;;
    5) cat <<'EOF'
Deployment lab-api работает, но Service lab-api не отвечает.
Цель: изнутри кластера http://lab-api.lab должен отдавать страницу nginx.
Deployment не трогай — чини Service.
EOF
    ;;
    6) cat <<'EOF'
Deployment lab-big в namespace lab не запускается: под висит в Pending.
Цель: починить, чтобы под был Running и Ready.
EOF
    ;;
    7) cat <<'EOF'
Создай в namespace lab ServiceAccount с именем viewer.
Он должен уметь get/list/watch pods в namespace lab,
но НЕ должен уметь удалять поды, читать secrets и видеть поды в других namespace.
EOF
    ;;
    8) cat <<'EOF'
Запускать на control-plane ноде кластера kubeadm.
Сделай snapshot etcd в файл /opt/etcd-backup.db
(сертификаты лежат в /etc/kubernetes/pki/etcd).
EOF
    ;;
    9) cat <<'EOF'
Есть два network namespace: lab-a (10.10.0.1) и lab-b (10.10.0.2),
соединённые veth-парой. Пинг между ними не идёт.
Цель: sudo ip netns exec lab-a ping 10.10.0.2 должен работать (и обратно).
Смотреть: sudo ip -n lab-b addr, sudo ip -n lab-b link, sudo ip -n lab-b route
EOF
    ;;
    10) cat <<'EOF'
Схема:  lab-h1 (10.20.1.10) ── lab-r (10.20.1.1 | 10.20.2.1) ── lab-h2 (10.20.2.10)
lab-r — роутер между двумя сетями. Пинг из lab-h1 в lab-h2 не идёт.
Цель: sudo ip netns exec lab-h1 ping 10.20.2.10 должен работать.
Ошибок несколько. Не удаляй и не меняй IP-адреса.
EOF
    ;;
    11) cat <<'EOF'
Под из deployment lab-client (namespace lab) не может разрешать имена.
Цель: внутри пода работает
  nslookup kubernetes.default.svc.cluster.local
EOF
    ;;
    12) cat <<'EOF'
В namespace lab-net есть backend (nginx), frontend и other.
Включён default-deny: никто не может достучаться до backend.
Цель: frontend (app=frontend) может открыть http://backend, а other — нет.
Политику default-deny-ingress не удаляй — добавь свою.
EOF
    ;;
  esac
}

task_hint() {
  case "$1" in
    1) echo "ss -tulpn | grep 8080  →  kill <PID>  →  docker run -d --name lab-web -p 8080:80 nginx" ;;
    2) echo "Посмотри на базовый образ: python:3.12 vs python:3.12-slim / alpine. docker images | grep lab-app" ;;
    3) echo "kubectl -n lab logs deploy/lab-crash  — приложение пишет, чего ему не хватает. Нужен env." ;;
    4) echo "kubectl -n lab describe pod -l app=lab-web  — смотри Events, проверь тег образа." ;;
    5) echo "kubectl -n lab get endpoints lab-api  — пусто? Сравни selector и labels, проверь targetPort." ;;
    6) echo "kubectl -n lab describe pod -l app=lab-big  — смотри Events: хватает ли нодам ресурсов?" ;;
    7) echo "kubectl create sa / create role --verb --resource / create rolebinding. Проверка: kubectl auth can-i list pods -n lab --as=system:serviceaccount:lab:viewer" ;;
    8) echo "ETCDCTL_API=3 etcdctl snapshot save ... --endpoints --cacert --cert --key (адреса и пути — в /etc/kubernetes/manifests/etcd.yaml)" ;;
    9) echo "Две ошибки: интерфейс в состоянии DOWN и маска /32 (нет маршрута в сеть). ip link set ... up; ip addr del/add" ;;
    10) echo "Роутер должен пересылать пакеты (sysctl net.ipv4.ip_forward), а у хостов должен быть маршрут обратно (ip route add default via ...)" ;;
    11) echo "kubectl -n lab get deploy lab-client -o yaml | grep -A5 dns  — сравни с IP сервиса kube-dns: kubectl -n kube-system get svc" ;;
    12) echo "NetworkPolicy: podSelector app=backend, ingress.from.podSelector app=frontend, ports TCP 80" ;;
  esac
}

start_task() {
  local n="$1"
  case "$n" in
    1)
      docker rm -f lab-web >/dev/null 2>&1 || true
      if ss -tln 2>/dev/null | grep -q ':8080 '; then
        warn "Порт 8080 уже занят — задача и так готова"
      else
        # «Мешающий» процесс
        nohup python3 -m http.server 8080 --bind 0.0.0.0 >/dev/null 2>&1 &
        echo $! > "$STATE_DIR/task1.pid"
        sleep 1
      fi
      ;;
    2)
      mkdir -p "$STATE_DIR/app"
      cat > "$STATE_DIR/app/app.py" <<'EOF'
from http.server import BaseHTTPRequestHandler, HTTPServer

class H(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"OK")

HTTPServer(("0.0.0.0", 3000), H).serve_forever()
EOF
      cat > "$STATE_DIR/app/Dockerfile" <<'EOF'
FROM python:3.12
WORKDIR /app
COPY . .
RUN apt-get update && apt-get install -y curl vim git
EXPOSE 3000
CMD ["python", "app.py"]
EOF
      docker rmi -f lab-app:v1 >/dev/null 2>&1 || true
      info "Файлы тут: $STATE_DIR/app"
      ;;
    3)
      require_cluster
      kubectl -n "$NS" apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: lab-crash
spec:
  replicas: 1
  selector:
    matchLabels: {app: lab-crash}
  template:
    metadata:
      labels: {app: lab-crash}
    spec:
      containers:
      - name: app
        image: busybox:1.36
        command: ["sh", "-c", "if [ -z \"$DB_HOST\" ]; then echo 'ERROR: env DB_HOST is not set'; exit 1; fi; echo connected to $DB_HOST; sleep 360000"]
EOF
      ;;
    4)
      require_cluster
      kubectl -n "$NS" apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: lab-web
spec:
  replicas: 1
  selector:
    matchLabels: {app: lab-web}
  template:
    metadata:
      labels: {app: lab-web}
    spec:
      containers:
      - name: web
        image: nginx:1.999-alpine
        ports:
        - containerPort: 80
EOF
      ;;
    5)
      require_cluster
      kubectl -n "$NS" apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: lab-api
spec:
  replicas: 2
  selector:
    matchLabels: {app: api}
  template:
    metadata:
      labels: {app: api}
    spec:
      containers:
      - name: api
        image: nginx:alpine
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: lab-api
spec:
  selector:
    app: apii
  ports:
  - port: 80
    targetPort: 8080
EOF
      ;;
    6)
      require_cluster
      kubectl -n "$NS" apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: lab-big
spec:
  replicas: 1
  selector:
    matchLabels: {app: lab-big}
  template:
    metadata:
      labels: {app: lab-big}
    spec:
      containers:
      - name: app
        image: nginx:alpine
        resources:
          requests:
            cpu: "64"
            memory: 256Gi
EOF
      ;;
    7)
      require_cluster
      kubectl -n "$NS" delete sa viewer --ignore-not-found >/dev/null 2>&1
      ;;
    8)
      if [ ! -d /etc/kubernetes/pki/etcd ]; then
        warn "Тут нет /etc/kubernetes/pki/etcd — задача только для control-plane ноды kubeadm (например, iximiuz)"
      fi
      sudo rm -f /opt/etcd-backup.db 2>/dev/null || true
      ;;
    9)
      net_cleanup_9
      sudo ip netns add lab-a && sudo ip netns add lab-b
      sudo ip link add veth-a type veth peer name veth-b
      sudo ip link set veth-a netns lab-a
      sudo ip link set veth-b netns lab-b
      sudo ip -n lab-a addr add 10.10.0.1/24 dev veth-a
      sudo ip -n lab-b addr add 10.10.0.2/32 dev veth-b      # поломка 1: маска
      sudo ip -n lab-a link set lo up
      sudo ip -n lab-a link set veth-a up
      sudo ip -n lab-b link set lo up                         # поломка 2: veth-b оставлен DOWN
      ;;
    10)
      net_cleanup_10
      for x in lab-h1 lab-r lab-h2; do sudo ip netns add "$x"; sudo ip -n "$x" link set lo up; done
      sudo ip link add h1-r type veth peer name r-h1
      sudo ip link add h2-r type veth peer name r-h2
      sudo ip link set h1-r netns lab-h1; sudo ip link set r-h1 netns lab-r
      sudo ip link set h2-r netns lab-h2; sudo ip link set r-h2 netns lab-r
      sudo ip -n lab-h1 addr add 10.20.1.10/24 dev h1-r
      sudo ip -n lab-r  addr add 10.20.1.1/24  dev r-h1
      sudo ip -n lab-r  addr add 10.20.2.1/24  dev r-h2
      sudo ip -n lab-h2 addr add 10.20.2.10/24 dev h2-r
      for pair in lab-h1:h1-r lab-r:r-h1 lab-r:r-h2 lab-h2:h2-r; do
        sudo ip -n "${pair%%:*}" link set "${pair##*:}" up
      done
      sudo ip -n lab-h1 route add default via 10.20.1.1
      sudo ip netns exec lab-r sysctl -qw net.ipv4.ip_forward=0   # поломка 1
      # поломка 2: у lab-h2 нет маршрута обратно
      ;;
    11)
      require_cluster
      kubectl -n "$NS" apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: lab-client
spec:
  replicas: 1
  selector:
    matchLabels: {app: lab-client}
  template:
    metadata:
      labels: {app: lab-client}
    spec:
      dnsPolicy: "None"
      dnsConfig:
        nameservers: ["10.255.255.1"]
        searches: ["lab.svc.cluster.local"]
      containers:
      - name: client
        image: busybox:1.36
        command: ["sleep", "360000"]
EOF
      ;;
    12)
      require_cluster
      kubectl get ns "$NS_NET" >/dev/null 2>&1 || kubectl create ns "$NS_NET" >/dev/null
      kubectl -n "$NS_NET" delete networkpolicy --all >/dev/null 2>&1
      kubectl -n "$NS_NET" apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata: {name: backend}
spec:
  replicas: 1
  selector: {matchLabels: {app: backend}}
  template:
    metadata: {labels: {app: backend}}
    spec:
      containers:
      - {name: nginx, image: "nginx:alpine", ports: [{containerPort: 80}]}
---
apiVersion: v1
kind: Service
metadata: {name: backend}
spec:
  selector: {app: backend}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: frontend}
spec:
  replicas: 1
  selector: {matchLabels: {app: frontend}}
  template:
    metadata: {labels: {app: frontend}}
    spec:
      containers:
      - {name: c, image: "busybox:1.36", command: ["sleep", "360000"]}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: other}
spec:
  replicas: 1
  selector: {matchLabels: {app: other}}
  template:
    metadata: {labels: {app: other}}
    spec:
      containers:
      - {name: c, image: "busybox:1.36", command: ["sleep", "360000"]}
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: default-deny-ingress}
spec:
  podSelector: {}
  policyTypes: [Ingress]
EOF
      warn "NetworkPolicy работает, только если CNI её поддерживает (Calico, Cilium; в новых версиях kind — kindnet)."
      ;;
    *) fail "Нет задачи $n (есть 1–$TOTAL)"; exit 1 ;;
  esac
  echo
  echo -e "${B}Задача $n: $(task_title "$n")${N}"
  task_desc "$n"
  echo
  echo "Когда решишь: ./lab.sh check $n   |   подсказка: ./lab.sh hint $n"
}

net_cleanup_9()  { for x in lab-a lab-b; do sudo ip netns del "$x" 2>/dev/null; done; true; }
net_cleanup_10() { for x in lab-h1 lab-r lab-h2; do sudo ip netns del "$x" 2>/dev/null; done; true; }

deploy_ready() {
  local name="$1" r
  r="$(kubectl -n "$NS" get deploy "$name" -o jsonpath='{.status.readyReplicas}' 2>/dev/null)"
  [ -n "$r" ] && [ "$r" -ge 1 ]
}

check_task() {
  local n="$1"
  case "$n" in
    1)
      docker ps --filter name=^lab-web$ --format '{{.Names}}' 2>/dev/null | grep -qx lab-web \
        && curl -fsS -m 5 http://localhost:8080 2>/dev/null | grep -qi nginx ;;
    2)
      local size
      size="$(docker image inspect lab-app:v1 --format '{{.Size}}' 2>/dev/null)" || return 1
      [ "$size" -lt $((200*1024*1024)) ] || { warn "Образ $((size/1024/1024)) МБ — нужно меньше 200"; return 1; }
      docker rm -f lab-app-check >/dev/null 2>&1
      docker run -d --name lab-app-check -p 3999:3000 lab-app:v1 >/dev/null 2>&1 || return 1
      local okk=1
      for _ in 1 2 3 4 5; do
        sleep 1
        curl -fsS -m 3 http://localhost:3999 2>/dev/null | grep -qx OK && { okk=0; break; }
      done
      docker rm -f lab-app-check >/dev/null 2>&1
      return $okk ;;
    3) require_cluster; deploy_ready lab-crash ;;
    4) require_cluster; deploy_ready lab-web ;;
    5)
      require_cluster
      kubectl -n "$NS" delete pod lab-curl --ignore-not-found >/dev/null 2>&1
      kubectl -n "$NS" run lab-curl --rm -i --quiet --restart=Never --image=curlimages/curl \
        --command -- curl -fsS -m 5 http://lab-api.lab 2>/dev/null | grep -qi nginx ;;
    6) require_cluster; deploy_ready lab-big ;;
    7)
      require_cluster
      local sa="system:serviceaccount:$NS:viewer"
      kubectl -n "$NS" get sa viewer >/dev/null 2>&1 \
        && [ "$(kubectl auth can-i list pods -n "$NS" --as="$sa" 2>/dev/null)" = "yes" ] \
        && [ "$(kubectl auth can-i watch pods -n "$NS" --as="$sa" 2>/dev/null)" = "yes" ] \
        && [ "$(kubectl auth can-i delete pods -n "$NS" --as="$sa" 2>/dev/null)" = "no" ] \
        && [ "$(kubectl auth can-i get secrets -n "$NS" --as="$sa" 2>/dev/null)" = "no" ] \
        && [ "$(kubectl auth can-i list pods -n default --as="$sa" 2>/dev/null)" = "no" ] ;;
    8)
      sudo test -s /opt/etcd-backup.db 2>/dev/null || return 1
      local sz; sz="$(sudo stat -c %s /opt/etcd-backup.db)"
      [ "$sz" -gt 100000 ] || return 1
      if need etcdutl; then sudo etcdutl snapshot status /opt/etcd-backup.db >/dev/null 2>&1 || return 1
      elif need etcdctl; then sudo ETCDCTL_API=3 etcdctl snapshot status /opt/etcd-backup.db >/dev/null 2>&1 || return 1
      fi ;;
    9)
      sudo ip netns exec lab-a ping -c1 -W2 10.10.0.2 >/dev/null 2>&1 \
        && sudo ip netns exec lab-b ping -c1 -W2 10.10.0.1 >/dev/null 2>&1 ;;
    10)
      sudo ip -n lab-h1 addr show 2>/dev/null | grep -q 10.20.1.10 || return 1
      sudo ip -n lab-h2 addr show 2>/dev/null | grep -q 10.20.2.10 || return 1
      sudo ip netns exec lab-h1 ping -c1 -W2 10.20.2.10 >/dev/null 2>&1 \
        && sudo ip netns exec lab-h2 ping -c1 -W2 10.20.1.10 >/dev/null 2>&1 ;;
    11)
      require_cluster
      kubectl -n "$NS" rollout status deploy/lab-client --timeout=60s >/dev/null 2>&1 || return 1
      kubectl -n "$NS" exec deploy/lab-client -- timeout 15 nslookup kubernetes.default.svc.cluster.local >/dev/null 2>&1 ;;
    12)
      require_cluster
      kubectl -n "$NS_NET" get networkpolicy default-deny-ingress >/dev/null 2>&1 || { warn "default-deny-ingress удалена"; return 1; }
      kubectl -n "$NS_NET" rollout status deploy/frontend --timeout=60s >/dev/null 2>&1 || return 1
      kubectl -n "$NS_NET" rollout status deploy/other --timeout=60s >/dev/null 2>&1 || return 1
      kubectl -n "$NS_NET" exec deploy/frontend -- wget -qO- -T 4 http://backend 2>/dev/null | grep -qi nginx || return 1
      if kubectl -n "$NS_NET" exec deploy/other -- wget -qO- -T 4 http://backend >/dev/null 2>&1; then
        warn "other тоже достучался: политика слишком широкая или CNI не поддерживает NetworkPolicy"
        return 1
      fi ;;
    *) fail "Нет задачи $n"; return 1 ;;
  esac
}

cmd_check() {
  local n="$1"
  if check_task "$n"; then
    ok "Задача $n: $(task_title "$n") — РЕШЕНО (+1)"
    echo "$(date '+%F %T') task$n +" >> "$SCORE_LOG"
  else
    fail "Задача $n: $(task_title "$n") — пока нет (−)"
    echo "$(date '+%F %T') task$n -" >> "$SCORE_LOG"
  fi
}

cmd_score() {
  local plus=0 n
  echo -e "${B}=== Проверка всех задач ===${N}"
  for n in $(seq 1 $TOTAL); do
    if check_task "$n" >/dev/null 2>&1; then
      ok "$n. $(task_title "$n")"; plus=$((plus+1))
    else
      fail "$n. $(task_title "$n")"
    fi
  done
  echo
  echo -e "Итог: ${G}+$plus${N} / ${R}−$((TOTAL-plus))${N}  (из $TOTAL)"
  echo "$(date '+%F %T') score $plus/$TOTAL" >> "$SCORE_LOG"
  echo "История: ./lab.sh history"
}

cmd_list() {
  echo -e "${B}Уровень 1 — база${N}"
  for n in 1 2 3 4 5 6; do echo "  $n. $(task_title "$n")"; done
  echo -e "${B}Уровень 2 — RBAC и CKA${N}"
  for n in 7 8; do echo "  $n. $(task_title "$n")"; done
  echo -e "${B}Уровень 3 — сеть${N}"
  for n in 9 10 11 12; do echo "  $n. $(task_title "$n")"; done
  echo
  echo "Начать: ./lab.sh start <номер>"
}

cmd_reset() {
  info "Убираю всё, что создавали задачи..."
  [ -f "$STATE_DIR/task1.pid" ] && kill "$(cat "$STATE_DIR/task1.pid")" 2>/dev/null; rm -f "$STATE_DIR/task1.pid"
  docker rm -f lab-web lab-app-check >/dev/null 2>&1 || true
  docker rmi -f lab-app:v1 >/dev/null 2>&1 || true
  rm -rf "$STATE_DIR/app"
  net_cleanup_9; net_cleanup_10
  local ctx; ctx="$(lab_ctx)"
  if need kubectl && kubectl cluster-info --context "$ctx" >/dev/null 2>&1; then
    kubectl --context "$ctx" delete ns "$NS" "$NS_NET" --ignore-not-found --wait=false >/dev/null
  fi
  ok "Готово. История очков сохранена."
}

cmd_destroy() {
  cmd_reset
  kind delete cluster --name "$CLUSTER" 2>/dev/null && ok "Кластер $CLUSTER удалён"
}

cmd_help() {
  cat <<EOF
DevOps Lab — тестовый стенд

  ./lab.sh setup        установить Docker, kubectl, kind и создать кластер
  ./lab.sh use-current  взять уже готовый кластер (iximiuz, kubeadm)
  ./lab.sh list         список задач
  ./lab.sh start <N>    запустить задачу (создаёт «поломку»)
  ./lab.sh hint <N>     подсказка
  ./lab.sh check <N>    проверить решение (+ или −)
  ./lab.sh score        проверить все задачи и показать счёт
  ./lab.sh history      история попыток
  ./lab.sh reset        убрать все поломки (кластер остаётся)
  ./lab.sh destroy      удалить всё вместе с кластером
EOF
}

case "${1:-help}" in
  setup)   cmd_setup ;;
  use-current) cmd_use_current ;;
  list)    cmd_list ;;
  start)   [ -n "${2:-}" ] || { cmd_list; exit 1; }; start_task "$2" ;;
  hint)    [ -n "${2:-}" ] || exit 1; echo -e "${Y}Подсказка $2:${N} $(task_hint "$2")" ;;
  check)   [ -n "${2:-}" ] || { cmd_score; exit 0; }; cmd_check "$2" ;;
  score)   cmd_score ;;
  history) [ -f "$SCORE_LOG" ] && cat "$SCORE_LOG" || echo "Пока пусто" ;;
  reset)   cmd_reset ;;
  destroy) cmd_destroy ;;
  *)       cmd_help ;;
esac
