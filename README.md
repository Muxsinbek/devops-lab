# DevOps Lab — тестовый стенд

Стенд для проверки навыков: 12 «поломок» на 3 уровнях по Linux, Docker и Kubernetes.
Скрипт сам ломает, ты чинишь, скрипт проверяет и ставит **+** или **−**.

## Что нужно

- Linux: Ubuntu или Debian (подойдёт и WSL2 на Windows)
- 4 ГБ RAM свободно, 10 ГБ на диске
- sudo и интернет

## Запуск

```bash
git clone https://github.com/Muxsinbek/devops-lab.git && cd devops-lab
chmod +x lab.sh
./lab.sh setup      # Docker + kubectl + kind + кластер "lab"
./lab.sh list       # список задач
```

Если `setup` попросит — выполни `newgrp docker` и запусти `./lab.sh setup` ещё раз.

## Запуск на iximiuz Labs (без установки, в браузере)

1. Зайди на labs.iximiuz.com и открой playground **Kubernetes** (кластер kubeadm из нескольких нод).
2. В терминале playground выполни:

```bash
git clone https://github.com/Muxsinbek/devops-lab.git && cd devops-lab
chmod +x lab.sh
./lab.sh use-current   # взять готовый кластер, kind не нужен
./lab.sh list
```

Бесплатный тариф: 1 час в день, диск не сохраняется. Поэтому лаба хранится на GitHub, а в каждой новой сессии делай `git clone`.
Задача 8 (бэкап etcd) работает только тут, на control-plane ноде kubeadm.

## Как решать

```bash
./lab.sh start 1    # создаёт поломку и пишет задание
# ... чинишь сам ...
./lab.sh check 1    # + или −
./lab.sh score      # счёт по всем задачам
./lab.sh history    # история попыток
```

Правила: документацию и Google можно, ChatGPT и готовые решения — нет.
На одну задачу — до 1 часа. Застрял — `./lab.sh hint 1`.

## Задачи

| № | Тема | Что тренирует |
|---|------|---------------|
| 1 | Linux | `ss`, `ps`, `kill`, `docker run -p` |
| 2 | Docker | базовые образы, размер образа |
| 3 | K8s | `logs`, env-переменные, CrashLoopBackOff |
| 4 | K8s | `describe`, Events, ImagePullBackOff |
| 5 | K8s | Service, selector, targetPort, endpoints |
| 6 | K8s | requests/limits, планировщик, Pending |
| 7 | K8s RBAC | ServiceAccount, Role, RoleBinding, `auth can-i` |
| 8 | CKA | бэкап etcd через `etcdctl snapshot save` (только kubeadm) |
| 9 | Сеть Linux | network namespace, veth, `ip link/addr/route`, маска |
| 10 | Сеть Linux | маршрутизация, `ip_forward`, обратный маршрут |
| 11 | Сеть K8s | DNS в поде, CoreDNS, `/etc/resolv.conf` |
| 12 | Сеть K8s | NetworkPolicy, default-deny |

## Уборка

```bash
./lab.sh reset      # убрать поломки, кластер остаётся
./lab.sh destroy    # удалить всё вместе с кластером
```

Для задач 9–10 нужен Linux с sudo (WSL2 или iximiuz).

Решения — в `SOLUTIONS.md`, открывай только после своей попытки.
План будущих уровней — в `ROADMAP.md`.
