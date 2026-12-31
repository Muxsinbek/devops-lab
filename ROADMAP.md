# Дорожная карта лабы

Принцип: прошёл уровень на все плюсы — добавляем следующий. Учим → решаем → обновляем лабу.

## Готово

| Уровень | Тема | Задачи |
|---|---|---|
| 1 | База: Linux, Docker, K8s troubleshooting | 1–6 |
| 2 | RBAC и CKA | 7–8 |
| 3 | Сеть: Linux netns, маршруты, DNS, NetworkPolicy | 9–12 |

## Сеть: что подтянуть (к уровню 3)

- Модель OSI/TCP-IP, TCP vs UDP, порты
- IP-адреса, маски, CIDR: /24, /16, /32 — уметь считать
- Маршрутизация: `ip route`, default gateway, обратный путь
- NAT и iptables: SNAT, DNAT, MASQUERADE
- DNS: A, CNAME, `dig`, `/etc/resolv.conf`
- Инструменты: `ss`, `tcpdump`, `curl -v`, `traceroute`, `nc`

Ресурс: [tkng.io](https://www.tkng.io/) — как всё это работает внутри Kubernetes.

## Следующие уровни

### Уровень 4 — сеть Kubernetes глубже (по [tkng.io](https://www.tkng.io/))
- Под не видит под на другой ноде (сломанный маршрут/CNI)
- Сломанный kube-proxy: Service без правил iptables
- Ingress: 404 из-за неправильного host/path
- CoreDNS: сломанный Corefile

### Уровень 5 — CKA hard mode (по [Kubernetes The Hard Way](https://github.com/kelseyhightower/kubernetes-the-hard-way))
- Нода NotReady: остановлен kubelet
- Просроченный/неправильный сертификат
- Восстановление etcd из бэкапа
- Обновление кластера через kubeadm upgrade

### Уровень 6 — CI/CD и GitOps (по [Course Labs](https://kubernetes.courselabs.co/))
- Helm chart с ошибкой в values
- ArgoCD: приложение OutOfSync
- Jenkins pipeline падает на шаге сборки

### Уровень 7 — Terraform и AWS
- Terraform: сломанный state, drift, ошибка в модуле
- Infracost: найти самый дорогой ресурс

### Уровень 8 — платформа (2028, по [Kubebuilder](https://book.kubebuilder.io/) и [Cluster API](https://cluster-api.sigs.k8s.io/))
- Свой простой оператор на Go
- Кластер через Cluster API
