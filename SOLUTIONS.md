# Решения (открывай только после своей попытки!)

## 1. Порт 8080 занят
```bash
sudo ss -tulpn | grep 8080        # видно python3 и его PID
kill <PID>
docker run -d --name lab-web -p 8080:80 nginx
curl localhost:8080
```

## 2. Уменьшить образ
Dockerfile:
```dockerfile
FROM python:3.12-alpine
WORKDIR /app
COPY app.py .
EXPOSE 3000
CMD ["python", "app.py"]
```
```bash
cd ~/.devops-lab/app && docker build -t lab-app:v1 .
docker images lab-app
```
Почему: `python:3.12` — полный Debian (~1 ГБ), alpine — ~60 МБ. Лишние пакеты (vim, git, curl) приложению не нужны.

## 3. CrashLoopBackOff
```bash
kubectl -n lab logs deploy/lab-crash     # ERROR: env DB_HOST is not set
kubectl -n lab set env deploy/lab-crash DB_HOST=db.local
kubectl -n lab get pods -w
```

## 4. ImagePullBackOff
```bash
kubectl -n lab describe pod -l app=lab-web   # not found: nginx:1.999-alpine
kubectl -n lab set image deploy/lab-web web=nginx:alpine
```

## 5. Service не отвечает
Две ошибки: selector `app: apii` (опечатка) и targetPort `8080` (nginx слушает 80).
```bash
kubectl -n lab get endpoints lab-api                  # пусто
kubectl -n lab patch svc lab-api -p '{"spec":{"selector":{"app":"api"},"ports":[{"port":80,"targetPort":80}]}}'
kubectl -n lab get endpoints lab-api                  # появились IP
```

## 6. Pending
```bash
kubectl -n lab describe pod -l app=lab-big   # Insufficient cpu / memory
kubectl -n lab set resources deploy/lab-big --requests=cpu=100m,memory=64Mi
```
Урок: requests — это то, что планировщик резервирует на ноде. Если ни одна нода не подходит, под висит в Pending.

## 7. RBAC
```bash
kubectl -n lab create sa viewer
kubectl -n lab create role pod-reader --verb=get,list,watch --resource=pods
kubectl -n lab create rolebinding viewer-pod-reader --role=pod-reader --serviceaccount=lab:viewer
kubectl auth can-i list pods -n lab --as=system:serviceaccount:lab:viewer     # yes
kubectl auth can-i delete pods -n lab --as=system:serviceaccount:lab:viewer   # no
```
Урок: Role + RoleBinding действуют только в своём namespace. ClusterRole + ClusterRoleBinding дали бы доступ ко всему кластеру — это лишнее.

## 8. Бэкап etcd
```bash
sudo grep -E 'listen-client-urls|cert-file|key-file|trusted-ca-file' /etc/kubernetes/manifests/etcd.yaml
sudo ETCDCTL_API=3 etcdctl snapshot save /opt/etcd-backup.db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key
sudo etcdutl snapshot status /opt/etcd-backup.db   # или etcdctl snapshot status
```
Если etcdctl нет: `sudo apt install etcd-client` или скачай с GitHub-релизов etcd.
Эта задача почти всегда есть на экзамене CKA.

## 9. Два namespace не пингуют
```bash
sudo ip -n lab-b link                 # veth-b: state DOWN
sudo ip -n lab-b addr                 # 10.10.0.2/32 — маска не та
sudo ip -n lab-b link set veth-b up
sudo ip -n lab-b addr del 10.10.0.2/32 dev veth-b
sudo ip -n lab-b addr add 10.10.0.2/24 dev veth-b
sudo ip netns exec lab-a ping -c2 10.10.0.2
```
Урок: с маской /32 ядро не создаёт маршрут в сеть 10.10.0.0/24 — пакету «некуда идти». Проверяй `ip route` в каждом namespace.

## 10. Маршрутизация через роутер
```bash
sudo ip netns exec lab-r sysctl -w net.ipv4.ip_forward=1   # роутер начинает пересылать пакеты
sudo ip -n lab-h2 route add default via 10.20.2.1          # маршрут обратно
sudo ip netns exec lab-h1 ping -c2 10.20.2.10
```
Урок: пинг — это путь туда И обратно. Если ответ не приходит, проверь маршруты на обеих сторонах. Полезно: `sudo ip netns exec lab-r tcpdump -ni any icmp`.

## 11. DNS в поде
```bash
kubectl -n kube-system get svc kube-dns        # обычно 10.96.0.10
kubectl -n lab patch deploy lab-client --type=json -p='[{"op":"replace","path":"/spec/template/spec/dnsPolicy","value":"ClusterFirst"},{"op":"remove","path":"/spec/template/spec/dnsConfig"}]'
kubectl -n lab exec deploy/lab-client -- cat /etc/resolv.conf
kubectl -n lab exec deploy/lab-client -- nslookup kubernetes.default.svc.cluster.local
```
Урок: dnsPolicy ClusterFirst отправляет запросы в CoreDNS. `/etc/resolv.conf` в поде — первое, что смотреть при проблемах с DNS.

## 12. NetworkPolicy
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend-to-backend
  namespace: lab-net
spec:
  podSelector:
    matchLabels: {app: backend}
  policyTypes: [Ingress]
  ingress:
  - from:
    - podSelector:
        matchLabels: {app: frontend}
    ports:
    - {protocol: TCP, port: 80}
```
Урок: политики складываются (разрешения суммируются). default-deny закрывает всё, а твоя политика открывает одну дырку.
